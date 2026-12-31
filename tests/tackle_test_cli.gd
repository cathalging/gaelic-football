extends SceneTree
## Checks real-time tackling in the played match, using real key and pad events.
## Run: godot --headless --fixed-fps 60 --path . -s tests/tackle_test_cli.gd
## Exits with code 1 if any check fails.

const SPOT := Vector2(0.0, 40.0)
## Angles to tackle from, in degrees off dead ahead of the carrier.
const AHEAD  := 0.0
const BESIDE := 90.0
const BEHIND := 180.0
const ANGLES: Array[float] = [AHEAD, BESIDE, BEHIND]

var _match: Node = null
var _failures := 0
var _carrier_stamina := 0.0   # with none, an AI can't break a tackle


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_angles()
	await _start_match()
	var keyboard: PlayerInput = _match._slots[0]
	var pad: PlayerInput = _match._slots[1]

	# Seat 0 (home, keyboard) defends against an AI carrier, from each angle in turn.
	var ai_carrier: AIPlayer = _match._team_b[7]
	for angle in ANGLES:
		var side := "%d degrees" % angle
		var full := ceili(TackleRules.fill_time(angle) * 60.0)
		var white := int(TackleRules.white_time(angle, 1.0) * 60.0)
		var filling := TackleRules.Phase.FILLING_LOOSE if angle == BEHIND else TackleRules.Phase.FILLING
		var defender := await _stage(keyboard, false, 5, angle)
		_check("%s: the ring starts by filling, in the colour of what it is for" % side, ai_carrier.ring_phase == filling)
		await _tap_key(KEY_F)
		await _frames(12)
		# Or, rarely, a foul: the odds are seeded.
		_check("%s: an early press is mistimed" % side,
				(ai_carrier.is_carrying or ai_carrier.is_down()) and defender._tackle_cd > 0.0)
		_check("%s: an early press empties the ring" % side, defender._tackle_ring == 0.0)
		await _stage(keyboard, false, full - 4, angle)
		_check("%s: not on too soon" % side, ai_carrier.ring_phase == filling)
		defender = await _stage(keyboard, false, full + 4, angle)
		_check("%s: on when full, and gold from behind" % side,
				ai_carrier.ring_phase == (TackleRules.Phase.LOOSE if angle == BEHIND else TackleRules.Phase.WHITE))
		await _tap_key(KEY_F)
		_check("%s: play is not frozen" % side, not _match._team_a[3].frozen)
		await _frames(7)
		if angle == BEHIND:
			_check("180 degrees: only knocks the ball loose", not defender.is_carrying and not ai_carrier.is_carrying)
		else:
			_check("%s: wins the ball" % side, defender.is_carrying)
		defender = await _stage(keyboard, false, full + white + 4, angle)
		_check("%s: gold when late" % side, ai_carrier.ring_phase == TackleRules.Phase.FADING)
		await _tap_key(KEY_F)
		await _frames(7)
		_check("%s: a late press knocks the ball loose" % side, not defender.is_carrying and not ai_carrier.is_carrying)

	# The ring starts before the carrier arrives, but a tackle isn't on until they do.
	var approaching := await _stage(keyboard, false, 30, AHEAD, 1.8)
	_check("front: full before they arrive, but not white",
			ai_carrier.ring_phase == TackleRules.Phase.FILLING and ai_carrier.ring_fill >= 1.0)
	await _hold(approaching, ai_carrier, 3, AHEAD)
	_check("front: white as they arrive", ai_carrier.ring_phase == TackleRules.Phase.WHITE)
	approaching = await _stage(keyboard, false, 30, AHEAD, 1.8)
	await _tap_key(KEY_F)
	_check("front: a press before they arrive is mistimed", approaching._tackle_cd > 0.0)

	await _check_loose_ball(keyboard, ai_carrier)
	await _check_ai_breaks(keyboard, ai_carrier)
	await _check_promise(keyboard, ai_carrier)
	await _check_ai_tackle_places(pad)

	for gap: int in [4, 8, 10]:
		_check("spamming every %d frames never wins the ball" % gap, await _spam(keyboard, gap) == 0)

	# Seat 1 (away, pad) carries against seat 0, then the other way round.
	await _stage(keyboard, true, 20)
	_check("the ring shows on a person too", ai_carrier.ring_phase == TackleRules.Phase.WHITE)
	ai_carrier._apply_sidestep()
	await _frames(2)
	_check("a sidestep empties the ring", ai_carrier.ring_phase == TackleRules.Phase.NONE)
	var defender := await _stage(pad, true, 20)
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(12)
	_check("pad press wins the ball from a person", defender.is_carrying)

	# An AI needs a full ring of its own to tackle a person, so shielding the ball holds it off.
	for angle: float in [AHEAD, BEHIND]:
		await _stage(pad, true, 1)
		var tackler: AIPlayer = _match._team_b[7]
		_match._assign(pad, _match._team_b[12])
		await _hold(tackler, _match._team_a[7], 30, angle)
		var ready := tackler._tackle_ring >= 1.0
		_check("an AI %d degrees round a person is %s after half a second" % [angle,
				"held off" if angle == BEHIND else "ready"], ready == (angle == AHEAD))

	# An AI tackle on a person is shown first, and a sidestep beats it.
	for dodge: bool in [false, true]:
		await _stage(pad, true)
		var carrier: AIPlayer = _match._team_a[7]
		var tackler: AIPlayer = _match._team_b[7]
		_match._assign(pad, _match._team_b[12])
		_match._windup_defender = tackler
		_match._windup_victim   = carrier
		tackler.tackle_windup   = TackleRules.AI_WINDUP_TIME
		await _hold(tackler, carrier, 20, AHEAD)
		_check("the AI's tackle has not landed yet", carrier.is_carrying and tackler.tackle_windup > 0.0)
		if dodge:
			carrier._apply_sidestep()
		await _hold(tackler, carrier, 9, AHEAD)
		if dodge:
			_check("a sidestep beats the AI", carrier.is_carrying and tackler._stun_timer > 0.0)
		else:
			_check("the AI's tackle resolves", tackler._tackle_cd > 0.0)

	# A whistle mid-lunge calls the tackle off.
	defender = await _stage(keyboard, false, 20)
	_match._on_tackle_pressed(keyboard)
	_match._award_set_piece("Free kick", SPOT, _match._team_b[8])
	_check("a whistle cancels the tackle", _match._lunger == null and defender._lunge_time <= 0.0)

	print("Tackle checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Every degree further round the carrier is harder, with no jumps, and the same on both sides.
func _check_angles() -> void:
	var smooth := true
	for degrees in range(int(TackleRules.IN_FRONT_DEGREES), 180):
		var slower := TackleRules.fill_time(degrees + 1.0) - TackleRules.fill_time(degrees)
		var shorter := TackleRules.white_time(degrees, 1.0) - TackleRules.white_time(degrees + 1.0, 1.0)
		smooth = smooth and slower > 0.0 and slower < 0.03 and shorter > 0.0 and shorter < 0.02
	_check("the ring gets steadily harder with the angle", smooth)
	var up := TackleRules.degrees_off(Vector2.RIGHT, Vector2.from_angle(-1.0))
	var down := TackleRules.degrees_off(Vector2.RIGHT, Vector2.from_angle(1.0))
	_check("both sides of the carrier are the same", is_equal_approx(up, down))
	var cutoff := TackleRules.LOOSE_ONLY_DEGREES
	_check("a clean win stops at the cut-off",
			TackleRules.chance(TackleRules.phase(1.1, cutoff - 1.0, 1.0)) == TackleRules.Chance.CLEAN
			and TackleRules.chance(TackleRules.phase(1.1, cutoff + 1.0, 1.0)) == TackleRules.Chance.LOOSE)
	_check("there is time to react to every white, a poor tackler's too", TackleRules.white_time(180.0, 0.7) >= 0.3)
	var toward := TackleRules.spill_towards(Vector2.ZERO, Vector2(30, 0), Vector2.UP)
	_check("a loose ball goes the way they push", toward.y < -0.5 and toward.x > 0.0)
	_check("…never back to them", TackleRules.spill_towards(Vector2.ZERO, Vector2(30, 0), Vector2(-1, 0.1)).x > 0.0)
	_check("…and straight on if they don't", TackleRules.spill_towards(Vector2.ZERO, Vector2(30, 0)) == Vector2.RIGHT)


## A ball knocked loose runs away from the tackler, and nobody can gather it straight away.
func _check_loose_ball(seat: PlayerInput, carrier: AIPlayer) -> void:
	var defender := await _stage(seat, false, 20, AHEAD)
	var ball: Ball = _match._ball
	var away := (carrier.global_position - defender.global_position).normalized()
	defender.knock_loose(carrier, TackleRules.spill_direction(
			defender.global_position, carrier.global_position, _match._rng))
	_check("a loose ball runs away from the tackler", ball.velocity.dot(away) > 0.0)
	_check("the tackler is off balance", defender._stun_timer > 0.0)
	var bystander: AIPlayer = _match._team_a[3]
	var held := false
	for i in int(TackleRules.SKID_TIME * 60.0) - 2:
		bystander.global_position = ball.global_position
		await physics_frame
		held = held or ball.carrier != null
	_check("nobody gathers it while it skids", not held)
	for i in 6:
		bystander.global_position = ball.global_position
		await physics_frame
	_check("then the nearest player can", ball.carrier == bystander)


## An AI with a dash in hand gets clear of a ring that fills slowly, but never of one that is full.
func _check_ai_breaks(seat: PlayerInput, carrier: AIPlayer) -> void:
	var notice := ceili(TackleRules.AI_NOTICE_TIME * 60.0)
	_carrier_stamina = 1.0
	await _stage(seat, false, notice - 3, BEHIND)
	_check("an AI takes a moment to see a tackle coming", not carrier.is_shielded() and carrier.shows_dash)
	await _stage(seat, false, notice + 3, BEHIND)
	_check("then dashes clear before the ring is full", carrier.is_shielded() and carrier.is_carrying)
	_check("and it costs them a dash", carrier.stamina < 0.9)
	var white := ceili(TackleRules.fill_time(AHEAD) * 60.0) + 2
	var stays := ceili(TackleRules.white_time(AHEAD, 1.0) * 60.0) - 4
	await _stage(seat, false, white + stays, AHEAD)
	_check("from in front they are caught, dash or no dash", not carrier.is_shielded() and carrier.is_caught
			and carrier.ring_phase == TackleRules.Phase.WHITE)
	_carrier_stamina = 0.0


## White is a promise: turning, moving off a little or wanting to pass doesn't take it back.
func _check_promise(seat: PlayerInput, carrier: AIPlayer) -> void:
	var white := ceili(TackleRules.fill_time(AHEAD) * 60.0) + 3
	var defender := await _stage(seat, false, white, AHEAD)
	await _hold(defender, carrier, 6, BEHIND, 1.7)
	_check("a carrier who turns and runs is still white", carrier.ring_phase == TackleRules.Phase.WHITE)
	await _tap_key(KEY_F)
	await _frames(12)
	_check("and a press still wins the ball cleanly", defender.is_carrying)
	await _stage(seat, false, white, AHEAD)
	carrier._begin_ai_kick(KickForecast.KICK_PASS, 0.1)
	carrier._ai_kick_target = _match._team_b[8]
	await _hold(defender, carrier, 14, AHEAD)
	_check("a kick pass waits until the chance has gone", carrier.is_carrying)
	carrier._ai_kick = &""


## What an AI's tackle on a person does goes by where it came from, every time.
func _check_ai_tackle_places(pad: PlayerInput) -> void:
	for angle: float in [AHEAD, BESIDE, BEHIND]:
		var clean := 0
		var loose := 0
		for i in 12:
			await _stage(pad, true, 1)
			var carrier: AIPlayer = _match._team_a[7]
			var tackler: AIPlayer = _match._team_b[7]
			_match._assign(pad, _match._team_b[12])
			await _hold(tackler, carrier, 1, angle)
			_match._land_ai_tackle(tackler, carrier)
			clean += int(tackler.is_carrying)
			loose += int(_match._ball.carrier == null and not carrier.is_down())
		_check("an AI's tackle from %d degrees is always the same, but for a rare foul (%d clean, %d loose)" % [angle, clean, loose],
				clean >= 9 and loose == 0 if angle == AHEAD else loose >= 9 and clean == 0)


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
		angle: float = AHEAD, spread: float = 1.0) -> AIPlayer:
	_match._cancel_tackles()
	_match._foul.close()   # from an early press that was a foul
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
	carrier.stamina = _carrier_stamina
	if not person_carries:
		# The match hands a team's carrier to its person, so take that seat out of play.
		other.team = seat.team
	await _hold(defender, carrier, frames, angle, spread)
	other.team = 1 - seat.team
	return defender


