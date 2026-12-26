extends SceneTree
## Checks real-time tackling in the played match, using real key and pad events.
## Run: godot --headless --fixed-fps 60 --path . -s tests/tackle_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(0.0, 40.0)

var _match: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start_match()
	var keyboard: PlayerInput = _match._slots[0]
	var pad: PlayerInput = _match._slots[1]

	# Seat 0 (home, keyboard) defends against an AI carrier.
	var defender := await _stage(keyboard, false)
	_check("carrier glows for a clean tackle", _match._team_b[7].tackle_glow == TackleRules.Chance.CLEAN)
	await _tap_key(KEY_F)
	_check("play is not frozen", not _match._team_a[3].frozen)
	await _frames(12)
	_check("keyboard press wins the ball", defender.is_carrying)

	defender = await _stage(keyboard, false, 45)
	_check("a late chance glows as knock-loose", _match._team_b[7].tackle_glow == TackleRules.Chance.LOOSE)
	await _tap_key(KEY_F)
	await _frames(9)
	_check("a late press knocks the ball loose", not defender.is_carrying and not _match._team_b[7].is_carrying)

	defender = await _stage(keyboard, false, 72)
	_check("no glow while the carrier shields the ball", _match._team_b[7].tackle_glow == TackleRules.Chance.NONE)
	defender = await _stage(keyboard, false, 5, Vector2(-TackleRules.REACH * 1.3, 0.0))
	await _tap_key(KEY_F)
	_check("a press without a glow is mistimed", defender._stun_timer > 0.0 and _match._team_b[7].is_carrying)

	# Seat 1 (away, pad) carries against seat 0, then the other way round.
	defender = await _stage(keyboard, true)
	_check("a person carrying glows too", _match._team_b[7].tackle_glow == TackleRules.Chance.CLEAN)
	_match._team_b[7]._apply_sidestep()
	await _frames(2)
	_check("a sidestep ends the chance", _match._team_b[7].tackle_glow == TackleRules.Chance.NONE)
	defender = await _stage(pad, true)
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(12)
	_check("pad press wins the ball from a person", defender.is_carrying)

	# An AI tackle on a person is shown first, and a sidestep beats it.
	for dodge: bool in [false, true]:
		await _stage(pad, true)
		var carrier: AIPlayer = _match._team_a[7]
		var tackler: AIPlayer = _match._team_b[7]
		_match._assign(pad, _match._team_b[12])
		_match._windup_defender = tackler
		_match._windup_victim   = carrier
		tackler.tackle_windup   = TackleRules.AI_WINDUP_TIME
		await _hold(tackler, carrier, 20, Vector2(35.0, 0.0))
		_check("the AI's tackle has not landed yet", carrier.is_carrying and tackler.tackle_windup > 0.0)
		if dodge:
			carrier._apply_sidestep()
		await _hold(tackler, carrier, 9, Vector2(35.0, 0.0))
		if dodge:
			_check("a sidestep beats the AI", carrier.is_carrying and tackler._stun_timer > 0.0)
		else:
			_check("the AI's tackle resolves", tackler._tackle_cd > 0.0)

	# A whistle mid-lunge calls the tackle off.
	defender = await _stage(keyboard, false)
	_match._on_tackle_pressed(keyboard)
	_match._award_set_piece("Free kick", SPOT, _match._team_b[8])
	_check("a whistle cancels the tackle", _match._lunger == null and defender._lunge_time <= 0.0)

	print("Tackle checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _start_match() -> void:
	var config := MatchConfig.new()
	for seat in 2:
		var slot := MatchPlayerSlot.new()
		slot.is_keyboard = seat == 0
		slot.device_id   = 0
		slot.team        = seat
		config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)


## Put `seat`'s player beside an opposing carrier (AI, or the other person) for `frames`.
func _stage(seat: PlayerInput, person_carries: bool, frames: int = 15,
		offset: Vector2 = Vector2(-40.0, 0.0)) -> AIPlayer:
	_match._cancel_tackles()
	_match._play_state = 0   # LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	var home_defends := seat.team == 0
	var defender: AIPlayer = _match._team_a[7] if home_defends else _match._team_b[7]
	var carrier: AIPlayer = _match._team_b[7] if home_defends else _match._team_a[7]
	var other: PlayerInput = _match._slots[1 - seat.team]
	_match._assign(seat, defender)
	_match._assign(other, carrier if person_carries else _match._team_b[12])
	carrier.global_position = SPOT
	carrier.pick_up_ball()
	carrier._tackle_immunity = 0.0
	if not person_carries:
		# The match hands a team's carrier to its person, so take that seat out of play.
		other.team = seat.team
	await _hold(defender, carrier, frames, offset)
	other.team = 1 - seat.team
	return defender


## Keep `defender` at `offset` from `carrier`, who faces them and keeps the ball, with
## everyone else out of the way.
func _hold(defender: AIPlayer, carrier: AIPlayer, frames: int, offset: Vector2) -> void:
	for i in frames:
		for p: AIPlayer in _match._all_players():
			if p != defender and p != carrier:
				p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
		carrier.global_position  = SPOT
		carrier.facing           = offset.normalized()
		carrier.steps_taken      = 0.0
		carrier._carry_timer     = 0.0
		defender.global_position = SPOT + offset
		await physics_frame


func _tap_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _tap_pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
