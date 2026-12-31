extends SceneTree
## Checks fouls, advantage, frees and the referee in the played match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/foul_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(0.0, 40.0)
const LIVE := 0
const SET_PIECE := 1
const WHISTLE := 4

var _match: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("GameManager").match_config = MatchConfig.single_player()
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	var victim: AIPlayer = _match._team_b[7]
	var fouler: AIPlayer = _match._team_a[7]
	var mate: AIPlayer = _match._team_b[8]
	var official: MatchOfficial = _match._official

	# Knocked over, nobody gathers: a free.
	await _stage(victim, fouler, SPOT)
	fouler.knock_down(victim, 0.0)
	_match._foul.open(1, SPOT, Referee.Card.YELLOW)
	await _frames(20)
	_check("the fouled player is on the ground", victim.is_down() and not victim.is_carrying)
	_check("no whistle while the referee watches", _match._play_state == LIVE)
	await _clear_frames(30, [victim, fouler])
	_check("nobody gathers: whistle", _match._play_state == WHISTLE)
	_check("the ball is dead", _match._ball.dead and not fouler.can_pick_up())
	_check("someone else walks up to take it", _match._sp_taker != victim and _match._sp_taker.team == 1)
	_check("the referee signals the free", official.recorded()[1] == &"ref_free")
	await _frames(80)
	_check("then shows the card", official.recorded()[1] == &"ref_card")
	await _until(SET_PIECE, 120)
	_check("the free is set up", _match._play_state == SET_PIECE and _match._sp_taker.is_carrying)
	_check("at the foul", _match._sp_taker.global_position.distance_to(SPOT) < 1.0)
	await _until(LIVE, 200)
	_check("and play goes on", _match._play_state == LIVE and not _match._ball.dead)
	_check("the fouled player is back up", not victim.is_down() and victim.collision_layer == AIPlayer.BODY_LAYER)

	# A team-mate gathers: advantage, then lost to the other side.
	await _stage(victim, fouler, SPOT)
	fouler.knock_down(victim, 0.0)
	_match._foul.open(1, SPOT, Referee.Card.NONE)
	mate.pick_up_ball()
	await _frames(3)
	_check("a team-mate gathers: advantage", _match._play_state == LIVE and official.recorded()[1] == &"ref_advantage")
	mate._drop_carry()
	fouler.pick_up_ball()
	await _frames(3)
	_check("losing the ball calls play back", _match._play_state == WHISTLE and not fouler.is_carrying)
	_check("for the fouled team, at the foul", _match._sp_taker.team == 1 and _match._whistle_spot == SPOT)

	# The carrier keeps the ball: the advantage runs out and nothing is called.
	await _stage(victim, fouler, SPOT)
	fouler.foul_ridden_by(victim)
	_match._foul.open(1, SPOT, Referee.Card.NONE)
	for i in 200:
		victim.steps_taken = 0.0
		victim._carry_timer = 0.0
		await _clear_frames(1, [victim])
	_check("advantage used: play on", _match._play_state == LIVE and not _match._foul.is_open())
	fouler.pick_up_ball()
	victim._drop_carry()
	await _frames(3)
	_check("losing the ball later is not called back", _match._play_state == LIVE)

	# Putting the ball out during the advantage brings it back too.
	await _stage(victim, fouler, SPOT)
	_match._foul.open(1, SPOT, Referee.Card.NONE)
	await _frames(3)
	victim.global_position.y = PitchGeometry.HALF_WIDTH + 5.0
	await _frames(3)
	_check("carrying it out of play calls it back", _match._play_state == WHISTLE)

	# In the large square it is a penalty.
	var in_square := Vector2(Referee.attack_goal_x(1) * 0.88, 0.0)
	await _stage(victim, fouler, in_square)
	_match._on_tackle_foul(fouler, victim)
	_check("a foul in the square is a penalty", _match._whistle_label == "Penalty!" and victim.is_down())
	await _until(SET_PIECE, 200)
	_check("taken from the penalty spot",
			_match._sp_taker.global_position.distance_to(_match._penalty_spot(1)) < 1.0)

	await _check_solo_and_go()
	await _check_halves()

	# Too many steps by the person playing at home.
	await _stage(fouler, victim, SPOT)
	_match._on_foul(SPOT, 0)
	fouler._force_drop()
	_check("steps give the other side a free", _match._play_state == WHISTLE and _match._sp_taker.team == 1)

	print("Foul checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## With all of a team behind the middle, three of them go up to make the number.
func _check_halves() -> void:
	await _stage(_match._team_b[7], _match._team_a[7], Vector2(-400.0, 0.0))
	for p: AIPlayer in _match._team_a:
		p.global_position.x = minf(p.global_position.x, -60.0)
	await _frames(100)
	var up := 0
	for p: AIPlayer in _match._team_a:
		up += int(p.global_position.x > 0.0)
	_check("a team keeps three in the other half (%d)" % up, _match._play_state != LIVE or up >= 3)


## A free can be played to yourself, except close to goal.
func _check_solo_and_go() -> void:
	_match._resume_play()
	_match._award_free(0, SPOT)
	var taker: AIPlayer = _match._sp_taker
	_check("a person is given a free to take", taker.is_human_controlled and _match._sp_is_free)
	taker.wants_to_go = true
	await _frames(1)
	_check("solo and go: they are off with the ball", _match._play_state == LIVE and taker.is_carrying
			and not taker.frozen and taker._tackle_immunity > 0.0)
	var nearest := INF
	for p: AIPlayer in _match._team_b:
		nearest = minf(nearest, p.global_position.distance_to(taker.global_position))
	_check("with the other side standing back", nearest > Referee.SET_PIECE_RETREAT - 10.0)

	for award: Callable in [func() -> void: _match._award_free(0, Vector2(PitchGeometry.HALF_LENGTH - 200.0, 100.0)),
			func() -> void: _match._award_45(0, 1.0, 50.0), func() -> void: _match._award_kickout(0)]:
		award.call()
		_match._sp_taker.wants_to_go = true
		await _frames(2)
		_check("not from %s" % _match._sp_label, _match._play_state == SET_PIECE)

	var gone := 0
	for i in 12:
		_match._award_free(1, SPOT)
		var other: AIPlayer = _match._sp_taker
		for p: AIPlayer in _match._team_a:
			p.global_position = Vector2(300.0, -350.0 + p.jersey * 45.0)
		if SoloAndGo.is_on(1, SPOT, other._enemy_positions()):
			await _until(LIVE, 40)
			gone += int(_match._play_state == LIVE and other.is_carrying)
	print("      the computer went %d times of 12" % gone)
	_check("the computer sometimes goes too", gone >= 3 and gone <= 11)
	_match._resume_play()


## Fresh live play with `carrier` on the ball at `at`, `other` beside them and nobody near.
func _stage(carrier: AIPlayer, other: AIPlayer, at: Vector2) -> void:
	_match._resume_play()
	_match._foul.close()
	_match._official.end_signal()
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	carrier.global_position = at
	other.global_position = at + Vector2(-35.0, 0.0)
	carrier.pick_up_ball()
	await _clear_frames(1, [carrier, other])


## Run on with everyone but `kept` held far away.
func _clear_frames(count: int, kept: Array) -> void:
	for i in count:
		for p: AIPlayer in _match._all_players():
			if p not in kept and _match._play_state == LIVE:
				p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
		await physics_frame


func _until(play_state: int, most_frames: int) -> void:
	for i in most_frames:
		if _match._play_state == play_state:
			return
		await physics_frame


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
