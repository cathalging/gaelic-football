extends SceneTree
## Checks that careers are kept safe on disk: each in its own file, damaged files refused, and
## the person told when saving doesn't work.
## Run: godot --headless --fixed-fps 60 --path . -s tests/saving_test_cli.gd
## Exits with code 1 if any check fails. The saves it makes are deleted at the end.

# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	var first := _start(3)
	var second := _start(4)
	var first_name := CareerStore.read(first).managed_club.club_name
	_check("each career has its own file", first != second
			and first_name != CareerStore.read(second).managed_club.club_name)

	# A change that isn't saved yet goes to the career it was made in.
	_careers.set_training(2, 1)
	_careers.load_career(first)
	_check("opening another career saves the change to the last one",
			CareerStore.read(second).managed_club.training_intensity == 2)
	_check("and not over the one being opened", CareerStore.read(first).managed_club.club_name == first_name)

	_check_damage(first)
	await _check_no_room(first)

	_careers.set_training(1, 2)
	_careers.delete_save(first)
	await _frames(2)
	_check("a deleted career stays deleted", not FileAccess.file_exists(first))
	_careers.delete_save(second)

	var third := _start(5)
	_careers.simulate_round()
	_game.return_to_main_menu()   # as somebody would to get to the list
	await _frames(2)
	_careers.delete_save(third)
	await _frames(2)
	_check("deleting a career while its week is being played ends the week",
			not _careers.is_closing_round())
	print("Saving checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Start a career, and return its file.
func _start(club: int) -> String:
	_careers.new_career(CareerFactory.clubs_of(Career.PRO)[club].club_name, 5, Career.PRO)
	return _careers.save_path


func _check_damage(path: String) -> void:
	var whole := FileAccess.get_file_as_bytes(path)
	var damaged := path.get_base_dir().path_join("damaged_test.json")
	for bytes: PackedByteArray in [PackedByteArray(), whole.slice(0, whole.size() / 2), "junk".to_utf8_buffer()]:
		var file := FileAccess.open(damaged, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		_check("a damaged save of %d bytes is refused" % bytes.size(), not _careers.load_career(damaged)
				and _careers.save_path == path and _careers.active_career != null)
	DirAccess.remove_absolute(damaged)


func _check_no_room(path: String) -> void:
	_game.start_manager_career()
	_game.open_career_hub()
	await _frames(4)
	var heading: Label = current_scene.get_node("%Season")
	_careers.save_path = path.path_join("not_a_folder.json")
	print("(an error about saving is expected here)")
	_careers.save_career()
	_check("the hub says when saving fails", not _careers.can_save and "save" in heading.text)
	_careers.save_path = path
	_careers.save_career()
	_check("and stops when it works again", _careers.can_save and "save" not in heading.text)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	_failures += int(not passed)
