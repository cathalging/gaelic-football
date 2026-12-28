extends SceneTree
## Checks one-twos and called runs, by people and by the AI, in the played match and MatchRunner.
## Run: godot --headless --fixed-fps 60 --path . -s tests/link_play_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(-200.0, 40.0)
const PARTS := 6

var _match: Node = null
var _seat: PlayerInput = null
var _ball: Ball = null
var _failures := 0
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	await _start_match()
	await _check_one_two()
	await _check_one_two_lost()
	await _check_called_run()
	await _check_ai()
	_check_simulated()
	_check("every part ran to the end", _finished == PARTS)
	print("Link play checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var goal := Vector2(PitchGeometry.HALF_LENGTH, 0.0)
	var mirrored := true
	var inside := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 200:
		var at := Vector2(rng.randf_range(-800.0, 880.0), rng.randf_range(-500.0, 500.0))
		var foes := [Vector2(rng.randf_range(-800.0, 800.0), rng.randf_range(-500.0, 500.0))]
		var run := LinkPlay.run_into_space(at, goal, Vector2.RIGHT, foes)
		var other := LinkPlay.run_into_space(-at, -goal, Vector2.LEFT, [-foes[0]])
		mirrored = mirrored and (run.is_equal_approx(-other) if run.is_finite() else not other.is_finite())
		inside = inside and (not run.is_finite() or (absf(run.x) < PitchGeometry.HALF_LENGTH
				and absf(run.y) < PitchGeometry.HALF_WIDTH and run.x > at.x))
	_check("both teams run the same way at their own goals", mirrored)
	_check("a run goes forward and stays on the pitch", inside)
	var from := Vector2(0.0, 0.0)
	_check("a return has to be to somebody ahead", LinkPlay.is_return_on(from, Vector2(90.0, 0.0), goal, [], false)
			and not LinkPlay.is_return_on(from, Vector2(10.0, 60.0), goal, [], false))
	_check("...and past whoever is in the way", not LinkPlay.is_return_on(from, Vector2(120.0, 0.0), goal,
			[Vector2(60.0, 5.0)], true))
	_check("only a person gets it back with a kick", LinkPlay.is_return_on(from, Vector2(250.0, 0.0), goal, [], true)
			and not LinkPlay.is_return_on(from, Vector2(250.0, 0.0), goal, [], false))
	var link := LinkPlay.new()
	link.start_one_two(9, true)
	link.tick(LinkPlay.ASKED_TIME + 0.1)
	_check("a run ends by itself", not link.is_on() and not link.is_asked)
	_finished += 1


## Hand pass, dash and run on: they keep their player, and it comes back.
func _check_one_two() -> void:
	var me: AIPlayer = _match._team_a[7]
	var mate: AIPlayer = _match._team_a[8]
	await _hand_pass(me, mate)
	_seat._pressed["sprint"] = true
	await _frames(2)
	_seat._pressed["sprint"] = false
	_check("a dash after a hand pass asks for it back", me.link.is_asked and me.link.is_one_two_with(mate.jersey))
	var mate_had_it := false
	var kept := true
	for i in 200:
		me.velocity = Vector2.RIGHT * AIPlayer.WALK_SPEED   # nobody holds a stick here
		await physics_frame
		mate_had_it = mate_had_it or mate.is_carrying
		kept = kept and _seat.controlled == me
		if me.is_carrying:
			break
	_check("the team-mate gives it back", mate_had_it and me.is_carrying)
	_check("they keep their player all the while", kept)
	_check("and the one-two is over", not me.link.is_on())
	_finished += 1


## Without the dash, or when it takes too long, they get the receiver.
func _check_one_two_lost() -> void:
	var me: AIPlayer = _match._team_a[7]
	var mate: AIPlayer = _match._team_a[8]
	await _hand_pass(me, mate, _match._team_b[7])
	for i in 60:
		await physics_frame
		if mate.is_carrying:
			break
	await _frames(2)
	_check("without a dash they get the receiver", _seat.controlled == mate and mate.is_carrying)
	_check("...and the passer runs on by themselves", me.link.is_one_two_with(mate.jersey) and not me.link.is_asked)
	_check("...with arrows over them", me.run_is_shown() and me.marks() & MatchSnapshot.Mark.RUNNING != 0)
	await _hand_pass(me, mate)
	_seat._pressed["sprint"] = true
	await _frames(2)
	_seat._pressed["sprint"] = false
	for i in 60:
		await physics_frame
	_check("standing still, they don't get it back", _seat.controlled == me and mate.is_carrying)
	for i in 120:
		await physics_frame
	_check("...and are given the receiver in the end", _seat.controlled == mate)
	await _hand_pass(me, mate)
	_seat._pressed["sprint"] = true
	await _frames(2)
	_seat._pressed["sprint"] = false
	for i in 45:
		await physics_frame
	_seat._pressed["switch_player"] = true
	await _frames(2)
	_seat._pressed["switch_player"] = false
	_check("switching takes the receiver at once", _seat.controlled == mate)
	_finished += 1


## With the ball, the switch button sends whoever they aim at.
func _check_called_run() -> void:
	var me: AIPlayer = _match._team_a[7]
	var runner: AIPlayer = _match._team_a[13]
	await _give_ball(me)
	runner.global_position = SPOT + Vector2(200.0, 60.0)
	me.facing = SPOT.direction_to(runner.global_position)
	await _frames(1)
	var from := runner.global_position
	_seat._pressed["switch_player"] = true
	await _frames(2)
	_seat._pressed["switch_player"] = false
	_check("the one they aim at is sent", runner.link.kind == LinkPlay.Kind.CALLED and runner.run_is_shown())
	_check("they keep the ball", _seat.controlled == me and me.is_carrying)
	for i in 70:
		me.steps_taken = 0.0
		await physics_frame
	_check("and the runner makes ground", runner.global_position.x > from.x + 120.0)
	await _give_ball(me)
	for t: AIPlayer in _match._team_a:
		t.global_position.x = minf(t.global_position.x, SPOT.x - 100.0) if t != me else SPOT.x
	me.facing = Vector2.RIGHT
	await _frames(1)
	_check("nobody is sent if nobody is there", me.send_runner(Vector2.RIGHT) == null)
	_finished += 1


## Out of the way, so that only the opponent a check places can cut the ball out.
func _send_back(foes: Array) -> void:
	for f: AIPlayer in foes:
		f.global_position = Vector2(-f._attack_dir.x * 700.0, f.global_position.y)


## The AI does both too, for either team, and not at all when told not to.
func _check_ai() -> void:
	for team in 2:
		var roster: Array = _match._team_a if team == 0 else _match._team_b
		var foes: Array = _match._team_b if team == 0 else _match._team_a
		var me: AIPlayer = roster[7]
		var mate: AIPlayer = roster[8]
		var forward := me._attack_dir
		_match._release(_seat)
		_match._slots.clear()
		await _give_ball(me)
		mate.global_position = me.global_position + forward * 60.0 + Vector2(0.0, 80.0)
		_send_back(foes)
		(foes[7] as AIPlayer).global_position = me.global_position + Vector2(0.0, -45.0)   # not in the way
		me._begin_ai_pass(mate)
		_check("team %d: an AI runs on after a hand pass" % team, me.link.is_one_two_with(mate.jersey))
		var came_back := false
		for i in 150:
			await physics_frame
			came_back = came_back or me.is_carrying
			if came_back:
				break   # before they score, which would stop play for the next check
		_check("team %d: ...and gets it back" % team, came_back)
		await _give_ball(me)
		me.global_position = forward * 150.0
		var runner: AIPlayer = roster[13]
		runner.global_position = forward * 380.0 + Vector2(0.0, 90.0)
		(foes[7] as AIPlayer).global_position = forward * 420.0   # comes out to the carrier
		var sent := false
		var kicked := false
		for i in 200:
			await physics_frame
			sent = sent or runner.link.is_called_by(me.jersey)
			kicked = kicked or (_ball.intended_receiver == runner)
		_check("team %d: an AI sends a runner and finds them" % team, sent and kicked)
		me.tactics = me.tactics.duplicate()
		me.tactics.link_play = 0.0
		await _give_ball(me)
		me._begin_ai_pass(mate)
		_check("team %d: a team told not to doesn't" % team, not me.link.is_on())
	_finished += 1


func _check_simulated() -> void:
	var counts := [0, 0]
	for amount in [1.0, 0.0]:
		var teams: Array[ClubData] = []
		for id in 2:
			var club := ClubData.new()
			club.id = id + 1
			club.tactics = TacticsData.new()
			club.tactics.link_play = amount
			teams.append(club)
		var runner := MatchRunner.new()
		runner.begin(teams[0], teams[1], 77)
		var runs := 0
		for i in 6000:
			runner.step(1)
			for p in runner.state().players:
				runs += int(p.link.is_on())
		counts[int(amount)] = runs
	_check("simulated teams do both, unless told not to (%s)" % [counts], counts[1] > 0 and counts[0] == 0)
	_finished += 1


## `from` hand passes to `to`, who is ahead and to the side, with everyone else far away.
func _hand_pass(from: AIPlayer, to: AIPlayer, marker: AIPlayer = null) -> void:
	await _give_ball(from)
	to.global_position = SPOT + Vector2(60.0, 90.0)
	if marker != null:
		marker.global_position = SPOT + Vector2(60.0, -20.0)
	from.facing = SPOT.direction_to(to.global_position)
	from.aim_dir = from.facing
	await _frames(1)
	from._human_hand_pass()
	await _frames(2)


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


## Everybody but `player`, who has the ball, is out of the way at the sidelines.
func _give_ball(player: AIPlayer) -> void:
	_match._cancel_tackles()
	_match._play_state = 0   # LIVE
	_match._last_pass_passer = null
	_match._last_pass_team = -1
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
		p.global_position = Vector2(-500.0 + p.jersey * 30.0, 520.0 * (1 if p.team == 0 else -1))
	player.global_position = SPOT
	player.pick_up_ball()
	if player.team == 0 and not _match._slots.is_empty():
		_match._assign(_seat, player)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
