extends SceneTree
## Checks a career match watched from the sideline: the choice in the career hub, speeds, the
## match menu and the report.
## Run: godot --headless --fixed-fps 60 --path . -s tests/matchday_test_cli.gd
## Exits with code 1 if any check fails. The player's own career is put back at the end.

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	var had_save := FileAccess.file_exists(_careers.SAVE_PATH)
	var own_save := FileAccess.get_file_as_bytes(_careers.SAVE_PATH)
	await _check_watching()
	await _check_speed_changes_nothing()
	await _check_report()
	_check("every part ran to the end", _finished == 3)
	if had_save:
		FileAccess.open(_careers.SAVE_PATH, FileAccess.WRITE).store_buffer(own_save)
	else:
		DirAccess.remove_absolute(_careers.SAVE_PATH)
	print("Matchday checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_watching() -> void:
	await _open_hub()
	current_scene.get_node("%OverviewPanel/%Watch").pressed.emit()
	await _frames(3)
	var match_scene := current_scene
	_check("Watch opens the match with nobody playing", match_scene.name == "MatchScene"
			and match_scene._slots.is_empty() and match_scene.get_node("%WatchBar").visible)
	match_scene._set_speed(4)
	var before: float = match_scene._match_time
	await _frames(60)
	var fast: float = match_scene._match_time - before
	match_scene._set_speed(1)
	before = match_scene._match_time
	await _frames(60)
	var ratio: float = fast / (match_scene._match_time - before)
	_check("x4 runs four times as fast (%.1f)" % ratio, absf(ratio - 4.0) < 0.3)

	await _press("pause")
	_check("pause opens the menu", paused and match_scene.get_node("%MatchMenu").visible)
	before = match_scene._match_time
	await _frames(20)
	_check("the match stands still", match_scene._match_time == before)
	await _press("pause")
	_check("pause again carries on", not paused and not match_scene.get_node("%MatchMenu").visible)
	await _press("pause")
	match_scene.get_node("%MatchMenu/%LeaveButton").pressed.emit()
	await _frames(2)
	_check("leaving asks first", current_scene == match_scene)
	match_scene.get_node("%MatchMenu/%LeaveButton").pressed.emit()
	await _frames(3)
	_check("then goes back to the hub", current_scene.name == "CareerHub" and not paused)
	_check("the match doesn't count", not _careers.managed_fixture().played)
	_check("the speed is back to normal", Engine.time_scale == 1.0
			and Engine.physics_ticks_per_second == 60)
	_finished += 1


## The same match for the same game time must be the same whatever the speed.
func _check_speed_changes_nothing() -> void:
	var places: Array[PackedVector2Array] = []
	for speed: int in [1, 4]:
		await _open_hub()
		_careers.watch_match()
		await process_frame
		await process_frame
		current_scene._set_speed(speed)
		var steps := 0
		while steps < 1200:
			await physics_frame
			steps += 1
		var where := PackedVector2Array()
		for p in current_scene._all_players():
			where.append(p.global_position)
		places.append(where)
	_check("a fast match plays out as a slow one", places[0] == places[1])
	_finished += 1


## Watch the last minutes of a match, and follow its report into the career.
func _check_report() -> void:
	await _open_hub()
	_careers.watch_match()
	await _frames(3)
	var match_scene := current_scene
	match_scene._half = 2
	match_scene._match_time = 600.0
	match_scene._set_speed(4)
	while not match_scene._full_time:
		await process_frame
	await _frames(300)
	var menu: Node = match_scene.get_node("%MatchMenu")
	_check("full time shows the report", menu.visible and menu.get_node("%LeaveButton").has_focus())
	var fixture: FixtureData = _careers.managed_fixture()
	var report := fixture.report
	_check("the career has the result and the report", fixture.played and report != null
			and not fixture.result.has("report"))
	for team: int in [0, 1]:
		var score: Dictionary = fixture.result["home_score" if team == 0 else "away_score"]
		_check("scorers add up to the score", report.total(team, &"goals") == score["goals"]
				and report.total(team, &"points") == score["points"])
	_check("a timeline of every score", report.events.size()
			== report.total(0, &"goals") + report.total(0, &"points")
			+ report.total(1, &"goals") + report.total(1, &"points"))
	_check("players passed the ball", report.total(0, &"passes_completed") > 3
			and report.total(0, &"passes_completed") <= report.total(0, &"passes"))
	var career: Career = _careers.active_career
	var stats := SeasonStats.of(fixture.home.squad[14], career.season, fixture.home)
	_check("it is in the player's season", stats != null and stats.appearances == 1
			and stats.average_rating() > 0.0)
	var text := CareerStore.to_text(career)
	_check("saves and loads", CareerStore.to_text(CareerStore.from_text(text)) == text)
	menu.get_node("%LeaveButton").pressed.emit()
	await _frames(3)
	_check("Continue goes to the hub", current_scene.name == "CareerHub")
	_finished += 1


func _open_hub() -> void:
	_careers._set_career(CareerFactory.create("Kerry", 7))
	_game.career_mode = _game.CareerMode.MANAGER
	_game.open_career_hub()
	await _frames(3)


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
