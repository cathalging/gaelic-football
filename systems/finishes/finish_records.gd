class_name FinishRecords
extends RefCounted
## FinishRecords — the best medal won in each classic finish at each difficulty, kept in user://finishes.cfg. It belongs
## to the computer, not to a career.

const PATH := "user://finishes.cfg"

var _file := ConfigFile.new()
var _path := PATH


static func load_saved(path: String = PATH) -> FinishRecords:
	var records := FinishRecords.new()
	records._path = path
	records._file.load(path)   # nothing there yet is nothing won yet
	return records


func best(finish: StringName, level: Difficulty.Level) -> Finish.Medal:
	var value: Variant = _file.get_value(finish, _key(level), 0)
	return clampi(value, 0, Finish.Medal.GOLD) as Finish.Medal if value is int else Finish.Medal.NONE


## Note a medal. Returns true if it is better than any before.
func note(finish: StringName, level: Difficulty.Level, medal: Finish.Medal) -> bool:
	if medal <= best(finish, level):
		return false
	_file.set_value(finish, _key(level), int(medal))
	var err := _file.save(_path)
	if err != OK:
		push_error("FinishRecords: could not save %s (%s)" % [_path, error_string(err)])
	return true


## How many finishes have `medal` as their best at a difficulty.
func count(medal: Finish.Medal, level: Difficulty.Level) -> int:
	return Finishes.all().filter(func(f: Finish) -> bool: return best(f.id, level) == medal).size()


## By name, so that the levels can be put in another order.
func _key(level: Difficulty.Level) -> String:
	return "medal_%s" % (Difficulty.Level.keys()[level] as String).to_lower()
