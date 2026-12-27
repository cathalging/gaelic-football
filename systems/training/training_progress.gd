class_name TrainingProgress
extends RefCounted
## TrainingProgress — which drills have been done on this computer and the best run in each,
## kept in user://training.cfg. It belongs to the computer, not to a career.

const PATH := "user://training.cfg"

var _file := ConfigFile.new()
var _path := PATH


static func load_saved(path: String = PATH) -> TrainingProgress:
	var progress := TrainingProgress.new()
	progress._path = path
	progress._file.load(path)   # nothing there yet is nothing done yet
	return progress


func is_done(drill: StringName) -> bool:
	return _file.get_value(drill, "done", false) == true


## The most in a row.
func best(drill: StringName) -> int:
	var value: Variant = _file.get_value(drill, "best", 0)
	return value if value is int else 0


func finish(drill: StringName) -> void:
	_file.set_value(drill, "done", true)
	_save()


## Note a run of `streak` in a row, if it is the best yet.
func note_streak(drill: StringName, streak: int) -> void:
	if streak > best(drill):
		_file.set_value(drill, "best", streak)
		_save()


func _save() -> void:
	var err := _file.save(_path)
	if err != OK:
		push_error("TrainingProgress: could not save %s (%s)" % [_path, error_string(err)])