## Press tackle every `gap` frames for two seconds at each angle, starting before there is
## anything to see. Returns how often it cost the carrier the ball.
func _spam(seat: PlayerInput, gap: int) -> int:
	var wins := 0
	for angle in ANGLES:
		var defender := await _stage(seat, false, 1, angle)
		for i in 120:
			seat._pressed["tackle"] = i % gap < gap / 2
			await _hold(defender, _match._team_b[7], 1, angle)
			if _match._play_state != 0 or _match._team_b[7].is_down():
				break   # a foul, which gives the carrier's team the free
			if not _match._team_b[7].is_carrying:
				wins += 1
				break
		seat._pressed["tackle"] = false
	return wins


## Keep `defender` at one angle to `carrier`, who keeps the ball and faces the goal they
## attack, with everyone else out of the way. `spread` moves them further apart.
func _hold(defender: AIPlayer, carrier: AIPlayer, frames: int, angle: float,
		spread: float = 1.0) -> void:
	var forward := 1.0 if carrier.team == 0 else -1.0
	var offset := Vector2(40.0 * forward * spread, 0.0).rotated(deg_to_rad(angle))
	for i in frames:
		for p: AIPlayer in _match._all_players():
			if p != defender and p != carrier:
				p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
		carrier.global_position  = SPOT
		carrier.facing           = Vector2(forward, 0.0)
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
