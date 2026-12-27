extends SceneTree
## Checks half time, the breaks of extra time and full time: the board, the players walking off and
## celebrating, and that none of it changes the match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/break_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var waited := await _check_half_time(false)
	var skipped := await _check_half_time(true)
	_check("the second half is the same however long the break was", waited == skipped)
	await _check_extra_time()
	await _check_ending("an ordinary win", 0, false)
	await _check_ending("a final", 1, true)
	await _check_ending("a drawn final", -1, true)
	print("Break checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Go through half time, and return where everyone is a while after it.
func _check_half_time(is_skipped: bool) -> Array[Vector2]:
	var scene := await _open(false, MatchEnding.Rule.DRAW)
	await _steps(120)
	var zoom: float = scene._camera.zoom.x
	await _end_period(scene, 1)
	var board: BreakBoard = scene.get_node("%BreakBoard")
	_check("the board is up", board.visible and board.get_node("%Title").text == "Half time"
			and board.get_node("%Details").visible and board.get_node("%Prompt").visible)
	_check("actors stand in for all thirty", scene._ceremony.get_child_count() == 30
			and scene._all_players().all(func(p: AIPlayer) -> bool: return not p.visible))
	var seat: PlayerInput = scene._slots[0]
	seat._pressed["pass"] = true
	await _steps(20)
	seat._pressed["pass"] = false
	await _steps(60)
	_check("a press meant for the match skips nothing", scene._break_left > 1.0)
	if is_skipped:
		seat._pressed["pass"] = true
		await _steps(3)
		seat._pressed["pass"] = false
	var steps := 0
	while scene._halftime_pause and steps < 900:
		await _steps(1)
		steps += 1
	_check("the break ends%s (%d steps)" % [" at a press" if is_skipped else " by itself", steps],
			steps < 40 if is_skipped else steps > 400 and steps < 900)
	_check("play goes on as it was", scene._half == 2 and is_equal_approx(scene._camera.zoom.x, zoom)
			and scene._all_players().all(func(p: AIPlayer) -> bool: return p.visible))
	await _steps(300)
	_check("the board is gone", not board.visible and scene._ceremony.get_child_count() == 0)
	var out: Array[Vector2] = [scene._ball.global_position]
	for p: AIPlayer in scene._all_players():
		out.append(p.global_position)
	return out


func _check_extra_time() -> void:
	var scene := await _open(false, MatchEnding.Rule.PENALTIES)
	await _end_period(scene, 2)
	var board: BreakBoard = scene.get_node("%BreakBoard")
	_check("the board says there is extra time", "Extra time" in board.get_node("%Note").text)
	await _steps(330)
	var middles: Array[float] = [0.0, 0.0]
	for team in 2:
		for actor: PitchActor in scene._ceremony._actors[team]:
			middles[team] += actor.position.x / 15.0
	_check("each team is in a huddle of its own", middles[0] < -150.0 and middles[1] > 150.0)
	await _steps(60)
	await _end_period(scene, 4)
	await _steps(400)
	_check("penalties follow, with everyone back", scene._shootout != null and not scene._halftime_pause
			and scene._all_players().all(func(p: AIPlayer) -> bool: return p.visible))


func _check_ending(what: String, winner: int, is_final: bool) -> void:
	var scene := await _open(is_final, MatchEnding.Rule.DRAW)
	if winner == -1:
		scene._away_points = scene._home_points
	elif winner == 0:
		scene._home_goals = 5
	else:
		scene._away_goals = 5
	var where: Vector2 = scene._team_a[3].global_position
	await _end_period(scene, 2)
	where = scene._team_a[3].global_position
	var has_cup := is_final and winner != -1
	var title: String = scene.get_node("%BreakBoard").get_node("%Title").text
	_check("%s: the board says \"%s\"" % [what, title], ("champions" in title) == has_cup)
	await _steps(330 if has_cup else 200)
	if has_cup:
		var captain: PitchActor = scene._ceremony._actors[winner][MatchCeremony.CAPTAIN]
		_check("%s: the captain lifts the cup" % what, captain.held != null and captain._drawn == &"lift")
		_check("%s: time to enjoy it" % what, not scene.get_node("%MatchMenu").visible)
	elif winner != -1:
		_check("%s: winners celebrate and losers don't" % what,
				scene._ceremony._actors[winner].any(func(a: PitchActor) -> bool: return a._drawn == &"celebrate")
				and scene._ceremony._actors[1 - winner].any(func(a: PitchActor) -> bool: return a._drawn == &"dejected"))
	_check("%s: the players themselves stay put" % what, scene._team_a[3].global_position == where)
	await _steps(420 if has_cup else 60)
	_check("%s: then the report" % what, scene.get_node("%MatchMenu").visible
			and not scene.get_node("%BreakBoard").visible)


func _open(is_final: bool, ending: MatchEnding.Rule) -> Node:
	var cfg := MatchConfig.single_player()
	cfg.match_seed = 21
	cfg.ending = ending
	cfg.home_club = Appearance.exhibition_club(0)
	cfg.away_club = Appearance.exhibition_club(1)
	cfg.occasion = MatchOccasion.new()
	cfg.occasion.title = "Munster final"
	cfg.occasion.is_final = is_final
	root.get_node("GameManager").start_match(cfg)
	for _i in 3:
		await process_frame
	return current_scene


## Jump to the end of a period.
func _end_period(scene: Node, period: int) -> void:
	scene._half = period
	if scene._ending == MatchEnding.Rule.PENALTIES:
		scene._away_goals = scene._home_goals
		scene._away_points = scene._home_points
	scene._match_time = MatchEnding.seconds(period)
	scene._on_half_over()
	await _steps(2)


func _steps(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
