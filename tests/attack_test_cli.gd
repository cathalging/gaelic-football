extends SceneTree
## Checks how the computer finishes an attack: on the run, going for goal when nobody is in the way, and setting up
## somebody who is through.
## Run: godot --headless --fixed-fps 60 --path . -s tests/attack_test_cli.gd
## Exits with code 1 if any check fails.

const GOAL := Vector2(-PitchGeometry.HALF_LENGTH, 0.0)   # which the away team attack
const PARTS := 6

var _match: Node = null
var _ball: Ball = null
var _failures := 0
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	root.get_node("GameManager").match_config = MatchConfig.single_player()
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_match._end_high_ball()
	_match._end_throw_in()
	_ball = _match._ball
	await _check_through("clean through, they go for goal", 0.0, false, true)
	await _check_through("now and then they take the point", 0.99, false, false)
	await _check_through("they take it when a point is all they need", 0.0, true, false)
	await _check_two()
	await _check_set_up()
	_check("every part ran to the end", _finished == PARTS)
	print("Attack checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var at := GOAL + Vector2(300.0, 0.0)
	_check("nobody in front is through", AIBrain.is_through(at, GOAL, [at + Vector2(40.0, 0.0)]))
	_check("… and somebody in front isn't", not AIBrain.is_through(at, GOAL, [at - Vector2(90.0, 20.0)]))
	_check("… nor with somebody who can get across", not AIBrain.is_through(at, GOAL, [at - Vector2(200.0, 100.0)]))
	_check("a pass back is for getting out of trouble only", AIBrain.is_worth_passing(at, at + Vector2(50.0, 0.0), GOAL, 40.0)
			and not AIBrain.is_worth_passing(at, at + Vector2(50.0, 0.0), GOAL, 90.0))
	_check("a pass forward is always worth it", AIBrain.is_worth_passing(at, at - Vector2(80.0, 0.0), GOAL, 90.0))
	_check("a better level goes for goal more", AIBrain.goes_for_goal(0.5, TacticsData.new(), Difficulty.of(Difficulty.Level.ALL_IRELAND).ambition)
			and not AIBrain.goes_for_goal(0.5, TacticsData.new()))
	_finished += 1


## An away forward with the ball in front of goal, and everybody else far behind them.
func _set_up(at: Vector2) -> AIPlayer:
	_match._play_state = _match.Play.LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(Vector2(700.0, -500.0 + 34.0 * (p.jersey + 15 * p.team)) if not p.is_keeper else
				Vector2(signf(p._goal_centre.x) * -(PitchGeometry.HALF_LENGTH - 30.0), 0.0))
	var who: AIPlayer = _match._team_b[13]
	who.reset_for_restart(at)
	_ball.global_position = at
	who.pick_up_ball()
	return who


func _check_through(what: String, bold: float, wants_point: bool, goal: bool) -> void:
	var who := _set_up(GOAL + Vector2(420.0, 90.0))
	who._bold = bold
	who.tactics = who.tactics.duplicate()
	who.tactics.wants_point = wants_point
	var slowest := INF
	for i in 300:
		await physics_frame
		if who._ai_kick != &"":
			slowest = minf(slowest, who.velocity.length())
		if _ball.shooter == who:
			break
	_check("%s (on the run, never under %.0f px/s)" % [what, slowest], _ball.shooter == who and _ball.is_goal_attempt == goal
			and slowest > 60.0 and slowest < INF)
	who.tactics.wants_point = false
	_finished += 1


func _check_two() -> void:
	var who := _set_up(GOAL + Vector2(Referee.ARC_RADIUS + 20.0, 0.0))
	who.velocity = Vector2(-100.0, 0.0)
	who._begin_ai_shot(false)
	for i in 90:
		await physics_frame
		if _ball.shooter == who:
			break
	_check("a shot for two is taken on the run too, from outside the arc", _ball.shooter == who and _ball.is_two
			and who.velocity.length() > 60.0)
	_finished += 1


func _check_set_up() -> void:
	var who := _set_up(GOAL + Vector2(520.0, -100.0))
	var mate: AIPlayer = _match._team_b[12]
	mate.reset_for_restart(GOAL + Vector2(400.0, 0.0))
	var opponent: AIPlayer = _match._team_a[2]   # in the carrier's way, and not in the pass's
	opponent.reset_for_restart(GOAL + Vector2(430.0, -150.0))
	_check("they see who they can put through", who._set_somebody_up()
			and (_ball.intended_receiver == mate or who._ai_kick_target == mate))
	_finished += 1


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1
