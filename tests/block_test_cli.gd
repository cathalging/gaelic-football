extends SceneTree
## Checks blocking kicks, and a keeper reading a person's aim, in the played match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/block_test_cli.gd
## Exits with code 1 if any check fails.

const GAPS: Array[float] = [35.0, 60.0, 85.0]

var _match: Node = null
var _ball: Ball = null
var _failures := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rng.seed = 1
	_check_rules()
	_check_simulated()
	var config := MatchConfig.new()
	config.match_seed = 1
	var seat := MatchPlayerSlot.new()
	seat.team = 0
	seat.is_keyboard = false
	seat.device_id = 0
	config.slots.append(seat)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	for i in 3:
		await physics_frame
	_ball = _match._ball
	await _check_person_blocks()
	await _check_ai_blocks()
	await _check_reading()
	print("Block checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var here := Vector2.ZERO
	_check("in front of a kicker is a place to block from", BlockRules.is_placed(here, Vector2.RIGHT, Vector2(60, 10)))
	_check("behind them isn't", not BlockRules.is_placed(here, Vector2.RIGHT, Vector2(-30, 0)))
	_check("nor is too far off", not BlockRules.is_placed(here, Vector2.RIGHT, Vector2(120, 0)))
	_check("a ball over their hands isn't stopped",
			not BlockRules.stops(Vector2(40, 0), Vector2(30, 0), Vector2(38, 0), BlockRules.HEIGHT + 1.0, 0.1))
	_check("a kick pass can't be cut out right in front of the kicker, and a hand pass can",
			PassCut.cut_by([Vector2(60, 0)], [], here, Vector2(56, 0), Vector2(64, 0), true) == -1
			and PassCut.cut_by([Vector2(60, 0)], [], here, Vector2(56, 0), Vector2(64, 0)) == 0)


## They happen in simulated matches too, now and then.
func _check_simulated() -> void:
	var blocked := 0
	for i in 4:
		var runner := MatchRunner.new()
		runner.run(ClubData.new(), ClubData.new(), 1 + i)
		blocked += runner.kicks_blocked
	_check("kicks are blocked in simulated matches (%d in 4)" % blocked, blocked >= 4 and blocked <= 60)


## An AI goes low with a person in front of them, who presses `lead` seconds before the kick.
func _check_person_blocks() -> void:
	for gap in GAPS:
		_check("pressing on time blocks a shot from %d px away" % gap, await _blocks(gap, 0.15) == 10)
	_check("on the last of the white too", await _blocks(50.0, 0.03) >= 9)
	_check("pressing too early doesn't", await _blocks(50.0, 0.40) == 0)
	_check("nor does standing there", await _blocks(50.0, -1.0) == 0)
	_check("nor pressing once it has gone", await _blocks(35.0, -0.15) == 0)
	_check("mashing hardly ever does", await _blocks(50.0, INF) <= 5)


## How many of ten shots a person blocks.
func _blocks(gap: float, lead: float) -> int:
	var shooter: AIPlayer = _match._team_b[13]
	var me: AIPlayer = _match._team_a[3]
	var out := 0
	for i in 10:
		var spot := Vector2(shooter._goal_centre.x * 0.8, -70.0 + i * 15.0)
		_stage(shooter, spot)
		_match._assign(_match._slots[0], me)
		var to_goal := spot.direction_to(shooter._goal_centre)
		var before := me.stats.interceptions
		var struck := false
		var since := 0.0
		shooter.is_carrying = true
		for step in 90:
			_clear([shooter, me])
			if me.block_time <= 0.0 and me._stun_timer <= 0.0:
				me.global_position = spot + to_goal * gap
			me.reset_tackle_chance()
			var seconds := step / 60.0
			var kick_at := KickPower.charge_time(AIPlayer.AI_GOAL_POWER)
			if not struck and seconds < kick_at:
				shooter.global_position = spot
				shooter.wind_up(seconds)
			elif not struck:
				struck = true
				shooter.strike(shooter._goal_centre)
			else:
				since += 1.0 / 60.0
			if lead == INF:
				if step % 6 == 0:
					_match._on_tackle_pressed(_match._slots[0])
			elif lead != -1.0 and is_equal_approx(step, roundf((kick_at - lead) * 60.0)):
				_match._on_tackle_pressed(_match._slots[0])
			await physics_frame
			if me.stats.interceptions > before or since > 0.3:
				break
		out += mini(me.stats.interceptions - before, 1)
	return out


## AI players time their own, and one who guesses wrong is past helping.
func _check_ai_blocks() -> void:
	var shooter: AIPlayer = _match._team_a[13]
	var blocker: AIPlayer = _match._team_b[3]
	_match._assign(_match._slots[0], shooter)
	var went := 0
	var blocked := 0
	for i in 120:
		var spot := Vector2(shooter._goal_centre.x * 0.8, -70.0 + (i % 10) * 15.0)
		_stage(shooter, spot)
		var before := blocker.stats.interceptions
		var has_gone := false
		shooter._shot = &"goal"
		shooter._shoot_held_t = 0.0
		var hold := _rng.randf_range(0.45, 0.95)
		for step in 90:
			_clear([shooter, blocker])
			if step / 60.0 < hold:
				_ball.dead = false
				shooter._shot = &"goal"
				shooter._shoot_held_t = step / 60.0
				shooter.aim_dir = shooter._attack_dir
				shooter.global_position = spot
				shooter.velocity = Vector2.ZERO
				_match._slots[0]._pressed["goal"] = true
				if blocker.block_time <= 0.0 and blocker._stun_timer <= 0.0:
					blocker.global_position = spot + shooter._attack_dir * 60.0
				blocker._tackle_ring = 0.0
				blocker._engage_time = 0.0
				_match._update_blocks(1.0 / 60.0)
			elif shooter.is_carrying:
				_match._slots[0]._pressed["goal"] = false
				shooter._end_shot()
				shooter.is_carrying = false
				shooter._shoot_ball(shooter._attack_dir, 0.6, true, 0.0)
			has_gone = has_gone or blocker.block_time > 0.0
			await physics_frame
			if blocker.stats.interceptions > before or step / 60.0 > hold + 0.3:
				break
		went += int(has_gone)
		blocked += mini(blocker.stats.interceptions - before, 1)
	_check("AI players go for some blocks (%d of 120) and time some of them (%d)" % [went, blocked],
			went >= 30 and went <= 100 and blocked >= 8 and blocked < went)


## A person who switches corners late scores more than one who aims at the same one all along.
func _check_reading() -> void:
	var steady := await _goals(false)
	var late := await _goals(true)
	_check("switching corners late beats the keeper more often (%d of 60, against %d)" % [late, steady], late > steady + 5)
	_check("and a steady corner is still worth a go", steady >= 12)


func _goals(switches: bool) -> int:
	var shooter: AIPlayer = _match._team_a[13]
	var keeper: AIPlayer = _match._team_b[0]
	var goal := shooter._goal_centre
	var out := 0
	for i in 60:
		var spot := goal + Vector2(-150.0, -30.0 + (i % 7) * 10.0)
		_stage(shooter, spot)
		keeper.global_position = Goalkeeping.guard_spot(spot, goal.x)
		var side := 1.0 if i % 2 == 0 else -1.0
		var goals: int = _match._home_goals
		for step in 100:
			_clear([shooter, keeper])
			if step < 42:
				var y := 34.0 * side * (-1.0 if switches and step < 34 else 1.0)
				shooter.global_position = spot
				shooter.velocity = Vector2.ZERO
				shooter._shot = &"goal"
				shooter._shoot_held_t = 0.0
				_match._slots[0]._pressed["goal"] = true
				shooter._run_line = Vector2.ZERO
				shooter._aim_y = y
			elif step == 42:
				_match._slots[0]._pressed["goal"] = false
				shooter._end_shot()
				shooter.is_carrying = false
				shooter._shoot_ball(spot.direction_to(goal + Vector2(0.0, 34.0 * side)), 0.65, true, 0.0)
				shooter._stun_timer = 3.0
			await physics_frame
			if _match._home_goals > goals or (step > 45 and _ball.shooter == null):
				break
		out += _match._home_goals - goals
	return out


# ── Staging ───────────────────────────────────────────────────────────────────

func _stage(player: AIPlayer, spot: Vector2) -> void:
	_match._finish_replay()
	_match._resume_play()
	_match._foul.close()
	_match._match_time = 0.0
	_match._kickout_team = -1
	_match._save_rolled = false
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	_clear([player])
	player.global_position = spot
	_match._give_ball_to(player, spot)


func _clear(kept: Array) -> void:
	for p: AIPlayer in _match._all_players():
		if p not in kept:
			p.global_position = Vector2(-200.0 + p.jersey * 25.0, 300.0 + p.team * 60.0)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
