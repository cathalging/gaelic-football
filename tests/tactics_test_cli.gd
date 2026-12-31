extends SceneTree
## Checks the tactics decisions, and the tactics editor in the career hub with real key and mouse
## events.
##   godot --headless --fixed-fps 60 --path . -s tests/tactics_test_cli.gd

const SCRATCH := "user://tactics_test.json"

var _failures := 0
var _career: Career = null
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _manager: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_manager = root.get_node("CareerManager")
	_career = CareerFactory.create("Kerry", 3)
	_check_edits()
	_check_choices()
	_check_team_numbers()
	_check_swaps()
	_check_refusals()
	_check_named_tactics()
	await _check_editor()
	DirAccess.remove_absolute(SCRATCH)
	print("Tactics checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_edits() -> void:
	var t := _career.managed_club.tactics
	_check("a formation", _decide(TacticsEdits.SET_FORMATION, [1])
			and Formation.name_of(t) == "Sweeper")
	_check("a player moved", _decide(TacticsEdits.MOVE_PLACE, [9, 100, -300])
			and t.positions[9] == Vector2(100, -300) and t.positions.size() == 15)
	_check("the presets are left alone", Formation.PRESETS[1]["places"][9] == Vector2(-105, 140))
	_check("a duty", _decide(TacticsEdits.SET_DUTY, [4, 1]) and Formation.duty_of(t, 4) == 1)
	_check("an instruction", _decide(TacticsEdits.SET_CHOICE, [0, 2])
			and TacticsChoices.current(t, 0) == 2)
	_check("the first change to a run keeps the other standard ones",
			_decide(TacticsEdits.SET_RUN, [0, 0, 2, 200, -200, 150, -400, 10])
			and t.kickout_runs.size() == RestartRuns.standard_kickout().size()
			and t.kickout_runs[0].run_to == Vector2(150, -400) and t.kickout_runs[0].start == 1.0)
	_check("a run added", _decide(TacticsEdits.SET_RUN, [0, 9, 14, 900, 0, 700, 0, 0])
			and t.kickout_runs.size() == 10)
	_check("a run removed", _decide(TacticsEdits.REMOVE_RUN, [0, 0])
			and t.kickout_runs.size() == 9 and t.kickout_runs[0].jersey == 3)
	_check("back to the standard runs", _decide(TacticsEdits.STANDARD_RUNS, [0])
			and t.kickout_runs.is_empty())


func _check_choices() -> void:
	var usual := TacticsData.new()
	for i in TacticsChoices.CHOICES.size():
		var choice: Dictionary = TacticsChoices.CHOICES[i]
		var is_usual := true
		for field: String in choice["values"]:
			is_usual = is_usual and choice["values"][field][TacticsChoices.MIDDLE] == usual.get(field)
		_check("the middle of %s is how the game plays by itself" % choice["name"], is_usual)
		_check("%s says what each option does" % choice["name"], choice["does"].size() == 3
				and i in TacticsChoices.IN_ORDER)
		for option in [0, 2]:
			_check("%s, option %d, has been measured" % [choice["name"], option],
					TacticsEffects.MEASURED.has("choice %d %d" % [i, option]))
	for numbers: Array in TacticsEffects.MEASURED.values():
		_check("every number is measured", numbers.size() == TacticsEffects.NUMBERS.size())
	var gain := TacticsEffects.of_choice(8, 0)
	_check("short kickouts are kept more often", gain.any(func(e: TacticsEffects.Effect) -> bool:
		return "kickouts" in e.text and e.text.begins_with("+") and e.good == 1))


## What a team is told to do has to show in the numbers of a match.
func _check_team_numbers() -> void:
	var short := ClubData.new()
	short.id = 1
	short.tactics = TacticsData.new()
	var long := ClubData.new()
	long.id = 2
	long.tactics = TacticsData.new()
	for i in TacticsChoices.CHOICES.size():
		match TacticsChoices.CHOICES[i]["name"]:
			"Kickouts", "Passing":
				TacticsChoices.apply(short.tactics, i, 0)
				TacticsChoices.apply(long.tactics, i, 2)
			"Pressing":
				TacticsChoices.apply(long.tactics, i, 2)
	var report: MatchReport = MatchRunner.simulate(short, long, 4)["report"]
	var a := report.teams[0]
	var b := report.teams[1]
	# There are few enough kickouts in one match for it to be down to luck.
	var kicked_long := [a.long_kickouts, b.long_kickouts]
	var kickouts := [a.kickouts, b.kickouts]
	var notes := TacticsReview.notes(report, 0).size()
	for match_seed in [5, 6]:
		var another: MatchReport = MatchRunner.simulate(short, long, match_seed)["report"]
		notes += TacticsReview.notes(another, 0).size()
		for i in 2:
			kicked_long[i] += another.teams[i].long_kickouts
			kickouts[i] += another.teams[i].kickouts
	_check("a team told to kick long does", kicked_long[1] * kickouts[0] > kicked_long[0] * kickouts[1])
	_check("a team told to kick passes does", float(b.kick_passes) / (b.kick_passes + b.hand_passes)
			> float(a.kick_passes) / (a.kick_passes + a.hand_passes))
	_check("pressing hard is tiring", b.energy < a.energy)
	_check("the report says what each team was told to do",
			TacticsReview.option_of(report, 0, 8) == "Short" and TacticsReview.option_of(report, 1, 8) == "Long")
	_check("a team's own numbers and the other's are told apart",
			TacticsReview.rows(report)[0].values[0] == "%d of %d" % [a.kickouts_won, a.kickouts]
			and TacticsReview.rows(report)[0].values[1] == "%d of %d" % [b.kickouts_won, b.kickouts])
	_check("and there is something to say about what they did", notes > 0)


func _check_swaps() -> void:
	var club := _career.managed_club
	SquadRules.pick_best(club)
	_check("the best team can't be bettered", SquadRules.best_change(club) == 0)
	var before := SquadRules.strength_today(club)
	var told := SquadRules.swap_change(club, 3, 13)
	_decide(DecisionRules.SWAP_PLAYERS, [club.squad[3].id, club.squad[13].id])
	_check("a swap does what it said it would", told < 0
			and roundi(SquadRules.strength_today(club) - before) == told)
	_check("and picking the best team again is worth that", SquadRules.best_change(club) >= -told - 1)
	SquadRules.pick_best(club)
	var squad := MatchSquad.of(club, 0, club.squad.slice(0, 15))
	var on := club.squad[13]
	var off := club.squad[3]
	_check("the same during a match", squad.change_worth(off.id, on.id, 0) == SquadRules.swap_change(club, 3, 13))
	_check("a tired player is worth changing sooner",
			squad.change_worth(club.squad[8].id, squad.bench[0].id, 55)
			> squad.change_worth(club.squad[8].id, squad.bench[0].id, 0))


func _check_refusals() -> void:
	var before := CareerStore.to_text(_career)
	for bad: Array in [
		[TacticsEdits.SET_FORMATION, [99]], [TacticsEdits.SET_FORMATION, []],
		[TacticsEdits.MOVE_PLACE, [0, 0, 0]], [TacticsEdits.MOVE_PLACE, [15, 0, 0]],
		[TacticsEdits.MOVE_PLACE, [2, -590, 215]], [TacticsEdits.SET_DUTY, [4, 7]],
		[TacticsEdits.SET_DUTY, [0, 1]], [TacticsEdits.SET_CHOICE, [TacticsChoices.CHOICES.size(), 0]],
		[TacticsEdits.SET_RUN, [0, 0, 1, 200, 0, 200, 0, 0]],
		[TacticsEdits.SET_RUN, [0, 0, 3, 200, 0, 200, 0, 0]],
		[TacticsEdits.SET_RUN, [0, 0, 2, 99999, 0, 200, 0, 0]],
		[TacticsEdits.SET_RUN, [0, 0, 2, 200, 0, 200, 0, 999]],
		[TacticsEdits.SET_RUN, [5, 0, 2, 200, 0, 200, 0, 0]],
		[TacticsEdits.SET_RUN, [0, 50, 12, 200, 0, 200, 0, 0]],
		[TacticsEdits.REMOVE_RUN, [1, 50]], [TacticsEdits.STANDARD_RUNS, [3]],
		[DecisionRules.USE_TACTICS, [0]], [DecisionRules.DELETE_TACTICS, [-1]],
	]:
		_check("refused: %s %s" % bad, not _decide(bad[0], bad[1]))
	_check("a name is needed", not _decide(DecisionRules.SAVE_TACTICS, [], ["  "]))
	_check("and none of them changed anything", CareerStore.to_text(_career) == before)


func _check_named_tactics() -> void:
	var club := _career.managed_club
	_decide(TacticsEdits.SET_FORMATION, [2])
	_decide(TacticsEdits.SET_RUN, [1, 0, 5, 200, 0, 200, 100, 0])
	_check("tactics are saved under a name", _decide(DecisionRules.SAVE_TACTICS, [], ["Big days"])
			and club.saved_tactics.size() == 1 and club.tactics.title == "Big days")
	_decide(TacticsEdits.SET_FORMATION, [4])
	_decide(TacticsEdits.SET_RUN, [1, 0, 6, 300, 0, 200, 100, 0])
	_check("changing the team's tactics leaves the saved ones alone",
			Formation.name_of(club.saved_tactics[0]) == "Extra midfielder"
			and club.saved_tactics[0].free_runs[0].jersey == 5 and club.tactics.title == "")
	_decide(DecisionRules.SAVE_TACTICS, [], ["Chasing"])
	var loaded := CareerStore.from_text(CareerStore.to_text(_career)).managed_club
	_check("they are kept in the save", loaded.saved_tactics.size() == 2
			and loaded.saved_tactics[0].title == "Big days"
			and loaded.saved_tactics[0].free_runs[0].jersey == 5)
	_check("and can be used again", _decide(DecisionRules.USE_TACTICS, [0])
			and Formation.name_of(club.tactics) == "Extra midfielder"
			and club.tactics.free_runs[0].jersey == 5)
	_check("two can't have the same name", not _decide(DecisionRules.RENAME_TACTICS, [1], ["Big days"]))
	_check("one can be renamed", _decide(DecisionRules.RENAME_TACTICS, [1], ["Late on"])
			and club.saved_tactics[1].title == "Late on")
	_check("and deleted", _decide(DecisionRules.DELETE_TACTICS, [1]) and club.saved_tactics.size() == 1)


func _check_editor() -> void:
	_manager._set_career(_career)
	_manager.save_path = SCRATCH
	var t := _career.managed_club.tactics
	_decide(TacticsEdits.SET_FORMATION, [0])
	_game.open_career_hub()
	await _frames(3)
	current_scene.get_node("%TacticsButton").pressed.emit()
	await _frames(2)
	var editor := current_scene.get_node("%TacticsPanel")
	var board: Control = editor.get_node("%Board")
	board.grab_focus()
	await _press(KEY_UP)
	_check("arrows pick the next player along", board.selected == 4)
	await _press(KEY_ENTER)
	Input.parse_input_event(_key(KEY_RIGHT, true))
	await _frames(20)
	Input.parse_input_event(_key(KEY_RIGHT, false))
	await _frames(1)
	await _press(KEY_ENTER)
	_check("accept, arrows and accept move a player", Formation.places_of(t)[4].x > -300.0
			and Formation.places_of(t)[4].x < -150.0)
	var held := Formation.places_of(t)[4]
	await _press(KEY_ENTER)
	Input.parse_input_event(_key(KEY_LEFT, true))
	await _frames(10)
	Input.parse_input_event(_key(KEY_LEFT, false))
	await _press(KEY_ESCAPE)
	_check("cancel puts them back, and stays on the screen", Formation.places_of(t)[4] == held
			and current_scene.name == "CareerHub")
	await _drag(board, Formation.on_pitch(Vector2(205, 0)), Formation.on_pitch(Vector2(100, 60)))
	_check("the mouse drags a player", Formation.places_of(t)[10].distance_to(Vector2(100, 60)) < 3.0)
	await _drag(board, Formation.on_pitch(Vector2(100, 60)), Formation.on_pitch(Vector2(205, 275)))
	_check("a player can't be dropped on another", Formation.places_of(t)[10].distance_to(Vector2(100, 60)) < 3.0
			and "close" in editor.get_node("%Hint").text)
	editor.get_node("%KickoutsTab").pressed.emit()
	await _frames(2)
	await _drag(board, Vector2(-KickoutRules.SPOT_X + 90, -490), Vector2(-KickoutRules.SPOT_X + 300, -420))
	_check("the end of a run can be dragged", t.kickout_runs.size() == 9
			and t.kickout_runs[0].run_to.distance_to(Vector2(300, -420)) < 3.0)
	editor.get_node("%AddRun").pressed.emit()
	await _frames(1)
	_check("a run can be added", t.kickout_runs.size() == 10)
	editor.get_node("%StyleTab").pressed.emit()
	await _frames(30)
	var practice: Control = editor.get_node("%Style").get_node("%Practice")
	_check("the practice match is under way", practice.report() != null
			and practice.report().teams.size() == 2)
	var against: Control = editor.get_node("%Style").get_node("%Against")
	_check("the next opponent can be practised against", against.visible and against.get_child_count() == 2)
	against.get_child(1).button_pressed = true
	against.get_child(1).pressed.emit()
	await _frames(2)
	_check("and their style is described", against.get_child(1).text in practice.score_text()
			and editor.get_node("%Style").get_node("%Style").text != "")
	for tab: String in ["%FreesTab", "%SavedTab", "%StyleTab", "%FormationTab"]:
		editor.get_node(tab).pressed.emit()
		await _frames(2)
	current_scene.get_node("%SquadButton").pressed.emit()
	await _frames(2)


func _decide(kind: String, numbers: Array, words: Array = []) -> bool:
	var n: Array[int] = []
	n.assign(numbers)
	var w: Array[String] = []
	w.assign(words)
	return DecisionRules.apply(_career, ManagerDecision.make(kind, _career.managed_club, n, w))


## Drag from one spot on the pitch to another. A player is held by the body, above the spot.
func _drag(board: Control, from: Vector2, to: Vector2) -> void:
	var start: Vector2 = board.get_global_transform_with_canvas() * board._to_board(from)
	var end: Vector2 = board.get_global_transform_with_canvas() * board._to_board(to)
	root.push_input(_button(start, true), true)
	await _frames(1)
	for at: Vector2 in [start.lerp(end, 0.5), end]:
		var move := InputEventMouseMotion.new()
		move.position = at
		move.global_position = at
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
		await _frames(1)
	root.push_input(_button(end, false), true)
	await _frames(1)


func _button(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = down
	return event


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		Input.parse_input_event(_key(key, down))
		await _frames(2)


func _key(key: Key, down: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	return event


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
