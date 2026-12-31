extends SceneTree
## Checks sending a team-mate to press: who goes, how fast, what it costs, and what a guest sees of it.
## Run: godot --headless --fixed-fps 60 --path . -s tests/team_press_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(100.0, 40.0)   # far from the defenders' goal, where they stand off
const PARTS := 5

var _match: Node = null
var _seat: PlayerInput = null
var _ball: Ball = null
var _failures := 0
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rules()
	_check_buttons()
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
	_ball = _match._ball
	await _check_sending()
	await _check_tiring()
	await _check_moving_on()
	_check("every part ran to the end", _finished == PARTS)
	print("Team press checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_rules() -> void:
	var goal := Vector2(-900.0, 0.0)
	_check("the nearest goes", TeamPress.pick(Vector2.ZERO, goal, [Vector2(-200.0, 0.0), Vector2(-90.0, 0.0)]) == 1)
	_check("...but rather one who is goalside", TeamPress.pick(Vector2.ZERO, goal, [Vector2(80.0, 0.0), Vector2(-100.0, 0.0)]) == 1)
	_check("nobody is no answer", TeamPress.pick(Vector2.ZERO, goal, []) == -1)
	_check("they catch somebody with the ball, until they tire", TeamPress.speed(1.0) > AIPlayer.WALK_SPEED
			and TeamPress.speed(0.0) < AIPlayer.WALK_SPEED)
	_finished += 1


func _check_buttons() -> void:
	_check("it has a name on both devices", ControlNames.of("team_press", true) == "Space"
			and ControlNames.of("team_press", false) == "Y")
	var frame := InputFrame.new()
	frame.buttons = 1 << InputFrame.ACTIONS.find("team_press")
	frame.is_mouse = true
	var there: InputFrame = InputFrame.read_all(InputFrame.write_all([frame]))[0]
	_check("a guest's press arrives, alone", there.is_pressed("team_press") and not there.is_pressed("goal") and there.is_mouse)
	_finished += 1


## Held, the nearest free team-mate goes straight in. Not held, they stand off.
func _check_sending() -> void:
	var foe: AIPlayer = _match._team_b[10]
	var gaps: Array[float] = []
	for held: bool in [false, true]:
		await _set_up(foe)
		_seat._pressed["team_press"] = held
		await _frames(1)
		var sent: Array = _match._team_a.filter(func(p: AIPlayer) -> bool: return p.is_sent_to_press)
		_check("one goes" if held else "nobody goes unasked", sent.size() == int(held))
		if held:
			_check("not the person's own player", sent == [_match._team_a[5]] and _seat.controlled == _match._team_a[6])
			_check("they have arrows over them, for guests too", sent[0].run_is_shown()
					and sent[0].marks() & MatchSnapshot.Mark.RUNNING != 0)
			_check("somebody else still covers", _match._team_a.filter(
					func(p: AIPlayer) -> bool: return p.is_press_support and not p.is_sent_to_press).size() == 1)
		await _hold_carrier(foe, 40)
		gaps.append(_match._team_a[5].global_position.distance_to(foe.global_position))
	_check("they close right in (%d px, against %d)" % [gaps[1], gaps[0]], gaps[1] < 40.0 and gaps[0] > 60.0)
	_seat._pressed["team_press"] = false
	await _frames(1)
	_check("letting go calls them off", not _match._team_a.any(func(p: AIPlayer) -> bool: return p.is_sent_to_press))
	_finished += 1


## It uses their stamina, which comes back once they are let go.
func _check_tiring() -> void:
	var foe: AIPlayer = _match._team_b[10]
	await _set_up(foe)
	var mate: AIPlayer = _match._team_a[5]
	_seat._pressed["team_press"] = true
	for i in 260:
		foe._tackle_immunity = 1.0
		foe.steps_taken = 0.0
		foe._pass_cd = 1.0
		foe.global_position = SPOT
		mate.global_position = SPOT + Vector2(-200.0, 0.0)   # never there, so never dashing
		await physics_frame
	_check("holding it tires them", mate.is_sent_to_press and mate.stamina == 0.0
			and is_equal_approx(mate._chase_speed(), TeamPress.TIRED_SPEED * mate._pace_mult()))
	_seat._pressed["team_press"] = false
	for i in 60:
		foe.global_position = SPOT
		foe._tackle_immunity = 1.0
		await physics_frame
	_check("and a rest brings it back", mate.stamina > 0.2)
	_finished += 1


## Whoever is nearest the new carrier goes after a pass. Nobody does once our side has the ball.
func _check_moving_on() -> void:
	var foe: AIPlayer = _match._team_b[10]
	await _set_up(foe)
	_seat._pressed["team_press"] = true
	await _frames(2)
	var other: AIPlayer = _match._team_b[12]
	other.global_position = SPOT + Vector2(0.0, 350.0)
	_match._team_a[3].global_position = other.global_position + Vector2(-90.0, 0.0)
	foe.is_carrying = false
	other.pick_up_ball()
	await _frames(2)
	_check("the nearest to the new carrier goes", _match._team_a[3].is_sent_to_press and not _match._team_a[5].is_sent_to_press)
	other.is_carrying = false
	_match._team_a[3].pick_up_ball()
	await _frames(2)
	_check("nobody presses their own side", not _match._team_a.any(func(p: AIPlayer) -> bool: return p.is_sent_to_press))
	_seat._pressed["team_press"] = false
	_finished += 1


## `foe` has just got the ball at SPOT, with the person's player off to one side and a team-mate in front.
func _set_up(foe: AIPlayer) -> void:
	_match._resume_play()
	for p: AIPlayer in _match._team_a + _match._team_b:
		p.is_carrying = false
		p.stamina = 1.0
		p.velocity = Vector2.ZERO
		p.global_position = Vector2(-700.0 + p.jersey * 20.0, -400.0 if p.team == 0 else 400.0)
	foe.global_position = SPOT
	_match._team_a[5].global_position = SPOT + Vector2(-140.0, 0.0)
	_match._team_a[6].global_position = SPOT + Vector2(-60.0, 120.0)
	_match._assign(_seat, _match._team_a[6])
	foe.pick_up_ball()
	_ball.carried_for = 0.0
	await _frames(1)


func _hold_carrier(foe: AIPlayer, steps: int) -> void:
	for i in steps:
		foe._tackle_immunity = 1.0
		foe.global_position = SPOT
		foe._pass_cd = 1.0
		_ball.carried_for = 0.0
		await physics_frame


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1
