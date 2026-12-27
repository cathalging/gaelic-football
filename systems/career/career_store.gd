class_name CareerStore
extends RefCounted
## CareerStore — turns a Career into JSON and back, and reads and writes save files.
##
## It walks every exported field of every resource reachable from the Career, so a new field
## or a new resource type under res://systems/ is saved with no change here. A resource
## that several others point to (a club in many fixtures) is written once and referred to by
## number, so it is still one shared object after loading. Fields missing from an older save
## keep their defaults. Renaming a field or class loses it from existing saves.
##
## A save file is two lines of JSON. The first has the version and a SaveSummary. The second
## has the field names of each type once, and then the values of every object in that order.

## Raise this, and add a step to CareerUpgrade, when old saves need changing.
const VERSION := 10
const _REF := "$ref"
const _NATIVE := "$native"


static func to_text(career: Career) -> String:
	return "%s\n%s" % [
		JSON.stringify({"version": VERSION, "summary": SaveSummary.of(career).to_data()}),
		pack(career)]


## One resource and everything it refers to, as a line of JSON.
static func pack(root: Resource) -> String:
	var objects: Array[Resource] = []
	var index := {}
	var fields := {}   # type → its field names
	_ref(root, objects, index)
	var written: Array[Array] = []
	var i := 0
	while i < objects.size():   # grows as the walk finds more
		var type := String(objects[i].get_script().get_global_name())
		if not fields.has(type):
			fields[type] = _saved_fields(objects[i])
		written.append([type, fields[type].map(func(field: String) -> Variant:
			return _write_value(objects[i].get(field), objects, index))])
		i += 1
	return JSON.stringify({"fields": fields, "objects": written}, "", true, true)


## What pack() was given, or null if the text makes no sense. The types are only ever those a save
## may contain.
static func unpack(text: String) -> Resource:
	var body: Variant = _parsed(text)
	return _root_of(body) if body is Dictionary else null


## The saved Career, or null if the text is not a save this version can read.
static func from_text(text: String) -> Career:
	var head: Variant = _parsed(text.get_slice("\n", 0))
	if not head is Dictionary:
		return null
	var version := int(head.get("version", 0))
	if version < 1 or version > VERSION:
		return null
	# In version 1 everything was on one line, with the fields named in every object.
	var body: Variant = head if version == 1 else _parsed(text.get_slice("\n", 1))
	var career := _root_of(body) as Career if body is Dictionary else null
	if not _is_usable(career):
		return null
	CareerUpgrade.upgrade(career, version)
	return career


## The first object of a body, with all the others hung on it.
static func _root_of(body: Dictionary) -> Resource:
	if not body.get("objects") is Array:
		return null
	var scripts := _saveable_scripts()
	var objects: Array[Resource] = []
	var values: Array[Dictionary] = []   # parallel to objects
	for entry: Variant in body["objects"]:
		var type: Variant = null
		var saved := {}
		if entry is Dictionary and entry.get("fields") is Dictionary:
			type = entry.get("type")
			saved = entry["fields"]
		elif entry is Array and entry.size() == 2 and body.get("fields", {}).has(entry[0]):
			type = entry[0]
			for i in mini(entry[1].size(), body["fields"][type].size()):
				saved[body["fields"][type][i]] = entry[1][i]
		if not scripts.has(type):
			return null
		objects.append((load(scripts[type]) as GDScript).new())
		values.append(saved)
	for i in objects.size():
		_read_fields(objects[i], values[i], objects)
	return objects[0] if not objects.is_empty() else null


static func _parsed(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## Write a save file. It is written in full beside the old one first, so a crash part way
## through cannot lose the career.
static func write(career: Career, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var draft := path + ".new"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_string(to_text(career))
	file.close()
	return ok and DirAccess.rename_absolute(draft, path) == OK


static func read(path: String) -> Career:
	if not FileAccess.file_exists(path):
		return null
	return from_text(FileAccess.get_file_as_string(path))


## What a save file holds, from its first line alone where possible.
static func summary(path: String) -> SaveSummary:
	var file := FileAccess.open(path, FileAccess.READ)
	var head: Variant = _parsed(file.get_line()) if file != null else null
	var out := SaveSummary.new()
	if head is Dictionary and head.get("summary") is Dictionary:
		out = SaveSummary.from_data(head["summary"])
		out.is_readable = int(head["version"]) <= VERSION
	else:   # version 1, or damaged
		var career := read(path)
		if career != null:
			out = SaveSummary.of(career)
		out.is_readable = career != null
	out.path = path
	out.saved_at = FileAccess.get_modified_time(path)
	return out


static func _is_usable(career: Career) -> bool:
	return career != null and career.managed_club != null and not career.fixtures.is_empty() \
			and career.managed_club in career.clubs + career.county_clubs


static func _write_value(value: Variant, objects: Array[Resource], index: Dictionary) -> Variant:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
		TYPE_OBJECT:
			return {_REF: _ref(value, objects, index)} if value != null else null
		TYPE_ARRAY:
			return (value as Array).map(func(v: Variant) -> Variant:
				return _write_value(v, objects, index))
	return {_NATIVE: JSON.from_native(value)}   # colours, vectors, dictionaries of plain data


## The number an object is saved under, queueing it to be written if it is new.
static func _ref(object: Resource, objects: Array[Resource], index: Dictionary) -> int:
	if not index.has(object):
		index[object] = objects.size()
		objects.append(object)
	return index[object]


static func _read_fields(object: Resource, fields: Dictionary, objects: Array[Resource]) -> void:
	for field in _saved_fields(object):
		if not fields.has(field):
			continue
		var value: Variant = _read_value(fields[field], objects)
		if value is Array:
			(object.get(field) as Array).assign(value)   # keeps the array's type
		else:
			object.set(field, value)


static func _read_value(value: Variant, objects: Array[Resource]) -> Variant:
	if value is Array:
		return value.map(func(v: Variant) -> Variant: return _read_value(v, objects))
	if value is Dictionary:
		if value.has(_NATIVE):
			return JSON.to_native(value[_NATIVE])
		var i := int(value.get(_REF, -1))
		return objects[i] if i >= 0 and i < objects.size() else null
	return value


static func _saved_fields(object: Resource) -> Array[String]:
	var out: Array[String] = []
	const WANTED := PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_STORAGE
	for property in object.get_property_list():
		if property["usage"] & WANTED == WANTED:
			out.append(property["name"])
	return out


## Class name → script path of the types a save may contain.
static func _saveable_scripts() -> Dictionary:
	var out := {}
	for entry in ProjectSettings.get_global_class_list():
		if entry["base"] == &"Resource" and (entry["path"] as String).begins_with("res://systems/"):
			out[String(entry["class"])] = entry["path"]
	return out
