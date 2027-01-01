extends SceneTree
## Checks the view of a penalty from behind the kicker, and that left and right are what they are on screen in it, at
## both ends (each team attacks one), for a controller and a mouse. Somebody whose team gives one away goes in goal for it.
## Run: godot --headless --fixed-fps 60 --path . -s tests/penalty_test_cli.gd
## Exits with code 1 if any check fails.

const TRIES := 12
const REACTS := 0.30   # seconds after the taker turns that a quick person dives
const SLOW   := 0.50   # … and one who is too late

var _match: Node = null
var _view: PenaltyView = null
var _seat: PlayerInput = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_projection()
	await _open()
	await _check_taking()
	await _check_mouse()
	await _check_saving(REACTS)
	await _check_saving(SLOW)
	await _check_shootout()
	print("Penalty checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _open() -> void:
	var career := CareerFactory.create("Kerry", 7)
	root.get_node("MatchEngine").play(career.clubs[0], career.clubs[1], 11, null, MatchEnding.Rule.PENALTIES)
	await _steps(5)
	_match = current_scene
	_view = _match._penalty_view
	_seat = _match._slots[0]
	_seat.is_keyboard = false
	_seat.any_device = false
	_seat.device = 0


func _check_projection() -> void:
	for end: float in [-1.0, 1.0]:
		var view := HeadOn.new(end)
		var line := end * PitchGeometry.HALF_LENGTH
		var right := view.spot(Vector2(line, 40.0 * end))
		_check("the kicker's right is right at end %d" % end, right.x > 0.0 and view.turned(Vector2.RIGHT) == Vector2(0.0, end))
		_check("up the screen is towards goal", view.turned(Vector2.UP) == Vector2(end, 0.0)
				and right.y < view.spot(Vector2(end * (PitchGeometry.HALF_LENGTH - Referee.PENALTY_DIST), 0.0)).y)
		_check("a spot on screen is found on the goal line", view.on_goal_line(right.x).is_equal_approx(Vector2(line, 40.0 * end)))
		_check("somebody facing the goal is seen from behind", view.direction(0 if end > 0.0 else 4) == 6)


## A person's own penalty with a controller: pushed left, it goes left.
func _check_taking() -> void:
	for side: float in [-1.0, 1.0]:
		_match._award_set_piece("Penalty!", _match._penalty_spot(0), _match._team_a[13])
		var taker: AIPlayer = _match._sp_taker
		_check("it is seen from behind the kicker", _view.is_open and _view.visible and _view.taker == taker
				and _seat.controlled == taker and _seat.head_on == _view)
		await _steps(45)   # until they may kick
		_steer(side)
		await _steps(14)
		_steer(0.0)
		_seat._pressed["goal"] = true
		await _steps(30)
		_check("the kick being aimed is shown", _match._kick_preview.kick_shown() != null)
		_seat._pressed["goal"] = false
		await _steps(3)
		var across: float = _view._view.spot(_match._ball.global_position).x
		_check("steered %d, it goes there (%.1f)" % [side, across], across * side > 0.5 and _match._ball.is_goal_attempt)
		await _until_closed()
		_check("the usual view comes back", not _view.is_open and _seat.head_on == null and not _view.visible)
		await _steps(5)


func _check_mouse() -> void:
	_seat.is_keyboard = true
	_match._award_set_piece("Penalty!", _match._penalty_spot(0), _match._team_a[13])
	await _steps(3)
	# There is no mouse to move without a screen, so the picture is moved under it.
	for across: float in [-60.0, 60.0]:
		_view._stage.position.x -= (across - _view._stage.get_local_mouse_position().x) * _view._stage.scale.x
		var over: float = _view._stage.get_local_mouse_position().x
		var aims: float = _view._view.spot(_seat.aim_spot(_seat.controlled)).x
		_check("the mouse aims at what it is over (%.1f for %.1f)" % [aims, over], absf(aims - across) < 0.5)
	_view.close()
	_seat.is_keyboard = false
	_match._award_kickout(0)
	await _steps(5)


## Penalties for the other side: the person is in goal, and gets there by watching the taker.
func _check_saving(reacts: float) -> void:
	var saved := 0
	var got_back := true
	var in_goal := true
	var right_way := true
	for i in TRIES:
		_match._award_set_piece("Penalty!", _match._penalty_spot(1), _match._team_b[13])
		var keeper: AIPlayer = _match._team_a[0]
		in_goal = in_goal and _seat.controlled == keeper and keeper.keeps_line and _match._penalty_duel != null
		var duel: PenaltyDuel = _match._penalty_duel
		var saves := keeper.stats.saves
		var went := false
		var steps := 0
		while _view.is_open and steps < 600:
			var reads: bool = duel.has_turned and _match._penalty_time > duel.turns_at + reacts
			_steer(duel.side * _view._view.end if reads else 0.0)
			_seat._pressed["tackle"] = reads and duel.side != 0.0
			await physics_frame
			steps += 1
			if keeper.is_diving() and not went:
				went = true
				right_way = right_way and keeper.velocity.y * duel.side > 0.0
		_steer(0.0)
		_seat._pressed["tackle"] = false
		saved += keeper.stats.saves - saves
		got_back = got_back and not keeper.keeps_line and _match._penalty_duel == null \
				and (_seat.controlled != keeper or keeper.is_carrying or _match._play_state != _match.Play.LIVE)
		await _steps(5)
	_check("the person is in goal for one against them", in_goal)
	_check("…and dives the way they steer", right_way)
	if reacts == REACTS:
		_check("…and saves them by watching (%d of %d)" % [saved, TRIES], saved * 4 >= TRIES * 3)
	else:   # the ones down the middle
		_check("…but not too late (%d of %d)" % [saved, TRIES], saved * 2 <= TRIES)
	_check("…and is an outfield player again afterwards", got_back)


func _check_shootout() -> void:
	_match._start_shootout()
	await _steps(5)
	_check("a shoot-out is seen the same way", _view.is_open and _view.taker != null and _view.keeper.is_keeper)
	_match._next_penalty()
	_check("one after the other", _view.is_open)


func _until_closed() -> void:
	var steps := 0
	while _view.is_open and steps < 400:
		await physics_frame
		steps += 1


func _steer(across: float) -> void:
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = across
	Input.parse_input_event(stick)


func _steps(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)
