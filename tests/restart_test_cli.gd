extends SceneTree
## Checks the runs players make while a kickout or a free is being taken.
## Run: godot --headless --fixed-fps 60 --path . -s tests/restart_test_cli.gd
## Exits with code 1 if any check fails.

const HUMAN_TEAM := 0
const FREE_SPOTS: Array[Vector2] = [
	Vector2(400.0 - PitchGeometry.HALF_LENGTH, 200.0), Vector2(-100.0, -300.0), Vector2(100.0, 0.0),
	Vector2(PitchGeometry.HALF_LENGTH - 450.0, 350.0), Vector2(PitchGeometry.HALF_LENGTH - 420.0, 60.0), Vector2(PitchGeometry.HALF_LENGTH - 250.0, -420.0),
]

var _match: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_saving()
	await _start_match()
	_check_pairs()
	await _check_person_waits("a kickout", func() -> void: _match._award_kickout(HUMAN_TEAM))
	for spot in FREE_SPOTS:
		await _check_person_waits("a free at %s" % spot,
				func() -> void: _match._award_free(HUMAN_TEAM, spot))
	await _check_ai("kickouts", func() -> void: _match._award_kickout(1), 24)
	await _check_ai("frees", func() -> void:
		_match._award_free(1, FREE_SPOTS[randi() % 3] * Vector2(-1.0, 1.0)), 12)
	await _check_one_runner()
	await _check_kick_unsent()
	await _check_crosshair()
	await _check_arc()
	await _check_ground()
	await _check_penalty_places()
	await _check_switching()
	print("Restart checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## A team's own runs must survive a save, and be used instead of the standard ones.
func _check_saving() -> void:
	var career := CareerFactory.create("Kerry", 1)
	var club := career.managed_club
	club.tactics.kickout_runs = [RestartRun.make(9, Vector2(500, 0), Vector2(400, 100), 1.5)]
	var loaded := CareerStore.from_text(CareerStore.to_text(career))
	var runs := loaded.managed_club.tactics.kickout_runs
	_check("a team's own runs are saved", runs.size() == 1 and runs[0].jersey == 9
			and runs[0].run_to == Vector2(400, 100) and runs[0].start == 1.5)
	var spots: Array[Vector2] = []
	spots.resize(15)
	var live := RestartRuns.begin(true, loaded.managed_club.tactics, 0, KickoutRules.spot(0), spots, [1])
	_check("…and used", live.has_run(0, 9) and not live.has_run(0, 2)
			and live.target(9) == Vector2(500.0 - KickoutRules.SPOT_X, 0))


func _check_pairs() -> void:
	var same := true
	for p: AIPlayer in _match._all_players():
		if p.mark_target != null:
			same = same and p.brief.opponent == p.mark_target.jersey \
					and p.mark_target.brief.opponent == p.jersey
	_check("runners are followed by the players who mark them", same)


## Everybody waits for a person to send them, they go together, and somebody gets free.
func _check_person_waits(what: String, award: Callable) -> void:
	award.call()
	var taker: AIPlayer = _match._sp_taker
	var moved := {}
	var before := {}
	var open_ticks := 0
	var most_open := 0
	var crowd := 0
	var early := 0
	var sent := 0
	var widest := 0.0   # the most room anybody who was sent had
	var is_close: bool = what != "a kickout" and RestartRuns.where_is(HUMAN_TEAM, taker.global_position) \
			in [RestartRuns.Where.IN_RANGE, RestartRuns.Where.CORNER]
	const TICKS := 480
	for i in TICKS:
		var called: Array = _match._team_a.filter(func(p: AIPlayer) -> bool: return p.run_is_shown())
		if i <= 180:
			early = maxi(early, called.size())
		sent = maxi(sent, called.size())
		for p: AIPlayer in called:
			widest = maxf(widest, taker._nearest_enemy_to(p.global_position))
		if i in [180, 400]:   # time to get into place, or back to it
			_match._slots[0]._pressed["switch_player"] = true
		elif i in [210, 430]:   # held, for everybody
			_match._slots[0]._pressed["switch_player"] = false
		for p: AIPlayer in _match._all_players():
			before[p] = p.global_position
		await physics_frame
		for p: AIPlayer in _match._all_players():
			moved[p] = moved.get(p, 0.0) + p.global_position.distance_to(before[p])
		var free := 0
		var near_goal := 0
		for mate: AIPlayer in _match._team_a:
			if mate == taker:
				continue
			var spot := taker._pass_spot(mate)
			if AIBrain.pass_target_score(spot, taker.global_position, taker._goal_centre,
					taker._attack_dir, taker._enemy_positions()) > -INF \
					and taker._nearest_enemy_to(spot) >= 80.0:
				free += 1
			if mate.global_position.distance_to(taker._goal_centre) < 230.0:
				near_goal += 1
		if i >= 180:
			open_ticks += int(free > 0)
			most_open = maxi(most_open, free)
			crowd = maxi(crowd, near_goal)
	var busy := [0, 0]
	for p: AIPlayer in moved:
		busy[p.team] += int(moved[p] > 100.0)
	print("      %s: moving %d and %d, free man %d%% of the time, up to %d at once, %d near goal" % [
			what, busy[0], busy[1], 100 * open_ticks / (TICKS - 180), most_open, crowd])
	_check("%s: both teams move" % what, busy[0] >= 5 and busy[1] >= 5)
	_check("%s: a person sees options (%d px of room for a runner)" % [what, widest], widest > 85.0
			and (is_close or open_ticks > (TICKS - 180) / 2 and most_open >= 2))   # near goal it takes a high ball
	_check("%s: nobody goes until they are sent, then several at once (%d)" % [what, sent], early == 0 and sent >= 3)
	_check("%s: forwards don't crowd the goal" % what, crowd <= (4 if is_close else 2))
	_check("%s: nobody is in the small square" % what, _match._team_a.all(func(p: AIPlayer) -> bool:
		return not Referee.in_small_square(p.global_position, 1.0)))
	_check("%s: the ball stays with the taker" % what, taker.is_carrying)


## A press sends only the one they aim at, and then another.
func _check_one_runner() -> void:
	var seat: PlayerInput = _match._slots[0]
	_match._award_free(HUMAN_TEAM, Vector2(100.0, 0.0))
	await _frames(180)
	var runs: RestartRuns = _match._restart_runs
	var taker: AIPlayer = _match._sp_taker
	var waiting: Array = _match._team_a.filter(func(p: AIPlayer) -> bool: return runs.is_waiting(p.jersey))
	_check("several wait to be picked (%d)" % waiting.size(), waiting.size() >= 2)
	for n in 2:
		var mate: AIPlayer = waiting[n]
		taker.crosshair = mate.global_position
		await _frames(2)
		_check("aiming at %d picks them" % mate.jersey, _match._aimed_runner() == mate)
		var spot: Vector2 = _match._run_picked_by(seat)[1]
		_check("…and shows where they will run", mate.global_position.distance_to(spot) > 50.0 and spot != runs.target(mate.jersey))
		await _tap(seat, "switch_player")
		_check("…and a press sends them", mate.run_is_shown() and runs.target(mate.jersey) == spot)
		_check("…and nobody else", _match._team_a.filter(func(p: AIPlayer) -> bool: return p.run_is_shown()).size() == n + 1)
	taker.crosshair = taker.global_position + Vector2(-300.0, 0.0)
	await _frames(2)
	_check("nobody is picked with nobody in line", _match._aimed_runner() == null)
	await _tap(seat, "switch_player")
	await _frames(45)
	_check("…and then a press sends everybody", not runs.can_call())


## Kicked with nobody sent, play goes on and nobody stands waiting.
func _check_kick_unsent() -> void:
	_match._award_free(HUMAN_TEAM, Vector2(100.0, 0.0))
	await _frames(120)
	var runs: RestartRuns = _match._restart_runs
	_check("runs can be sent", runs.can_call())
	_match._sp_taker.aim_dir = Vector2.LEFT
	_match._sp_taker._human_hand_pass()
	await _frames(3)
	var held := range(2, 16).filter(func(n: int) -> bool: return runs.has_run(HUMAN_TEAM, n) and not runs.is_running(n))
	_check("kicked without sending them, nobody is kept waiting", held.is_empty() and not runs.can_call())
	_match._award_free(1, Vector2(100.0, 0.0))
	_check("the computer's runs need no sending", not _match._restart_runs.can_call())


## A kick pass from a restart lands on the crosshair if it is let go as it gets there, short of it before, and past
## it after. A shot takes no notice of it.
func _check_crosshair() -> void:
	var seat: PlayerInput = _match._slots[0]
	var ball: Ball = _match._ball
	seat.is_keyboard = false
	var awards := {
		"a kickout": func() -> void: _match._award_kickout(HUMAN_TEAM),
		"a free": func() -> void: _match._award_free(HUMAN_TEAM, Vector2(-100.0, 80.0)),
		"a 45": func() -> void: _match._award_45(HUMAN_TEAM, 1.0, 100.0),
		"a sideline ball": func() -> void: _match._award_sideline(HUMAN_TEAM, Vector2(0.0, PitchGeometry.HALF_WIDTH)),
	}
	for what: String in awards:
		for when: String in ["early", "on it", "late"]:
			for button: String in ["pass", "shoot"] if when == "on it" and what in ["a kickout", "a free"] else ["pass"]:
				awards[what].call()
				await _frames(3)
				var taker: AIPlayer = _match._sp_taker
				var from := taker.global_position
				_check("%s has a crosshair" % what, taker.is_placing_kick() and taker.input == seat)
				taker.crosshair = from + Vector2(-440.0 if what == "a 45" else 440.0, -150.0)
				await _frames(2)
				var spot := taker.crosshair_shown()
				seat._pressed[button] = true
				var waited := 0
				while waited < 200 and not (taker.is_on_crosshair() if when != "early" else waited >= 14):
					await physics_frame
					waited += 1
				_check("…whose place shows on the power bar", _match._hud._power_target > 0.0) if when == "on it" else null
				if when == "late":
					await _frames(25)
				seat._pressed[button] = false
				await _frames(1)
				while ball.ball_state != Ball.State.FLYING and waited < 300:
					await physics_frame
					waited += 1
				var landing := BallPhysics.landing_point(ball.global_position, ball.velocity, ball.wind, ball.height, ball.vertical_speed)
				var off := (landing - from).length() - (spot - from).length()
				var is_right := off < -60.0 if when == "early" else off > 60.0 if when == "late" else landing.distance_to(spot) < 30.0
				_check("%s let go %s with %s: %d px from the crosshair after %d steps" % [what, when, button, off, waited], is_right)
				_check("…and it is a pass", ball.shooter == null and ball.is_kicked)
	_match._award_free(HUMAN_TEAM, Vector2(-100.0, 80.0))
	await _frames(3)
	var taker: AIPlayer = _match._sp_taker
	taker.crosshair = taker.global_position + Vector2(300.0, 0.0)
	seat._pressed["pass"] = true
	await _frames(40)
	_check("a kick can be held", taker.windup_power() > 0.0)
	await _tap(seat, "sprint")
	_check("…and pulled out of", taker.windup_power() < 0.0 and taker.is_carrying)
	seat._pressed["pass"] = false
	_match._award_free(HUMAN_TEAM, Vector2(PitchGeometry.HALF_LENGTH - 350.0, 60.0))
	await _frames(3)
	taker = _match._sp_taker
	seat._pressed["shoot"] = true
	await _frames(30)
	_check("a shot has no crosshair, and starts at the goal", taker.is_lining_up()
			and taker.next_kick()["kind"] == KickForecast.POINT and absf(taker._aim_y) < 5.0
			and not _match._kick_preview._crosshair.is_finite())
	seat._pressed["shoot"] = false
	await _frames(2)
	for way: Vector2 in [Vector2(1.0, 0.0), Vector2(1.0, 0.5), Vector2(1.0, -0.5)]:
		_match._award_kickout(HUMAN_TEAM)
		await _frames(2)
		taker = _match._sp_taker
		taker.crosshair = taker.global_position + way.normalized() * PlacedKick.longest()
		await _frames(90)
		var seen := root.get_canvas_transform() * PitchProjection.ground(taker.crosshair_shown()) - root.get_visible_rect().get_center()
		_check("the farthest crosshair is on screen (%s from the middle)" % seen.round(), absf(seen.x) < 930.0 and absf(seen.y) < 510.0)
	_match._award_free(1, Vector2(100.0, 0.0))
	await _frames(3)
	_check("the computer has none", not _match._sp_taker.crosshair.is_finite() and not taker.crosshair.is_finite())


## A kickout has to leave the arc before the kicker's team can play it.
func _check_arc() -> void:
	var goal := Vector2(Referee.defend_goal_x(HUMAN_TEAM), 0.0)
	var shortest := INF
	var longest := 0.0
	for degrees in range(-180, 180, 10):
		var dir := KickoutRules.aim(HUMAN_TEAM, Vector2.from_angle(deg_to_rad(degrees)))
		var from := KickoutRules.spot(HUMAN_TEAM)
		var lands := from + dir * BallPhysics.kick_pass_distance(KickoutRules.least_power(HUMAN_TEAM, dir))
		shortest = minf(shortest, lands.distance_to(goal))
		longest = maxf(longest, lands.distance_to(goal))
	_check("the shortest kickout drops just outside the arc, whichever way it goes",
			shortest > Referee.ARC_RADIUS and longest < Referee.ARC_RADIUS + 60.0)
	_match._award_kickout(HUMAN_TEAM)
	var taker: AIPlayer = _match._sp_taker
	var ball: Ball = _match._ball
	_check("a kickout is taken from the 20 m line", taker.is_keeper
			and taker.global_position.is_equal_approx(KickoutRules.spot(HUMAN_TEAM)))
	var kick := taker.next_kick()
	_check("the preview shows a tap as that kick", kick["kind"] == KickForecast.KICK_PASS
			and kick["power"] >= KickoutRules.least_power(HUMAN_TEAM, kick["dir"]))
	taker._human_hand_pass()
	var mate: AIPlayer = _match._team_a[2]
	var foe: AIPlayer = _match._team_b[2]
	_check("a team-mate can't play it inside the arc", not mate.can_pick_up() and foe.can_pick_up())
	var ticks := 0
	while ball.kickout_team != -1 and ticks < 300:
		await physics_frame
		ticks += 1
	_check("…but can once it is out", mate.can_pick_up() and ball.carrier == null
			and KickoutRules.is_out(HUMAN_TEAM, ball.global_position))
	_match._award_kickout(HUMAN_TEAM)
	taker = _match._sp_taker
	taker.aim_dir = Vector2.RIGHT
	taker._shot = &"shoot"
	taker._shoot_held_t = KickPower.FULL_CHARGE_TIME
	var held := taker.next_kick()
	taker._shot = &""
	taker._pass_held = true
	taker._pass_held_t = KickPower.FULL_CHARGE_TIME
	_check("either button kicks it the same way, as far as the 45 at the other end", held == taker.next_kick()
			and held["kind"] == KickForecast.KICK_PASS and BallPhysics.kick_pass_distance(held["power"]) > 950.0)
	taker._pass_held = false
	taker._human_kick_pass(0.0)
	_check("and it is nobody's shot", ball.shooter == null
			and KickoutRules.is_out(HUMAN_TEAM, ball.predicted_landing_point()))
	_check("a mark is caught on or past the 45", KickoutRules.is_mark(HUMAN_TEAM, Vector2(-Referee.FORTY_FIVE_X, 100.0))
			and not KickoutRules.is_mark(HUMAN_TEAM, Vector2(-Referee.FORTY_FIVE_X - 15.0, 100.0))
			and KickoutRules.is_mark(1, Vector2(-50.0, 0.0)) and not KickoutRules.is_mark(1, Vector2(Referee.FORTY_FIVE_X + 15.0, 0.0)))


## Kickouts, 45s and penalties are off the ground, so there is no hand pass from one. A free is as it was.
func _check_ground() -> void:
	var ball: Ball = _match._ball
	var awards := {
		"a kickout": func() -> void: _match._award_kickout(HUMAN_TEAM),
		"a 45": func() -> void: _match._award_45(HUMAN_TEAM, 1.0, 100.0),
		"a penalty": func() -> void: _penalty(HUMAN_TEAM),
	}
	for what: String in awards:
		awards[what].call()
		await _frames(3)
		var taker: AIPlayer = _match._sp_taker
		_check("%s is on the ground" % what, ball.on_ground and taker._render.animator.ball_is_down)
		_check("…with the taker drawn behind it", taker._render._behind.x < -5.0
				and ball.global_position == taker.global_position)
		_check("…and a tap is a kick", taker.next_kick()["kind"] != KickForecast.HAND_PASS)
		taker._human_hand_pass()
		_check("…that leaves the ground", ball.is_kicked and not ball.on_ground
				and ball.ball_state == Ball.State.FLYING)
		await _frames(40)
		_check("…and the taker is back where they are", taker._render._behind == Vector2.ZERO)
	_match._award_free(HUMAN_TEAM, Vector2(100.0, 0.0))
	await _frames(3)
	_check("a free is from the hands", not ball.on_ground and not _match._sp_taker._render.animator.ball_is_down)
	_match._award_45(1, -1.0, 100.0)
	var ai: AIPlayer = _match._sp_taker
	var near: AIPlayer = _match._team_b[9] if ai != _match._team_b[9] else _match._team_b[10]
	near.global_position = ai.global_position + Vector2(60.0, 0.0)
	ai._ai_pass_to(near)
	_check("an AI kicks a short 45 too", ball.is_kicked)


## Only the taker and the goalkeeper are inside the 20 m line and the D at a penalty.
func _check_penalty_places() -> void:
	for team in 2:
		var end_sign := signf(_match._attack_goal_x(team))
		for p: AIPlayer in _match._all_players():
			if not p.is_keeper:
				p.global_position = Vector2(end_sign * (PitchGeometry.HALF_LENGTH - 300.0 + 9.0 * p.jersey), -200.0 + 25.0 * p.jersey)
		_penalty(team)
		var inside := 0
		var keeper: AIPlayer = _match._everyone[1 - team][0]
		await _frames(20)   # they start on top of each other, so there is some shoving
		for i in 50:
			await physics_frame
			for p: AIPlayer in _match._all_players():
				var gap := p.global_position.distance_to(Referee.clear_of_penalty(p.global_position, end_sign))
				if p != _match._sp_taker and not (p.is_keeper and p.team != team) and gap > 15.0:   # markers lean on each other
					inside += 1
			if _match._play_state != _match.Play.SET_PIECE:
				break
		_check("everybody is outside the D at a penalty (team %d)" % team, inside == 0)
		_check("…with the goalkeeper on the line, between the posts", absf(keeper.global_position.x) > PitchGeometry.HALF_LENGTH - 30.0
				and absf(keeper.global_position.y) <= PitchGeometry.GOAL_HW + 1.0)


func _penalty(team: int) -> void:
	var spot: Vector2 = _match._penalty_spot(team)
	_match._award_set_piece("Penalty!", spot, _match._everyone[team][13])


## A person can change player while the other side take a kickout or a free, and go on through the team.
func _check_switching() -> void:
	var seat: PlayerInput = _match._slots[0]
	var awards := {
		"a kickout": func() -> void: _match._award_kickout(1),
		"a free": func() -> void: _match._award_free(1, Vector2(200.0, 100.0)),
	}
	for what: String in awards:
		awards[what].call()
		_match._sp_countdown = 60.0   # hold it, to have the time
		await _frames(2)
		var seen := {}
		for i in 14:
			await _tap(seat, "switch_player")
			await _frames(25)   # slower than SWITCH_CYCLE_TIME
			seen[seat.controlled] = true
		_check("%s: every outfielder can be reached (%d)" % [what, seen.size()], seen.size() == 14)
		var from: AIPlayer = seat.controlled
		var at := from.global_position
		_match._switch_in_direction(seat, Vector2.LEFT)
		_check("…and the stick picks one too", seat.controlled != from or at.x < -300.0)
		_check("…with nothing else changed", _match._play_state == _match.Play.SET_PIECE
				and _match._sp_taker.is_carrying and not _match._sp_taker.is_human_controlled)
		_check("…and the line of controls says so",
				_match._moment_of(seat.controlled) == ControlGuide.Moment.RESTART_AGAINST)
	_match._award_free(HUMAN_TEAM, Vector2(200.0, 100.0))
	var taker: AIPlayer = _match._sp_taker
	await _tap(seat, "switch_player")
	_check("but not off our own taker", seat.controlled == taker)


func _tap(seat: PlayerInput, action: String) -> void:
	seat._pressed[action] = true
	await _frames(2)
	seat._pressed[action] = false
	await _frames(1)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


## AI takers find a runner, and usually keep the ball.
func _check_ai(what: String, award: Callable, count: int) -> void:
	var kept := 0
	var to_runner := 0
	var slowest := 0.0
	var who := {}   # jerseys kicked to, 0 for a long one to nobody
	seed(7)
	for i in count:
		award.call()
		var ticks := 0
		while _match._play_state == 1 and ticks < 600:   # Play.SET_PIECE
			await physics_frame
			ticks += 1
		slowest = maxf(slowest, ticks / 60.0)
		var receiver: AIPlayer = _match._ball.intended_receiver
		if receiver != null and _match._restart_runs != null \
				and _match._restart_runs.has_run(receiver.team, receiver.jersey):
			to_runner += 1
		ticks = 0
		while _match._ball.carrier == null and _match._play_state == 0 and ticks < 300:
			await physics_frame
			ticks += 1
		var got: AIPlayer = _match._ball.carrier
		kept += int(got != null and got.team == 1)
		who[receiver.jersey if receiver != null else 0] = true
	print("      AI %s: %d of %d to a runner, %d kept, longest wait %.1f s, to %s" % [
			what, to_runner, count, kept, slowest, who.keys()])
	_check("AI %s vary" % what, who.size() >= 3)
	_check("AI %s often go to runners" % what, to_runner >= count / 3)
	_check("AI %s are often kept" % what, kept >= count / 3)
	_check("AI %s don't take for ever" % what, slowest < 4.5)


func _start_match() -> void:
	var config := MatchConfig.new()
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = false
	slot.team = HUMAN_TEAM
	config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	for i in 3:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
