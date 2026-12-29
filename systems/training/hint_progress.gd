class_name HintProgress
extends RefCounted
## HintProgress — which of the reminders in ControlBar somebody still needs. Each goes once they have done
## it a few times, or have seen it so often that it is only in the way. It is counted apart for the
## keyboard and a controller, and by the words of the reminder, so that one that changes is shown again.
## Kept in user://hints.cfg, as it is the person who learns and not a career.

const PATH := "user://hints.cfg"
const USES := 8              # times to do something before its reminder goes
const WINS := 4              # the same for ControlGuide.TO_WIN_THE_BALL
const TIMES_READ := 12       # times to see one with nothing to press
const TIMES_IGNORED := 80    # times to see one without ever doing it

const _SECTIONS: Array[String] = ["controller", "keyboard"]

var _file := ConfigFile.new()
var _path := ""              # where to save, or "" for nowhere
var _is_changed := false


static func load_saved(path: String = PATH) -> HintProgress:
	var progress := HintProgress.new()
	progress._path = path
	progress._file.load(path)   # nothing there yet is nothing known yet
	return progress


func is_known(hint: String, is_keyboard: bool) -> bool:
	var counts := _counts(hint, is_keyboard)
	if not "{" in hint:
		return counts.y >= TIMES_READ
	return counts.x >= (WINS if hint in ControlGuide.TO_WIN_THE_BALL else USES) or counts.y >= TIMES_IGNORED


func note_done(hint: String, is_keyboard: bool) -> void:
	_add(hint, is_keyboard, Vector2i(1, 0))


func note_seen(hint: String, is_keyboard: bool) -> void:
	_add(hint, is_keyboard, Vector2i(0, 1))


## Show every reminder again, as if nothing was known.
func forget() -> void:
	_file.clear()
	_is_changed = true
	save()


func save() -> void:
	if _path == "" or not _is_changed:
		return
	_is_changed = false
	var err := _file.save(_path)
	if err != OK:
		push_error("HintProgress: could not save %s (%s)" % [_path, error_string(err)])


## Times done, and times seen.
func _counts(hint: String, is_keyboard: bool) -> Vector2i:
	var value: Variant = _file.get_value(_SECTIONS[int(is_keyboard)], hint.uri_encode(), Vector2i.ZERO)
	return value if value is Vector2i else Vector2i.ZERO


func _add(hint: String, is_keyboard: bool, more: Vector2i) -> void:
	if is_known(hint, is_keyboard):
		return
	_file.set_value(_SECTIONS[int(is_keyboard)], hint.uri_encode(), _counts(hint, is_keyboard) + more)
	_is_changed = true
