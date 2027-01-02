extends SceneTree
## Checks shielding the ball: what it keeps off, what it costs, what ends it, and what a guest sees of it.
## Run: godot --headless --fixed-fps 60 --path . -s tests/shield_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(100.0, 40.0)
const PARTS := 8

var _match: Node = null
var _seat: PlayerInput = null
var _me: AIPlayer = null
var _foe: AIPlayer = null
var _second: AIPlayer = null
var _failures := 0
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	var config := MatchConfig.new()
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = true
	config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_match._end_high_ball()
	_match._end_throw_in()
	_seat = _match._slots[0]
	_me = _match._team_a[9]
	_foe = _match._team_b[5]
	_second = _match._team_b[6]
	await _check_holding_off()
	await _check_coming_late()
	await _check_second_man()
	await _check_helper()
	await _check_what_ends_it()
	await _check_starting()
	await _check_on_show()
	_check("every part ran to the end", _finished == PARTS)
	print("Shield checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	_check("it covers the back and not the front", ShieldRules.covers(180.0) and not ShieldRules.covers(60.0))
	_check("it uses no steps", ShieldRules.SPEED * (1.0 + AIPlayer.PACE_SPREAD) < AIPlayer.STEP_MIN_SPEED)
	_check("the strong hold out longer", ShieldRules.drain(80.0) < ShieldRules.drain(50.0)
			and ShieldRules.drain(50.0) < ShieldRules.drain(20.0))
	var spots := [Vector2(-22.0, 0.0), Vector2(20.0, 0.0)]
	_check("they keep their back to the one they have", ShieldRules.shields_from(Vector2.ZERO, Vector2.RIGHT, spots) == 0
			and ShieldRules.shields_from(Vector2.ZERO, Vector2.LEFT, spots) == 1)
	_check("nobody near is nobody to shield from", ShieldRules.shields_from(Vector2.ZERO, Vector2.RIGHT, [Vector2(400.0, 0.0)]) == -1)
	_finished += 1


## One defender never gets the ball while it lasts, wherever they come from. Without it they do.
func _check_holding_off() -> void:
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
		await _set_up(way * 50.0)
		_hold(true)
		var steps := 0
		while _me.is_carrying and _me.stamina > 0.0 and steps < 300:
			_me.velocity = Vector2.ZERO
			steps += 1
			await physics_frame
		_check("one from the %s is kept off until the bar is empty (%.1f s)" % [way, steps / 60.0],
				_me.is_carrying and steps > 120)
	await _set_up(Vector2.LEFT * 50.0)
	_hold(false)
	await _frames(240)
	_check("standing still without it loses the ball", not _me.is_carrying)
	_finished += 1


## A tackle already coming is met if they turn in time.
func _check_coming_late() -> void:
	for left: float in [0.4, 0.05]:
		await _set_up(Vector2.RIGHT * 24.0)
		_hold(false)
		_me.facing = Vector2.RIGHT
		_foe._tackle_ring = 1.0
		_match._windup_defender = _foe
		_match._windup_victim = _me
		_foe.tackle_windup = left
		_me._tackle_immunity = 0.0
		_hold(true)
		await _frames(int(left * 60.0) + 4)
		_check("with %.2f s to go the tackle %s" % [left, "is held off" if left > 0.2 else "lands"],
				_me.is_carrying == (left > 0.2) and (not _me.is_carrying or _foe._tackle_cd > 0.0))
	_finished += 1


## The second defender waits a moment and then takes the ball from the front.
func _check_second_man() -> void:
	await _set_up(Vector2.LEFT * 40.0, Vector2(150.0, 60.0))
	_hold(true)
	var steps := 0
	while _me.is_carrying and steps < 400:
		_me.stamina = 1.0   # so that only they can end it
		steps += 1
		await physics_frame
	_check("a second defender gets it from the front (%.1f s)" % (steps / 60.0), steps > 75 and steps < 360)
	_finished += 1


## The nearest team-mate comes near enough for a hand pass, and goes back to what they were at afterwards.
func _check_helper() -> void:
	await _set_up(Vector2.LEFT * 50.0)
	var mate: AIPlayer = _match._team_a[7]
	mate.process_mode = Node.PROCESS_MODE_INHERIT
	mate.global_position = SPOT + Vector2(-60.0, 260.0)
	_hold(true)
	await _frames(100)
	_check("a team-mate comes for it (%d px)" % mate.global_position.distance_to(_me.global_position),
			mate.is_helping and mate.run_is_shown() and mate.global_position.distance_to(_me.global_position) < AIPlayer.HAND_PASS_RANGE)
	_check("only one", _match._team_a.filter(func(p: AIPlayer) -> bool: return p.is_helping).size() == 1)
	_hold(false)
	await _frames(2)
	_check("and it ends with the shield", not mate.is_helping)
	_finished += 1


func _check_what_ends_it() -> void:
	await _set_up(Vector2.LEFT * 50.0)
	_hold(true)
	await _frames(20)
	_check("it is on while held", _me.is_shielding() and _me.facing.dot(Vector2.RIGHT) > 0.9)
	var at := _me.stamina
	_hold(false)
	await _frames(2)
	_hold(true)
	await _frames(2)
	_check("letting go and pressing again gains nothing", _me.is_shielding() and _me.stamina < at)
	_seat._pressed["pass"] = true
	await _frames(16)
	_check("charging a kick ends it", not _me.is_shielding() and _me.is_carrying)
	_seat._pressed["sprint"] = true   # pulls out of the kick
	await _frames(1)
	_seat._pressed["pass"] = false
	_seat._pressed["sprint"] = false
	_hold(false)
	await _set_up(Vector2.LEFT * 50.0)
	_hold(true)
	await _frames(5)
	_seat._pressed["sprint"] = true
	await _frames(2)
	_check("so does a dash", not _me.is_shielding() and _me._dash_time > 0.0)
	_seat._pressed["sprint"] = false
	await _set_up(Vector2.LEFT * 400.0)
	_me.stamina = 0.3
	_hold(true)
	var steps := 0
	while _me.is_shielding() or steps < 3:
		steps += 1
		await physics_frame
	_check("and an empty bar", _me.stamina <= 0.0)
	await _frames(70)
	_check("holding on doesn't bring it back", not _me.is_shielding())
	_finished += 1


## It can be held for a pass to arrive, but not from a tackle.
func _check_starting() -> void:
	await _set_up(Vector2.LEFT * 60.0)
	_hold(true)
	_me._drop_carry()
	await _frames(2)
	_me.pick_up_ball()
	await _frames(2)
	_check("held as the ball comes, it starts at once", _me.is_shielding())
	_me._drop_carry()
	await _frames(2)
	_foe.pick_up_ball()
	_me.steal_from(_foe)
	await _frames(3)
	_check("held while jockeying, it doesn't", not _me.is_shielding() and _me.is_carrying)
	_me.stamina = ShieldRules.LEAST * 0.5
	_hold(false)
	await _frames(1)
	_hold(true)
	await _frames(2)
	_check("nor with nothing left in the bar", not _me.is_shielding())
	_finished += 1


func _check_on_show() -> void:
	await _set_up(Vector2.LEFT * 50.0)
	_hold(true)
	await _frames(5)
	var puppet: AIPlayer = _match._team_b[12]
	var bits := _me.marks()
	puppet.is_carrying = true
	puppet.show_marks(bits)
	_check("a guest sees it on whoever has the ball", puppet.is_shielding() and not puppet._jockeying)
	puppet.is_carrying = false
	puppet.show_marks(bits)
	_check("and as jockeying on anybody else", puppet._jockeying and not puppet.is_shielding())
	puppet.show_marks(0)
	_check("a guest's own player can go on with it", await _foretells())
	_hold(false)
	_finished += 1


## Moved by foretell() alone, a player shields as the match has them do.
func _foretells() -> bool:
	_me.velocity = Vector2.ZERO
	var from := [_me.global_position, _me.facing, _me.stamina, _me._dash_cd]
	await physics_frame
	var there := [_me.facing, _me.stamina]
	_me.global_position = from[0]
	_me.facing = from[1]
	_me.stamina = from[2]
	_me._dash_cd = from[3]
	_me.foretell(1.0 / 60.0)
	return _me.is_shielding() and (there[0] as Vector2).distance_to(_me.facing) < 0.02 and absf(there[1] - _me.stamina) < 0.001


## The person has the ball at SPOT, with a defender `gap` from them, and perhaps another.
func _set_up(gap: Vector2, second := Vector2.INF) -> void:
	_hold(false)
	_match._resume_play()
	_match._cancel_tackles()
	_match._rng.seed = 1   # one in so many tackles is a foul, whatever anybody does
	for p: AIPlayer in _match._team_a + _match._team_b:
		p.reset_for_restart(Vector2(-700.0 + p.jersey * 20.0, -400.0 if p.team == 0 else 400.0))
		p.process_mode = Node.PROCESS_MODE_INHERIT if p in [_me, _foe] or (p == _second and second.is_finite()) \
				else Node.PROCESS_MODE_DISABLED
	_me.global_position = SPOT
	_foe.global_position = SPOT + gap
	if second.is_finite():
		_second.global_position = SPOT + second
	_match._assign(_seat, _me)
	_me.pick_up_ball()
	_match._ball.carried_for = 5.0
	_me._tackle_immunity = 0.0
	await _frames(2)


func _hold(on: bool) -> void:
	_seat._pressed["jockey"] = on


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1
