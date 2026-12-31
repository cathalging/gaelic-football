extends SceneTree
## Checks the contest for a high ball: timing, punches, position, spamming, who a person is
## given, and that neither side is favoured.
## Run: godot --headless --fixed-fps 60 --path . -s tests/high_ball_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(100.0, 0.0)
const KICK_FROM := Vector2(-360.0, 0.0)
const FAR := Vector2(-700.0, 400.0)
const PITCH_MORE := PitchGeometry.HALF_LENGTH - 900.0   # the places below are for a goal line at 900

var _match: Node = null
var _seat: PlayerInput = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	_check_ai_levels()
	await _start_match()
	await _check_timing()
	await _check_spam()
	await _check_handover()
	await _check_switching()
	await _check_contesting()
	await _check_own_kickout()
	await _check_view()
	_check_mark_rule()
	await _check_mark()
	await _check_throw_in()
	print("High ball checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


# ── The rules on their own ────────────────────────────────────────────────────

const NEVER := INF

## Player 0 (home) against player 1 (away), at `a` and `b` from the landing spot along the ball's path,
## pressing `ta` and `tb` seconds before their own best moments. `reach_a` is HighBall.reach_of().
## Returns settle().
func _contest(a: float, b: float, ta: float, tb: float, punch_b := false, rng_seed := 1, reach_a := 0.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var ball := HighBall.begin(Vector2.ZERO, Vector2(400, 0), Vector2.ZERO, 5.0, 150.0, [0, 1], [reach_a, 0.0], rng)
	var at := PackedVector2Array([ball.spot + Vector2(a, 0), ball.spot + Vector2(b, 0)])
	while ball.time_left > 0.0:
		if ta != NEVER and ball.time_until(0, at[0]) <= ta:
			ball.press(0, false, at[0])
		if tb != NEVER and ball.time_until(1, at[1]) <= tb:
			ball.press(1, punch_b, at[1])
		var result := ball.settle(false, [0, 1], at, rng)
		if result["player"] != -1:
			return result
		ball.time_left -= 1.0 / 60.0
	return ball.settle(true, [0, 1], at, rng)


func _check_rules() -> void:
	const CATCH := HighBall.Outcome.CATCH
	const BREAK := HighBall.Outcome.BREAK
	const POSITION := HighBall.Outcome.POSITION
	_expect("a perfect press beats a sloppy one", _contest(0, 0, 0.0, 0.1), CATCH, 0)
	_expect("…whichever side it is", _contest(0, 0, 0.1, 0.0), CATCH, 1)
	_expect("a clean catch beats an early touch", _contest(0, 0, 0.3, 0.0), CATCH, 1)
	_expect("an early touch only breaks it", _contest(0, 0, 0.25, NEVER), BREAK, 0)
	_expect("so does a late one", _contest(0, 0, -0.2, NEVER), BREAK, 0)
	_expect("a miss leaves it to the opponent", _contest(0, 5, 0.5, NEVER), POSITION, 1)
	_expect("with no press the nearest gets it", _contest(3, 25, NEVER, NEVER), POSITION, 0)
	_expect("…or the one in front", _contest(9, -9, NEVER, NEVER), POSITION, 1)
	_expect("equal timing goes to the player in front", _contest(-10, 10, 0.0, 0.0), CATCH, 0)
	_expect("a punch is easier to time", _contest(0, 0, 0.15, 0.15, true), HighBall.Outcome.PUNCH, 1)
	_expect("equal timing goes to the one who gets up higher", _contest(0, 0, 0.0, 0.0, false, 1, 1.0), CATCH, 0)
	_expect("…and not to a small one", _contest(0, 0, 0.0, 0.0, false, 1, -1.0), CATCH, 1)
	_expect("a perfect press wins from the worse place", _contest(20, -5, 0.06, 0.09), CATCH, 0)
	_expect("…two of them go to the better placed", _contest(20, -5, 0.0, 0.06), CATCH, 1)
	_expect("neither perfect: the better timing wins from anywhere", _contest(20, -5, 0.10, 0.12), CATCH, 0)
	_check_placing()
	_expect("…but good timing beats height", _contest(0, 0, 0.08, 0.0, false, 1, 1.0), CATCH, 1)
	_check("height and jump both count", HighBall.reach_of(1.0625, 70) == 1.0 and HighBall.reach_of(0.9375, 30) == -1.0
			and HighBall.reach_of(1.0, 50) == 0.0 and HighBall.reach_of(1.0, 60) > 0.0 and HighBall.reach_of(1.03, 50) > 0.0)
	var ball := HighBall.new()
	ball.heading = Vector2.RIGHT
	ball.speed = 400.0
	_check("in front of the spot is sooner", ball.moment(Vector2(-15, 0), 0.0) > ball.moment(Vector2.ZERO, 0.0))
	_check("so is high up", ball.moment(Vector2.ZERO, 1.0) > ball.moment(Vector2.ZERO, 0.0))
	# About the slowest of people: 0.25 s to see it and 0.05 s for the button and the screen.
	_check("waiting for the white is soon enough", HighBall.grade_of(-HighBall.CATCH_EARLY + 0.3, false) == HighBall.Grade.GOOD)
	var home := 0
	for i in 400:
		home += int(_contest(0, 0, 0.0, 0.0, false, i + 1)["player"] == 0)
	_check("a dead heat is even (%d of 400)" % home, absi(home - 200) < 40)
	var rng := RandomNumberGenerator.new()
	_check("a hand pass isn't a high ball", HighBall.begin(Vector2.ZERO, Vector2(500, 0), Vector2.ZERO,
			BallPhysics.HAND_PASS_H0, BallPhysics.HAND_PASS_V0, [0, 1], [0.0, 0.0], rng) == null)


## The mark on the grass says who would win with two perfect presses, and the words say why they lost.
func _check_placing() -> void:
	var ball := HighBall.begin(Vector2.ZERO, Vector2(400, 0), Vector2.ZERO, 5.0, 150.0, [0, 1], [0.0, 1.0], RandomNumberGenerator.new())
	var spots := func(a: Vector2, b: Vector2) -> PackedVector2Array: return PackedVector2Array([ball.spot + a, ball.spot + b])
	ball._punches = {0: false, 1: false}
	ball._offsets = {0: 0.0, 1: 0.0}
	for place: Array in [["nearer", Vector2(0, 30), Vector2(0, -3), 1, HighBall.Reason.NEARER], ["in front", Vector2(9, 0), Vector2(-9, 0), 1, HighBall.Reason.IN_FRONT],
			["higher", Vector2(0, 10), Vector2(0, -10), 1, HighBall.Reason.HIGHER]]:
		var at: PackedVector2Array = spots.call(place[1], place[2])
		_check("the mark shows who is %s" % place[0], ball.favourite(at) == place[3])
		_check("…and the words say it", ball.why_lost(0, 1, at) == place[4])
	_check("the mark favours us when we are nearer", ball.favourite(spots.call(Vector2.ZERO, Vector2(0, 35))) == 0)
	_check("nobody is favoured with nobody near", ball.favourite(spots.call(Vector2(0, 300), Vector2(0, -300))) == -1)
	ball._offsets = {0: 0.1, 1: 0.0}
	_check("a worse press lost on timing", ball.why_lost(0, 1, spots.call(Vector2(9, 0), Vector2(-9, 0))) == HighBall.Reason.TIMING)


## Two AI players under the same ball: better levels catch more, and neither side is favoured.
func _check_ai_levels() -> void:
	var last := -1
	for level: Difficulty.Level in Difficulty.Level.values():
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var counts := {}
		var wins := [0, 0]
		for i in 1000:
			var ball := HighBall.begin(Vector2.ZERO, Vector2(400, 0), Vector2.ZERO, 5.0, 150.0, [0, 1], [0.0, 0.0],
					rng, [Difficulty.of(level).catch_timing, Difficulty.of(level).catch_timing])
			var at := PackedVector2Array([ball.spot + Vector2(0, 9), ball.spot - Vector2(0, 9)])
			var result := {"player": -1}
			while result["player"] == -1:
				ball.time_left -= 1.0 / 60.0
				ball.ai_presses([0, 1], at)
				result = ball.settle(ball.time_left <= 0.0, [0, 1], at, rng)
				if ball.time_left <= 0.0:
					break
			var outcome: int = result["outcome"]
			counts[outcome] = counts.get(outcome, 0) + 1
			if result["player"] != -1:
				wins[result["player"]] += 1
		var caught: int = counts.get(HighBall.Outcome.CATCH, 0)
		print("      %s: %d caught, %d broken, %d on position, %d missed; wins %s" % [Difficulty.NAMES[level],
				caught, counts.get(HighBall.Outcome.BREAK, 0), counts.get(HighBall.Outcome.POSITION, 0),
				counts.get(HighBall.Outcome.NONE, 0), wins])
		_check("AI timing improves with the level", caught > last)
		_check("neither side is favoured", absi(wins[0] - wins[1]) < 120)
		last = caught


# ── In the match ──────────────────────────────────────────────────────────────

func _check_timing() -> void:
	var clean := HighBall.IDEAL
	_check("a well-timed press catches it", await _drop(clean, "tackle") == "home")
	_check("a well-timed punch sends it away", await _drop(clean, "pass") == "loose")
	_check("a press 0.3 s after it turns white catches it", await _drop(clean, "tackle", 0, false, 0.3) == "home")
	_check("an early press breaks it", await _drop(clean + 0.26, "tackle") == "loose")
	_check("a very early press loses it", await _drop(0.85, "tackle") == "away")
	_check("no press loses it to the player in front", await _drop(0.0, "tackle") == "away")
	_check("play doesn't slow down", Engine.time_scale == 1.0)


func _check_spam() -> void:
	for gap: int in [4, 8, 12]:
		_check("mashing every %d frames doesn't win it" % gap, await _drop(0.0, "tackle", gap) != "home")
	_check("holding the button doesn't win it", await _drop(9.0, "tackle", 0, true) != "home")


## Drop a high ball between a person and an opponent who never presses but is better placed.
## The person presses `action` `at` seconds before it lands (0 = never), or mashes it every
## `mash` frames. With `reaction` they press that long after their player turns white instead. Returns who has it just after: "home", "away" or "loose".
func _drop(at: float, action: String, mash := 0, hold := false, reaction := 0.0) -> String:
	var me: AIPlayer = _match._team_a[9]
	var foe: AIPlayer = _match._team_b[4]
	await _kick(KICK_FROM, _match._team_a[7])
	var pressed := false
	var white := 0.0
	for i in 120:
		_match._assign(_seat, me)
		if _match._high_ball != null:
			_match._high_ball._ai_offsets.fill(9.0)   # the opponent never presses
			var spot: Vector2 = _match._high_ball.spot
			me.global_position = spot + Vector2(10, 0)
			foe.global_position = spot + Vector2(-10, 0)
			var left: float = _match._high_ball.time_left
			if mash > 0:
				_seat._pressed[action] = i % mash < mash / 2
			elif reaction > 0.0:
				white += 1.0 / 60.0 if white > 0.0 or me.catch_on else 0.0
				_seat._pressed[action] = white > reaction and not pressed
				pressed = pressed or white > reaction
			elif at > 0.0:
				_seat._pressed[action] = left <= at + 1.0 / 60.0 and (hold or not pressed)
				pressed = pressed or left <= at + 1.0 / 60.0
		elif i > 5:
			break
		await physics_frame
	_seat._pressed[action] = false
	_seat._pressed["tackle"] = false
	var carrier: AIPlayer = _match._ball.carrier
	return "loose" if carrier == null else ("home" if carrier.team == 0 else "away")


## Kicking a high ball gives the person the player it is going to, who runs onto it unless steered.
func _check_handover() -> void:
	var kicker: AIPlayer = _match._team_a[7]
	var mate: AIPlayer = _match._team_a[9]
	await _kick(KICK_FROM, kicker, func() -> void: mate.global_position = Vector2(140.0, 90.0), mate)
	await _frames(2)
	_check("the receiver is handed over", _seat.controlled == mate)
	var before := mate.global_position.distance_to(_match._high_ball.spot)
	await _frames(20)
	var spot: Vector2 = _match._high_ball.spot
	_check("…and runs onto the ball", mate.global_position.distance_to(spot) < before - 20.0
			or mate.global_position.distance_to(spot) < 12.0)
	await _kick(Vector2(360.0, 0.0), _match._team_b[7],
			func() -> void: _match._team_a[4].global_position = Vector2(-60.0, 40.0))
	await _frames(2)
	_check("a defender is handed over too", _seat.controlled == _match._team_a[4])


## Switching goes by where the ball lands, and never off a player who is under it.
func _check_switching() -> void:
	var by_kicker: AIPlayer = _match._team_a[5]
	var under: AIPlayer = _match._team_a[9]
	var near: AIPlayer = _match._team_a[10]
	await _kick(KICK_FROM, _match._team_b[7], func() -> void:
		by_kicker.global_position = KICK_FROM + Vector2(30.0, 40.0)
		near.global_position = SPOT + Vector2(60.0, 60.0)
		under.global_position = SPOT)
	await _frames(3)
	_match._assign(_seat, _match._team_a[1])
	_match._switch_player(_seat)
	_check("switching goes to somebody near where it lands", _seat.controlled == under or _seat.controlled == near)
	_match._assign(_seat, under)
	while not _match._is_contest_open():
		await physics_frame
	under.global_position = _match._high_ball.spot
	_seat._pressed["switch_player"] = true
	await _frames(2)
	_seat._pressed["switch_player"] = false
	_check("…but not off the player under it", _seat.controlled == under)


## An AI goes up for a ball kicked to an opponent nearer to it if there is time, and otherwise holds off.
func _check_contesting() -> void:
	_check("no time to get there, no contest", not HighBall.goes_up(150.0, 180.0, 1.0, false)
			and HighBall.goes_up(150.0, 180.0, 1.4, false))
	_check("a short kickout to a free player is left alone", not HighBall.goes_up(50.0, 180.0, 1.4, true))
	var mate: AIPlayer = _match._team_a[9]
	var foe: AIPlayer = _match._team_b[4]
	for near: bool in [true, false]:
		await _kick(KICK_FROM, _match._team_a[7], func() -> void:
			mate.global_position = SPOT
			foe.global_position = SPOT + Vector2(90.0 if near else 330.0, 0.0), mate)
		while _match._ball.ball_state != Ball.State.FLYING or _match._high_ball == null:
			await physics_frame
		var contest: HighBall = _match._high_ball
		contest._ai_offsets.fill(-0.05 if near else 9.0)
		var gap := INF
		while _match._high_ball == contest:
			gap = foe.global_position.distance_to(contest.spot)
			_seat._pressed["tackle"] = near and contest.time_until(9, mate.global_position) <= 0.0
			await physics_frame
		_seat._pressed["tackle"] = false
		if near:
			_check("a defender close by goes up for it", gap <= HighBall.REACH)
			_check("a clean catch leaves them behind", mate.is_carrying and foe._stun_timer > 0.0)
		else:
			_check("one too far away holds off", gap > HighBall.CONTEST_RANGE)


## Both teams can time a catch under a kickout dropping outside the arc, before it has left the arc.
func _check_own_kickout() -> void:
	await _kick(Vector2(-600.0, 0.0), _match._team_a[7])
	var ball: Ball = _match._ball
	var mate: AIPlayer = _match._team_a[9]
	ball.kickout_team = 0
	mate.high_ball_spot = Vector2(-300.0, 0.0)
	_check("your own kickout can be gone for if it drops outside the arc", mate.can_pick_up())
	mate.high_ball_spot = Vector2(-800.0, 0.0)
	_check("…and not if it drops inside", not mate.can_pick_up())
	mate.high_ball_spot = Vector2.INF
	_check("…nor off the ground", not mate.can_pick_up())
	ball.kickout_team = -1


## Where a kickout to the wing lands is on screen well before the ball gets there.
func _check_view() -> void:
	var from := Vector2(KickoutRules.SPOT_X, 0.0)
	await _kick(from, _match._team_b[7])
	_match._team_b[7].pick_up_ball()   # _kick() sent it along the middle
	_match._team_b[7].is_carrying = false
	_match._camera.global_position = PitchProjection.ground(from) * Vector2(1.0, BroadcastCamera.CAM_VERT_BIAS)
	_match._ball.release_kick_pass(Vector2(-0.35, 1.0).normalized(),
			BallPhysics.kick_pass_power_for_distance(530.0), null)
	var seen_at := -1.0
	while _match._ball.ball_state == Ball.State.FLYING:
		await process_frame
		if _match._high_ball == null:
			continue
		var view: Vector2 = Vector2(1920.0, 1080.0) / _match._camera.zoom   # there is no window here
		var off: Vector2 = PitchProjection.ground(_match._high_ball.spot) - _match._camera.global_position
		if seen_at < 0.0 and absf(off.y) < view.y * 0.5 - 30.0 and absf(off.x) < view.x * 0.5 - 30.0:
			seen_at = _match._high_ball.time_left
	_check("where a kickout lands is in view %.2f s before" % seen_at, seen_at >= 0.6)


## A pass from outside the 45, caught without a bounce on or inside the 20 m line.
func _check_mark_rule() -> void:
	var cases := [["a long pass caught inside the 20", 300.0, 650.0, 0, 0.0, true],
			["not from inside the 45", 330.0, 650.0, 0, 0.0, false],
			["not outside the 20", 300.0, 630.0, 0, 0.0, false],
			["not for the other team", 300.0, 650.0, 1, 0.0, false],
			["not after a bounce", 300.0, 650.0, 0, 0.3, false]]
	for case: Array in cases:
		var mark := AdvancedMark.new()
		mark.kicked(0, Vector2(PITCH_MORE + case[1], 0.0))
		mark.advance(1.0, false)
		mark.advance(case[4], true)
		_check("a mark: " + case[0], mark.gathered(case[3], Vector2(PITCH_MORE + case[2], 0.0)) == case[5])
		_check("…and only once", not mark.gathered(0, Vector2(PITCH_MORE + 650.0, 0.0)))


## The same in a match: play stops for a free to whoever caught it.
func _check_mark() -> void:
	var mate: AIPlayer = _match._team_a[12]
	await _kick(Vector2(PITCH_MORE + 250.0, 0.0), _match._team_a[7])
	_match._team_a[7].pick_up_ball()   # _kick() sent it the other way
	_match._team_a[7].is_carrying = false
	_match._ball.release_kick_pass(Vector2.RIGHT, BallPhysics.kick_pass_power_for_distance(430.0), mate)
	for i in 120:
		mate.global_position = _match._ball.predicted_landing_point()
		await physics_frame
		if _match._sp_is_mark:
			break
	_check("a mark stops play for a free to the catcher", _match._sp_is_mark and _match._sp_taker == mate)
	_match._resume_play()


## Each half starts with one from each team under the ball, and neither side favoured.
func _check_throw_in() -> void:
	var won := [0, 0]
	for i in 40:
		var runner := MatchRunner.new()
		runner.begin(null, null, 100 + i)
		for step in 90:
			runner.step(1)
			if runner._st.ball.carrier != null:
				won[runner._st.ball.carrier.team] += 1
				break
	_check("computers win the throw-in about equally (%d and %d)" % won, absi(won[0] - won[1]) < 16 and won[0] + won[1] > 30)

	_match._reset_to_centre()
	_match._throw_in()
	var places: Array = _match._all_players().map(func(p: AIPlayer) -> Vector2: return p.global_position)
	var near := places.filter(func(at: Vector2) -> bool: return at.length() < 60.0).size()
	var wide := places.filter(func(at: Vector2) -> bool: return absf(at.x) < 20.0 and absf(at.y) > 500.0).size()
	_check("two contest the throw-in and two wait at the sidelines", near == 2 and wide == 2)
	await _frames(3)
	var contest: HighBall = _match._high_ball
	_check("it comes down in the middle", contest != null and contest.spot.length() < 3.0)
	_check("the person is given the player under it", _seat.controlled.global_position.length() < 30.0)
	contest._ai_offsets.fill(-9.0)   # the opponent never presses
	while _match._high_ball != null:
		_seat._pressed["tackle"] = contest.time_left <= HighBall.IDEAL + 1.0 / 60.0
		await physics_frame
	_seat._pressed["tackle"] = false
	_check("a well-timed press wins it", _seat.controlled.is_carrying)
	await _frames(2)
	_check("then everyone is free to go", not _match._team_b[8].ordered_to.is_finite())


## Put everyone out of the way and have `kicker` kick a high pass from `from`. `setup` places
## anybody who matters.
func _kick(from: Vector2, kicker: AIPlayer, setup := Callable(), receiver: AIPlayer = null) -> void:
	_match._cancel_tackles()
	_match._kickout_pending = false
	_match._play_state = 0   # Play.LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(FAR * Vector2(1.0, 1.0 if p.team == 0 else -1.0) + Vector2(p.jersey * 25.0, 0.0))
	kicker.global_position = from
	if setup.is_valid():
		setup.call()
	_match._ball.global_position = from
	kicker.pick_up_ball()
	_match._assign(_seat, kicker if kicker.team == 0 else _match._team_a[1])
	await physics_frame
	kicker.is_carrying = false
	_match._ball.release_kick_pass(Vector2(-signf(from.x), 0.0),
			BallPhysics.kick_pass_power_for_distance(460.0), receiver)


func _start_match() -> void:
	var config := MatchConfig.new()
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = false
	slot.team = 0
	config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_seat = _match._slots[0]
	_match._ball.wind = Vector2.ZERO


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(what: String, result: Dictionary, outcome: HighBall.Outcome, player: int) -> void:
	_check(what, result["outcome"] == outcome and result["player"] == player)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
