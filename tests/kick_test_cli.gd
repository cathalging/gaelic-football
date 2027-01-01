extends SceneTree
## Checks charging kicks, the power bar's stages and hand passes in the played match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/kick_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(-200.0, 40.0)
const IN_RANGE := Vector2(500.0, 40.0)

var _match: Node = null
var _seat: PlayerInput = null
var _ball: Ball = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_stages()
	_check_distance()
	_check_ring_speed()
	await _start_match()
	await _check_hand_pass()
	await _check_kick_pass()
	await _check_buttons()
	_check_shot_rules()
	await _check_lining_up()
	await _check_ai_charges()
	await _check_spam()
	print("Kick checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_stages() -> void:
	_check("the green is accurate", KickPower.spread(KickPower.RISKY_FROM) == 0.0)
	_check("the amber costs a little, the red a lot", is_equal_approx(
			KickPower.spread(KickPower.WILD_FROM), KickPower.RISKY_SPREAD)
			and is_equal_approx(KickPower.spread(1.0), KickPower.WILD_SPREAD))
	var steady := true
	for i in 100:
		var step := KickPower.spread((i + 1) / 100.0) - KickPower.spread(i / 100.0)
		steady = steady and step >= 0.0 and step < 0.02
	_check("accuracy falls away with no jumps", steady)


## Nothing goes farther than a full kick pass but a shot, which is only on near goal.
func _check_distance() -> void:
	var steady := true
	var true_back := true
	for i in 100:
		var far := BallPhysics.kick_pass_distance(i / 100.0)
		steady = steady and BallPhysics.kick_pass_distance((i + 1) / 100.0) > far
		true_back = true_back and absf(BallPhysics.kick_pass_distance(BallPhysics.kick_pass_power_for_distance(far)) - far) < 10.0
	_check("more power is always a longer kick pass", steady)
	_check("the power for a distance gives that distance", true_back)
	_check("an AI's longest pass is in the green", BallPhysics.kick_pass_power_for_distance(AIBrain.LONGEST_PASS) < KickPower.RISKY_FROM + 0.02)


func _check_ring_speed() -> void:
	var quicker := true
	for degrees in range(0, 181, 5):
		quicker = quicker and TackleRules.fill_time(degrees, TackleRules.CHARGING_RATE) < TackleRules.fill_time(degrees)
	_check("the ring fills faster against a charging kick, from every angle", quicker)


func _check_hand_pass() -> void:
	var passer := await _give_ball(_match._team_a[7])
	_seat._pressed["pass"] = true
	await _frames(6)
	_check("a hand pass doesn't bring the tackle on", passer.is_winding_up() and not passer.is_charging_kick())
	_seat._pressed["pass"] = false
	await _frames(1)
	_check("a tap is a hand pass, and goes at once", not passer.is_carrying and _ball.shooter == null
			and _ball.vertical_speed <= BallPhysics.HAND_PASS_V0)
	for gap: float in [60.0, 100.0, 140.0]:
		passer = await _give_ball(_match._team_a[7])
		var mate: AIPlayer = _match._team_a[8]
		mate.global_position = SPOT + passer.aim_dir * gap
		mate.velocity = Vector2.ZERO
		var kick := passer.next_kick()
		var reach := BallPhysics.hand_pass_distance(kick["power"])
		_check("a hand pass drops to a team-mate %d px away" % gap, absf(reach - gap) < 5.0)
		mate.global_position = Vector2(600.0, 400.0)
	passer = await _give_ball(_match._team_a[7])
	_check("with nobody in line it goes full length", passer.next_kick()["power"] == 1.0)


func _check_kick_pass() -> void:
	for power: float in [0.5, 1.0]:
		var widest := 0.0
		for i in 12:
			var passer := await _give_ball(_match._team_a[7])
			var aim := passer.aim_dir
			passer._pass_held = true
			passer._pass_held_t = KickPower.charge_time(power)
			if i == 0:
				_check("charging a kick brings the tackle on", passer.is_charging_kick())
				_check("the preview shows the error at power %.1f" % power,
						is_equal_approx(passer.next_kick()["spread"], KickPower.spread(power)))
			passer._human_kick_pass(power)
			widest = maxf(widest, absf(aim.angle_to(_ball.velocity)))
		if power == 0.5:
			_check("a kick pass in the green goes where it is aimed", widest < 0.001)
		else:
			_check("a kick pass in the red strays, but no more than shown",
					widest > 0.02 and widest <= KickPower.WILD_SPREAD + 0.001)


## Holding pass kicks it, shoot lifts it and goal keeps it low, but not straight after winning it.
func _check_buttons() -> void:
	for each: Array in [["pass", KickForecast.KICK_PASS], ["shoot", KickForecast.POINT], ["goal", KickForecast.GOAL]]:
		var kicker := await _give_ball(_match._team_a[7])
		kicker.global_position = IN_RANGE
		kicker._had_ball_t = 1.0
		_seat._pressed[each[0]] = true
		await _frames(30)
		_check("holding %s charges it" % each[0], kicker.is_charging_kick() and kicker.next_kick()["kind"] == each[1])
		var launch := KickForecast.launch(each[1], Vector2.LEFT, kicker.windup_power())
		_seat._pressed[each[0]] = false
		await _frames(1)
		_check("...and letting go kicks it", not kicker.is_carrying
				and (_ball.shooter == kicker) == (each[0] != "pass")
				and absf(_ball.vertical_speed - launch["vertical_speed"]) < 15.0)
	for button: String in ["shoot", "goal"]:
		var kicker := await _give_ball(_match._team_a[7])
		kicker._had_ball_t = 1.0
		_seat._pressed[button] = true
		await _frames(30)
		_check("too far out for a shot, %s is a kick pass" % button, kicker.next_kick()["kind"] == KickForecast.KICK_PASS
				and not kicker.is_shooting() and kicker.tackle_rate() == TackleRules.CHARGING_RATE)
		kicker.global_position = IN_RANGE
		await _frames(2)
		_check("...and a shot once the run brings them into range", kicker.is_lining_up() and kicker.is_shooting())
		kicker.cancel_windup()
		kicker.global_position = SPOT
		await _frames(1)
		_seat._pressed[button] = false
		await _frames(1)
		kicker._shot = StringName(button)
		kicker._shoot_held_t = 0.5
		await _frames(1)
		_check("...and let go from out there, it is nobody's shot", not kicker.is_carrying and _ball.shooter == null)
	var winner := await _give_ball(_match._team_a[7])
	_seat._pressed["goal"] = true
	await _frames(20)
	_seat._pressed["goal"] = false
	await _frames(2)
	_check("a press just after winning the ball doesn't kick it away", winner.is_carrying)


func _check_shot_rules() -> void:
	var goal := Vector2(300.0, 0.0)
	var down := Vector2(0.0, 140.0)
	_check("running at goal gives a straight shot", ShotRules.curl(Vector2(140.0, 20.0), Vector2.RIGHT) == 0.0)
	_check("standing still too", ShotRules.curl(Vector2(0.0, 5.0), Vector2.RIGHT) == 0.0)
	_check("running to their right curls it with the right foot", ShotRules.curl(down, Vector2.RIGHT) == 1.0
			and ShotRules.is_strong_foot(1.0, PlayerData.Foot.RIGHT)
			and not ShotRules.is_strong_foot(1.0, PlayerData.Foot.LEFT)
			and ShotRules.is_strong_foot(-1.0, PlayerData.Foot.LEFT))
	var wide := Vector2(200.0, 250.0)
	var error := func(bend: float, near: float, power: float) -> float:
		return ShotRules.error(wide, wide.normalized(), near, bend, PlayerData.Foot.RIGHT, power)
	_check("from out wide, the strong foot is best and the weak foot worst",
			error.call(1.0, 500.0, 1.0) < error.call(0.0, 500.0, 1.0)
			and error.call(0.0, 500.0, 1.0) < error.call(-1.0, 500.0, 1.0))
	_check("pressure and hurry both cost accuracy", error.call(0.0, 20.0, 1.0) > error.call(0.0, 500.0, 1.0)
			and error.call(0.0, 500.0, 0.1) > error.call(0.0, 500.0, 1.0))
	var worst := 0.0
	var sides := true
	for is_goal: bool in [false, true]:
		for bend: float in [-1.0, -0.4, 0.4, 1.0]:
			for from: Vector2 in [Vector2(600.0, -240.0), Vector2(760.0, 90.0), Vector2(450.0, 0.0)]:
				var aim := from.direction_to(Vector2(PitchGeometry.HALF_LENGTH, 20.0))
				var kick := ShotRules.launch(from, aim, 0.6, is_goal, bend)
				var f := KickForecast.run(from, kick["velocity"], kick["height"], kick["vertical_speed"], kick["curl"],
						1.0 / 60.0, true)
				worst = maxf(worst, absf(aim.cross(f.end - from)))
				sides = sides and signf(aim.cross(kick["velocity"])) == signf(bend)
	_check("a curled shot sets off to the side they run to", sides)
	_check("a curled shot ends up where it is aimed (%.1f px off)" % worst, worst < 3.0)


## Holding shoot: the run is kept, the stick aims, tackles come quicker and the match slows a little.
func _check_lining_up() -> void:
	var shooter := await _give_ball(_match._team_a[13])
	shooter.global_position = Vector2(620.0, -200.0)
	_stick(Vector2.DOWN)
	await _frames(20)
	_seat._pressed["shoot"] = true
	await _frames(3)
	_check("holding shoot lines it up", shooter.is_lining_up() and shooter.tackle_rate() > TackleRules.CHARGING_RATE)
	_check("aiming at the near side when running across", shooter._aim_y == AIPlayer.AIM_REACH)
	_stick(Vector2.UP)
	await _frames(30)
	_check("the stick moves the aim and not the player", shooter._aim_y < 40.0
			and shooter.velocity.y > 50.0 and absf(shooter.velocity.x) < 5.0)
	_check("the match slows, but only a little", is_equal_approx(Engine.time_scale, ShotPace.SLOWEST))
	_check("and the preview curls", shooter.next_kick()["bend"] > 0.9)
	_stick(Vector2.ZERO)
	await _frames(60)
	_check("not for ever", Engine.time_scale == 1.0)
	_seat._pressed["sprint"] = true
	await _frames(1)
	_seat._pressed["sprint"] = false
	_check("a dash pulls out of it", shooter.is_carrying and not shooter.is_lining_up())
	_seat._pressed["shoot"] = false
	await _frames(2)
	_check("and then letting go does nothing", shooter.is_carrying)
	var foe: AIPlayer = _match._team_b[7]
	await _give_ball(foe)
	_match._assign(_seat, _match._team_a[7])
	_match._team_a[7].global_position = SPOT + Vector2(-90.0, 0.0)
	foe._begin_ai_shot(false)
	await _frames(12)
	_check("a defender gets the slower pace too", Engine.time_scale < 0.95)
	foe.cancel_windup()
	await _frames(15)


func _stick(way: Vector2) -> void:
	for axis: Array in [[JOY_AXIS_LEFT_X, way.x], [JOY_AXIS_LEFT_Y, way.y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = axis[0]
		e.axis_value = axis[1]
		Input.parse_input_event(e)
	Input.flush_buffered_events()


## An AI has to charge a kick too, and losing the ball stops it.
func _check_ai_charges() -> void:
	var carrier: AIPlayer = _match._team_b[7]
	await _give_ball(carrier)
	carrier._begin_ai_shot(false)
	var ticks := 0
	while carrier.is_carrying and ticks < 120:
		carrier.global_position = SPOT
		await physics_frame
		ticks += 1
	var wanted := KickPower.charge_time(ShotRules.point_power(SPOT, carrier._goal_centre)) * 60.0
	_check("an AI takes time over a kick", absf(ticks - wanted) <= 3.0)
	await _give_ball(carrier)
	carrier._begin_ai_shot(false)
	_match._team_a[7].steal_from(carrier)
	_check("a tackle stops the kick", not carrier.is_charging_kick())


## Even against a carrier who never stops charging, mashing tackle must not win the ball.
func _check_spam() -> void:
	for gap: int in [4, 8, 10]:
		var wins := 0
		for degrees: float in [0.0, 90.0, 180.0]:
			var carrier: AIPlayer = _match._team_b[7]
			await _give_ball(carrier)
			var defender: AIPlayer = _match._team_a[7]
			_match._assign(_seat, defender)
			for i in 120:
				_seat._pressed["tackle"] = i % gap < gap / 2
				carrier._begin_ai_kick(KickForecast.POINT, 1.0)
				carrier.global_position = SPOT
				carrier.facing = Vector2.LEFT
				carrier.steps_taken = 0.0
				defender.global_position = SPOT + Vector2(-40.0, 0.0).rotated(deg_to_rad(degrees))
				await physics_frame
				if not carrier.is_carrying:
					wins += int(_match._play_state == 0 and not carrier.is_down())
					break
			_seat._pressed["tackle"] = false
		_check("mashing every %d frames doesn't win it from a charging carrier" % gap, wins == 0)


func _start_match() -> void:
	var config := MatchConfig.new()
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = false   # aims where the player faces
	slot.team = 0
	config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_seat = _match._slots[0]
	_ball = _match._ball


## Put the ball in `player`'s hands at SPOT, with everyone else well out of the way.
func _give_ball(player: AIPlayer) -> AIPlayer:
	_match._cancel_tackles()
	_match._play_state = 0   # LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
		p.global_position = Vector2(100.0 + p.jersey * 40.0, 450.0 * (1 if p.team == 0 else -1))
	player.global_position = SPOT
	player.pick_up_ball()
	if player.team == 0:
		_match._assign(_seat, player)
	await _frames(2)
	return player


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
