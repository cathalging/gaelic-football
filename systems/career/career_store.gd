class_name CareerStore
extends RefCounted
## CareerStore — turns a Career into JSON and back, and reads and writes save files.
##
## It walks every exported field of every resource reachable from the Career, so a new field
## or a new resource type under res://systems/ is saved with no change here. A resource
## that several others point to (a club in many fixtures) is written once and referred to by
## number, so it is still one shared object after loading. Fields missing from an older save
## keep their defaults. Renaming a field or class loses it from existing saves.

const VERSION := 1
const _REF := "$ref"
const _NATIVE := "$native"


static func to_text(career: Career) -> String:
	var objects: Array[Resource] = []
	var index := {}
	_ref(career, objects, index)
	var written: Array[Dictionary] = []
	var i := 0
	while i < objects.size():   # grows as the walk finds more
		written.append(_write_object(objects[i], objects, index))
		i += 1
	return JSON.stringify({"version": VERSION, "objects": written}, "", true, true)


## The saved Career, or null if the text is not a save this version can read.
static func from_text(text: String) -> Career:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return null
	var data: Dictionary = json.data
	if int(data.get("version", 0)) != VERSION or not data.get("objects") is Array:
		return null
	var scripts := _saveable_scripts()
	var objects: Array[Resource] = []
	for entry in data["objects"]:
		if not entry is Dictionary or not scripts.has(entry.get("type")) \
				or not entry.get("fields") is Dictionary:
			return null
		objects.append((load(scripts[entry["type"]]) as GDScript).new())
	for i in objects.size():
		_read_fields(objects[i], data["objects"][i]["fields"], objects)
	var career := objects[0] as Career if not objects.is_empty() else null
	return career if _is_usable(career) else null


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


static func _is_usable(career: Career) -> bool:
	return career != null and career.managed_club != null and not career.fixtures.is_empty() \
			and career.managed_club in career.clubs


static func _write_object(object: Resource, objects: Array[Resource], index: Dictionary) -> Dictionary:
	var fields := {}
	for field in _saved_fields(object):
		fields[field] = _write_value(object.get(field), objects, index)
	return {"type": object.get_script().get_global_name(), "fields": fields}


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
