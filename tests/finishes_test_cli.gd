extends SceneTree
## Checks the classic finishes: the data, the list, that every one starts as it says, the medals, and starting again.
## Run: godot --headless --fixed-fps 60 --path . -s tests/finishes_test_cli.gd
## Exits with code 1 if any check fails. The player's own medals are put back at the end.
# Don't name ClassicFinish here: a script run with -s is compiled before the autoloads it uses.

const LIMIT := 3600   # steps for something to happen in

var _failures := 0
var _finished := 0
var _game: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	root.size = Vector2i(1920, 1080)
	var own_settings: GameSettings = _game.settings
	_game.settings = GameSettings.new()
	var had_file := FileAccess.file_exists(FinishRecords.PATH)
	var own_file := FileAccess.get_file_as_bytes(FinishRecords.PATH)
	DirAccess.remove_absolute(FinishRecords.PATH)

	_check_data()
	_check_medals()
	await _check_starts()
	await _check_ending()
	await _check_the_list()

	if had_file:
		FileAccess.open(FinishRecords.PATH, FileAccess.WRITE).store_buffer(own_file)
	else:
		DirAccess.remove_absolute(FinishRecords.PATH)
	own_settings.save()
	_check("every part ran to the end", _finished == 5)
	print("Finishes checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_data() -> void:
	var counties := CountyWorld.COUNTIES.map(func(c: Array) -> String: return c[0])
	var ids := {}
	for f in Finishes.all():
		ids[f.id] = true
		_check("%s is between two counties, and all there" % f.id, f.us in counties and f.them in counties and f.us != f.them
				and f.title != "" and f.story != "" and f.history != "" and Finishes.find(f.id) == f)
		_check("%s has medals in order" % f.id, f.margins[0] <= f.margins[1]
				and f.margins[1] <= f.margins[2] and (f.margins[2] > f.margins[1] or f.gold_extra != Finish.Extra.NONE))
		_check("%s is in the last half" % f.id, f.minutes > 0 and f.minutes < MatchEnding.HALF_MINUTES)
	_check("each has an id of its own", ids.size() == Finishes.all().size())
	_finished += 1


func _check_medals() -> void:
	var f := Finish.new()
	f.margins = [-1, 0, 2]
	_check("each margin has its medal", range(-2, 4).map(func(m: int) -> int: return f.medal_for(m, 0, 1))
			== [Finish.Medal.NONE, Finish.Medal.BRONZE, Finish.Medal.SILVER, Finish.Medal.SILVER, Finish.Medal.GOLD, Finish.Medal.GOLD])
	f.gold_extra = Finish.Extra.A_GOAL
	_check("gold can need a goal", f.medal_for(2, 0, 0) == Finish.Medal.SILVER and f.medal_for(2, 1, 0) == Finish.Medal.GOLD)
	f.gold_extra = Finish.Extra.NO_SCORES
	_check("… or no score against", f.medal_for(2, 0, 1) == Finish.Medal.SILVER and f.medal_for(2, 0, 0) == Finish.Medal.GOLD)
	_check("in words", f.target(Finish.Medal.BRONZE) == "Get within a point" and f.target(Finish.Medal.SILVER) == "Draw"
			and f.target(Finish.Medal.GOLD) == "Win by two and let in no score")
	var records := FinishRecords.load_saved()
	_check("the first medal is the best", records.note(&"offaly_1982", Difficulty.Level.NORMAL, Finish.Medal.SILVER))
	_check("a worse one changes nothing", not records.note(&"offaly_1982", Difficulty.Level.NORMAL, Finish.Medal.BRONZE)
			and FinishRecords.load_saved().best(&"offaly_1982", Difficulty.Level.NORMAL) == Finish.Medal.SILVER)
	_check("each level has its own", records.best(&"offaly_1982", Difficulty.Level.HARD) == Finish.Medal.NONE)
	_finished += 1


## Every one starts with the score, the clock and the ball where it says, and play goes on from there.
func _check_starts() -> void:
	for f in Finishes.all():
		seed(4)
		_game.start_finish(f.id)
		await _steps(4)
		var scene := current_scene
		_check("%s: the score and the clock" % f.id, scene._lead() == f.lead() and scene._half == 2
				and is_equal_approx(scene._match_time, (30 - f.minutes) * 60.0))
		var ours: bool = f.start in [Finish.Start.KICKOUT_OURS, Finish.Start.FREE_OURS, Finish.Start.PENALTY_OURS]
		_check("%s: the right side has the ball" % f.id, scene._play_state == scene.Play.SET_PIECE
				and scene._sp_taker.team == (0 if ours else 1) and scene._sp_taker.is_human_controlled == ours)
		_check("%s: whoever was sent off is" % f.id, scene._team_a.size() == (14 if f.we_lack != -1 else 15)
				and scene._team_b.size() == (14 if f.they_lack != -1 else 15))
		_check("%s: only the other side changes with the score" % f.id, not scene._squads[0].reacts and scene._squads[1].reacts
				and (scene._squads[1].stance != LateGame.Stance.USUAL) == (f.lead() != 0
				and LateGame.stance(-f.lead(), LateGame.minutes_left(scene._recorder.minute)) != LateGame.Stance.USUAL))
		var is_apart := true
		for a: AIPlayer in scene._all_players():
			is_apart = is_apart and absf(a.global_position.x) <= PitchGeometry.HALF_LENGTH + 1.0
		_check("%s: everybody is on the pitch" % f.id, is_apart)
		if ours:
			scene._sp_taker.is_carrying = false
			scene._ball.release_kick_pass(Vector2.RIGHT, 0.6)
		var time: float = scene._match_time
		for i in LIMIT:
			await physics_frame
			if scene._match_time > time:
				break
		_check("%s: play goes on" % f.id, scene._match_time > time)
	_finished += 1


## A goal at the very end wins gold, which is kept, and the way on is there.
func _check_ending() -> void:
	_game.start_finish(&"offaly_1982")
	await _steps(4)
	var scene := current_scene
	var next := Finishes.all()[Finishes.all().find(Finishes.find(&"offaly_1982")) + 1]
	var panel: Node = scene.get_node("%Targets")
	_check("no medal is lit while they are behind", panel.get_children().all(func(row: Control) -> bool:
		return row.modulate == Color.WHITE))
	scene._home_goals += 1
	await _steps(2)
	_check("gold is, once they have their goal", panel.get_child(2).modulate == scene.C_REACHED)
	scene._open_menu()
	_check("it can be started again from the menu", scene.get_node("%MatchMenu/%AgainButton").visible)
	scene.get_node("%MatchMenu").close()
	scene._resume_play()   # it can't end during a free
	scene._on_half_over()
	await _steps(4)
	scene._break_left = 0.01
	await _steps(60)
	var card: Node = scene.get_node("%FinishCard")
	_check("the card says gold", card.visible and card.get_node("%Medal").medal == Finish.Medal.GOLD
			and not scene.get_node("%MatchMenu").visible)
	_check("the medal is kept", FinishRecords.load_saved().best(&"offaly_1982", Difficulty.Level.NORMAL) == Finish.Medal.GOLD)
	_check("a button has the focus", card.get_node("%Next").has_focus())
	card.get_node("%Next").pressed.emit()
	await _steps(4)
	_check("on to the next one", current_scene != scene and current_scene.finish == next)
	current_scene.start_again()
	await _steps(4)
	_check("starting again is the same one", current_scene.finish == next)
	current_scene._leave()
	await _steps(4)
	_check("leaving goes back to the list, at that one", current_scene.name == "FinishesMenu" and current_scene._shown == Finishes.all().find(next))
	_finished += 1


func _check_the_list() -> void:
	_game.return_to_main_menu()
	await _steps(4)
	current_scene.get_node("%FinishesButton").pressed.emit()
	await _steps(4)
	var menu := current_scene
	_check("a row for each", menu.get_node("%List").get_child_count() == Finishes.all().size())
	var place := Finishes.all().find(Finishes.find(&"offaly_1982"))
	_check("the medal is shown", menu._icons[place].medal == Finish.Medal.GOLD and menu.get_node("%Won").text.begins_with("1 gold"))
	menu._on_difficulty_changed(Difficulty.Level.HARD)
	_check("not at another level", menu._icons[place].medal == Finish.Medal.NONE)
	for i in Finishes.all().size():
		(menu.get_node("%List").get_child(i) as Button).grab_focus()
		await _steps(2)
		var needed := (menu.get_node("Margin") as Control).get_combined_minimum_size()
		_check("%s fits (%s)" % [Finishes.all()[i].id, needed], needed.x <= root.size.x and needed.y <= root.size.y)
	_finished += 1


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)
