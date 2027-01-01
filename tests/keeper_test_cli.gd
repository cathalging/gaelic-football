extends SceneTree
## Checks how goalkeepers stand, dive and read a shot in the played match: that the same shot always ends the same way,
## and that placing it is what scores.
## Run: godot --headless --fixed-fps 60 --path . -s tests/keeper_test_cli.gd
## Add "-- map" to print what happens to low shots from all over, with no aim error: G goal, S saved.
## Exits with code 1 if any check fails.

const POWER := 0.65

var _match: Node = null
var _ball: Ball = null
var _shooter: AIPlayer = null
var _keeper: AIPlayer = null
var _goal := Vector2.ZERO
var _dived := false
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var config := MatchConfig.new()
	config.match_seed = 1
	var seat := MatchPlayerSlot.new()
	seat.is_keyboard = false
	config.slots.append(seat)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _steps(3)
	_ball = _match._ball
	_ball.wind = Vector2.ZERO
	_shooter = _match._team_a[13]
	_keeper = _match._team_b[0]
	_goal = _shooter._goal_centre
	if "map" in OS.get_cmdline_user_args():
		await _print_map()
	else:
		_check_rules()
		await _check_standing()
		await _check_placing()
		await _check_dropping()
		await _check_moving_across()
		await _check_penalties()
		print("Keeper checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var ball := _goal + Vector2(-100.0, 150.0)
	var spot := Goalkeeping.guard_spot(ball, _goal.x)
	var near := (_goal + Vector2(0.0, PitchGeometry.GOAL_HW) - ball).angle_to(spot - ball)
	var far := (spot - ball).angle_to(_goal - Vector2(0.0, PitchGeometry.GOAL_HW) - ball)
	_check("from out wide there is as much to cover on both sides", absf(near - far) < 0.06)
	_check("they stay back when the ball is far out", absf(Goalkeeping.guard_spot(_goal * 0.5, _goal.x).x) \
			> absf(Goalkeeping.guard_spot(_goal * 0.85, _goal.x).x) + 10.0)
	_check("better hands reach further", Goalkeeping.reach(90.0, 0.3) > Goalkeeping.reach(40.0, 0.3) + 3.0)
	_check("nobody stops a ball behind them in a dive as they would one in front",
			Goalkeeping.reach(50.0, 0.3, true) < Goalkeeping.reach(50.0, 0.3))


## Where somebody aims tells a keeper nothing.
func _check_standing() -> void:
	var stood: Array[Vector2] = []
	for aim_y: float in [-45.0, 0.0, 45.0]:
		await _stage(Vector2(150.0, 20.0))
		for i in 40:
			_hold(Vector2(150.0, 20.0))
			_shooter._shot = &"goal"
			_shooter._shoot_held_t = 0.0
			_match._slots[0]._pressed["goal"] = true
			_shooter._aim_y = aim_y
			await physics_frame
		stood.append(_keeper.global_position)
		_match._slots[0]._pressed["goal"] = false
		_shooter._end_shot()
	_check("a keeper stands in the same place whatever corner is aimed at",
			stood[0].distance_to(stood[1]) < 0.5 and stood[0].distance_to(stood[2]) < 0.5)


func _check_placing() -> void:
	for distance: float in [90.0, 150.0, 210.0]:
		_check("down the middle from %d px is always saved, without a dive" % distance,
				await _goals(Vector2(distance, 0.0), 0.0) == 0 and not _dived)
		_check("just inside the post from there is always a goal", await _goals(Vector2(distance, 0.0), 52.0) == 3
				and await _goals(Vector2(distance, 0.0), -52.0) == 3)
	_check("the closer, the more there is to aim at", await _goals(Vector2(90.0, 0.0), 44.0) == 3
			and await _goals(Vector2(210.0, 0.0), 40.0) == 0)
	_check("a curler that ends up in the middle is saved", await _goals(Vector2(150.0, 0.0), 0.0, 1.0) == 0
			and await _goals(Vector2(150.0, 0.0), 0.0, -1.0) == 0)


## Long shots that come in just under the bar: read all the way by a keeper in place, and not by one who is off their line.
func _check_dropping() -> void:
	var saved := 0
	var beaten := 0
	var shots := 0
	for distance: float in [300.0, 400.0, 500.0]:
		for height: float in [10.0, 25.0]:
			for y: float in [0.0, 35.0]:
				var power := _power_to_drop_in(distance, height)
				shots += 1
				saved += 1 - int(await _is_goal(Vector2(distance, 0.0), y, power, false))
				await _stage(Vector2(distance, 0.0))
				_keeper.global_position = _goal - Vector2(220.0, 0.0)
				beaten += int(await _is_goal(Vector2(distance, 0.0), y, power, false, 0.0, false)) if distance < 450.0 else 0
	_check("a keeper in place reads a dropping shot (%d of %d)" % [saved, shots], saved == shots)
	_check("one caught off their line can be lobbed (%d)" % beaten, beaten >= 3)


func _power_to_drop_in(distance: float, height: float) -> float:
	var best := 0.0
	var nearest := INF
	for i in 200:
		var launch := BallPhysics.shot(Vector2.RIGHT, i / 200.0, false)
		var t: float = distance / launch["velocity"].x
		var h: float = launch["height"] + launch["vertical_speed"] * t - 0.5 * BallPhysics.GRAVITY * t * t
		if absf(h - height) < nearest:
			nearest = absf(h - height)
			best = i / 200.0
	return best


## A ball moved across the goal quickly beats a keeper who would have been there.
func _check_moving_across() -> void:
	var spot := Vector2(150.0, 70.0)
	var settled := await _is_goal(spot, 32.0, POWER, true)
	await _stage(spot)
	_keeper.global_position = Goalkeeping.guard_spot(_goal + Vector2(-150.0, -90.0), _goal.x)
	var caught := await _is_goal(spot, 32.0, POWER, true, 0.0, false)
	_check("a shot that is saved goes in when the ball has just come across", not settled and caught)


## Inside a post mostly beats them, and down the middle mostly doesn't.
func _check_penalties() -> void:
	var scored := [0, 0, 0]
	var aims: Array[float] = [0.0, 38.0, 51.0]
	for i in 60:
		var spot := Vector2(Referee.PENALTY_DIST, 0.0)
		await _stage(spot)
		_keeper.guards_penalty = true
		_keeper.global_position = _keeper._guard_spot()
		scored[i % 3] += int(await _is_goal(spot, aims[i % 3] * (1.0 if i % 2 == 0 else -1.0), POWER, true, 0.0, false))
		_keeper.guards_penalty = false
	_check("penalties of 20: just inside the post %d, a bit in from it %d, down the middle %d" % [scored[2], scored[1], scored[0]],
			scored[2] >= 18 and scored[1] >= 8 and scored[1] <= 17 and scored[0] >= 8 and scored[0] <= 18)


## How many of three go in.
func _goals(off: Vector2, y: float, bend := 0.0) -> int:
	var out := 0
	for i in 3:
		out += int(await _is_goal(off, y, POWER, true, bend))
	return out


## Shoot from `off` in front of goal at `y` along the line, with no aim error.
func _is_goal(off: Vector2, y: float, power: float, is_low: bool, bend := 0.0, sets_up := true) -> bool:
	if sets_up:
		await _stage(off)
	var spot := _spot(off)
	var goals: int = _match._home_goals
	_shooter.is_carrying = false
	_ball.shooter = _shooter
	_ball.last_touch_team = 0
	_ball.release_kick(spot.direction_to(_goal + Vector2(0.0, y)), power, is_low, bend)
	_shooter._stun_timer = 3.0
	_dived = false
	for i in 150:
		_clear()
		await physics_frame
		_dived = _dived or _keeper.is_diving()
		if _match._home_goals > goals:
			return true
		if _ball.shooter == null or _ball.carrier != null:
			break
	return false


func _print_map() -> void:
	for across: float in [0.0, 100.0]:
		for distance: float in [90.0, 150.0, 210.0, 270.0]:
			var line := "%3d,%3d  " % [distance, across]
			for y in range(-54, 55, 9):
				line += "G" if await _is_goal(Vector2(distance, across), y, POWER, true) else "S"
			print(line)


# ── Staging ───────────────────────────────────────────────────────────────────

func _spot(off: Vector2) -> Vector2:
	return _goal + Vector2(-off.x * signf(_goal.x), off.y)


func _stage(off: Vector2) -> void:
	_match._finish_replay()
	_match._resume_play()
	_match._foul.close()
	_match._match_time = 0.0
	_match._kickout_team = -1
	_match._save_rolled = false
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	_match._give_ball_to(_shooter, _spot(off))
	_keeper.global_position = Goalkeeping.guard_spot(_spot(off), _goal.x)
	for i in 2:   # for the match to see where the ball is
		_hold(off)
		await physics_frame


func _hold(off: Vector2) -> void:
	_clear()
	_shooter.global_position = _spot(off)
	_shooter.velocity = Vector2.ZERO


func _clear() -> void:
	for p: AIPlayer in _match._all_players():
		if p != _shooter and p != _keeper:
			p.global_position = Vector2(-200.0 + p.jersey * 25.0, 300.0 + p.team * 60.0)


func _steps(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	_failures += int(not passed)
