extends SceneTree
## Checks what teams the computer runs do about the score near the end (LateGame), and that a team
## with a person in charge never changes by itself.
## Run: godot --headless --fixed-fps 60 --path . -s tests/late_game_test_cli.gd
## Exits with code 1 if any check fails.

const Stance := LateGame.Stance

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_stances()
	_check_who_reacts()
	_check_simulated()
	await _check_played()
	print("Late game checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_stances() -> void:
	_check("nobody minds the score early on", range(-20, 21).all(func(margin: int) -> bool:
		return LateGame.stance(margin, LateGame.FROM + 1) == Stance.USUAL))
	_check("a level match changes nothing", LateGame.stance(0, LateGame.POINT_FROM + 1) == Stance.USUAL)
	_check("until a point would win it", LateGame.stance(0, 2) == Stance.POINT and LateGame.stance(-1, 2) == Stance.POINT)
	_check("two down with ten to go, they push up", LateGame.stance(-2, 10) == Stance.CHASE)
	_check("two down near the end, they want a two-pointer", LateGame.stance(-2, 3) == Stance.TWOS)
	_check("three down near the end, they want a goal", LateGame.stance(-3, 3) == Stance.GOALS)
	_check("two ahead, they keep the ball", LateGame.stance(2, 5) == Stance.PROTECT)
	_check("far ahead, they play on", LateGame.stance(LateGame.SAFE_LEAD + 1, 5) == Stance.USUAL)
	_check("normal time ends at 60 and extra time at 80",
			LateGame.minutes_left(55) == 5 and LateGame.minutes_left(61) == 19)
	var club := ClubData.new()
	club.tactics = TacticsData.new()
	var squad := MatchSquad.of(club, 0, _fifteen())
	_check("a team with a person in charge never changes", not squad.read_score(-3, 58)
			and squad.tactics_now() == squad.tactics)
	squad.reacts = true
	_check("one the computer runs does", squad.read_score(-3, 58) and squad.tactics_now().goal_appetite == 1.0)
	_check("… once", not squad.read_score(-3, 58))
	_check("its own tactics are left alone", squad.tactics.goal_appetite == 0.0 and club.tactics.double_up == 0.0)
	_check("level again, it goes back to them", squad.read_score(0, 50) and squad.tactics_now() == squad.tactics)


func _check_who_reacts() -> void:
	var cfg := MatchConfig.single_player()
	_check("a person's team doesn't react, the other does",
			not cfg.is_run_by_computer(0) and cfg.is_run_by_computer(1))
	cfg.slots[0].player_id = 7
	_check("the club of a Player Career does", cfg.is_run_by_computer(0))
	cfg.slots.clear()
	cfg.managed_team = 1
	_check("a watching manager's team doesn't", cfg.is_run_by_computer(0) and not cfg.is_run_by_computer(1))
	cfg.both_managed = true
	_check("nor do two managers'", not cfg.is_run_by_computer(0) and not cfg.is_run_by_computer(1))
	cfg.both_managed = false
	cfg.managed_team = 0
	cfg.manager_peers = [-1, 1]
	_check("between computers, only the one without a manager", cfg.is_run_by_computer(0) and not cfg.is_run_by_computer(1))


## The last minutes of a simulated match, with the home team three behind.
func _check_simulated() -> void:
	var results: Array[Array] = []
	for reacting: Array[bool] in [[false, false] as Array[bool], [true, true] as Array[bool], [true, true] as Array[bool]]:
		var runner := MatchRunner.new()
		runner.begin(null, null, 12, MatchEnding.Rule.DRAW, reacting)
		var state := runner.state()
		state.half = 2
		state.match_time = 18.0 * 60.0
		state.away_points = 3
		var seen: Dictionary[int, bool] = {}
		while not runner.step(30):
			seen[state.squads[0].stance] = true
			seen[state.squads[1].stance] = true
		results.append([state.home_goals, state.home_points, state.away_goals, state.away_points, state.ball.pos])
		_check("teams change only if told that the computer runs them (%s)" % [seen.keys()],
				(seen.size() > 1) == reacting[0])
	_check("the same match every time", results[1] == results[2])
	_check("reacting changes it", results[0] != results[1])


## The same in the played match, with a person at home.
func _check_played() -> void:
	var game := root.get_node("GameManager")
	game.match_config = MatchConfig.single_player()
	var scene: Node = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(scene)
	await _steps(5)
	scene._half = 2
	scene._match_time = 25.0 * 60.0
	scene._away_points = 2
	await _steps(5)
	scene._make_changes()
	var label: Label = scene.get_node("HUD")._event_label
	_check("the computer's team keeps the ball, and says so (%s)" % label.text.replace("\n", " / "),
			scene._squads[1].stance == Stance.PROTECT and "Keeping the ball" in label.text)
	_check("its players know", scene._team_b.all(func(p: AIPlayer) -> bool: return p.tactics.hold_ball > 0.0))
	_check("the person's team plays as it did", scene._squads[0].stance == Stance.USUAL
			and scene._team_a.all(func(p: AIPlayer) -> bool: return p.tactics.hold_ball == 0.0))
	scene._home_goals = 2
	scene._make_changes()
	_check("behind instead, it goes for a goal", scene._squads[1].stance == Stance.GOALS
			and scene._tactics_b.goal_appetite == 1.0 and scene._tactics_b.hold_ball == 0.0)
	scene.queue_free()
	await _steps(2)


func _fifteen() -> Array:
	var out: Array = []
	for i in Formation.SIZE:
		out.append(PlayerData.new())
	return out


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)
