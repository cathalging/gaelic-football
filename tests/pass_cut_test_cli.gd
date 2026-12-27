extends SceneTree
## Checks that passes can be cut out in the air, in the played match and by the rules.
## Run: godot --headless --fixed-fps 60 --path . -s tests/pass_cut_test_cli.gd
## Exits with code 1 if any check fails.

const FROM := Vector2(0.0, 40.0)
const TO   := Vector2(130.0, 40.0)

var _match: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	root.get_node("GameManager").match_config = MatchConfig.new()
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)

	var middle := FROM.lerp(TO, 0.6)
	_check("an opponent in the way wins the ball", await _pass_with_opponent_at(middle) == 1)
	_check("one at the edge of their reach knocks it down",
			await _pass_with_opponent_at(middle + Vector2(0.0, PassCut.REACH - 2.0)) == -1)
	_check("one out of reach doesn't", await _pass_with_opponent_at(middle + Vector2(0.0, 120.0)) == 0)
	_check("a tackler beside the passer can't block a hand pass",
			await _pass_with_opponent_at(FROM + Vector2(15.0, 12.0)) == 0)

	print("Pass cut checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var velocity := Vector2(400.0, 0.0)
	var near := PassCut.meeting_point(Vector2(200.0, 40.0), 180.0, Vector2.ZERO, velocity, 0.7, 0.1)
	_check("a defender steps into a kick they can reach", near.is_finite())
	_check("but not one they read too late",
			not PassCut.meeting_point(Vector2(200.0, 40.0), 180.0, Vector2.ZERO, velocity, 0.7, 0.6).is_finite())
	_check("a pass near an opponent is risky", PassCut.is_risky(Vector2.ZERO, Vector2(250.0, 0.0),
			[Vector2(130.0, 30.0)], PassCut.EXPECTED_READ))
	_check("a pass with nobody near isn't", not PassCut.is_risky(Vector2.ZERO, Vector2(250.0, 0.0),
			[Vector2(130.0, 300.0)], PassCut.EXPECTED_READ))


## Hand pass from FROM to a team-mate at TO, with one opponent held at `spot`. Returns the team
## that first gathers the ball, or -1 if it is knocked down on the way.
func _pass_with_opponent_at(spot: Vector2) -> int:
	_match._cancel_tackles()
	_match._play_state = 0   # LIVE
	var passer: AIPlayer = _match._team_a[7]
	var receiver: AIPlayer = _match._team_a[8]
	var opponent: AIPlayer = _match._team_b[7]
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	passer.global_position = FROM
	passer.pick_up_ball()
	_match._ball.global_position = FROM
	_match._ball.release_hand_pass(Vector2.RIGHT, BallPhysics.hand_pass_power_for_distance(FROM.distance_to(TO)), receiver)
	passer.is_carrying = false
	for i in 40:
		for p: AIPlayer in _match._all_players():
			p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
		passer.global_position = FROM + Vector2(-60.0, 0.0)
		receiver.global_position = TO
		opponent.global_position = spot
		await physics_frame
		if _match._ball.skid_time > 0.0:
			return -1
		if _match._ball.carrier != null:
			return (_match._ball.carrier as AIPlayer).team
	return -2


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
