extends SceneTree
## Checks the training ground: opens it from the main menu, plays every drill with a real
## controller's events, and checks what counts, what doesn't, and that it is saved.
## Run: godot --headless --fixed-fps 60 --path . -s tests/training_test_cli.gd
## Exits with code 1 if any check fails. The player's own progress is put back at the end.
# Don't name Drill or TrainingGround here: a script run with -s is compiled before the autoloads they use.

const LIMIT := 3600 * 3 / 2   # frames to get a drill right in

var _ground: Node = null
var _failures := 0
var _finished := 0
var _down: Dictionary = {}   # buttons held by the scripted player
var _frame := 0
var _target: AIPlayer = null   # who the kickout is for, and when it began
var _kick_from := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var had_file := FileAccess.file_exists(TrainingProgress.PATH)
	var own_file := FileAccess.get_file_as_bytes(TrainingProgress.PATH)
	DirAccess.remove_absolute(TrainingProgress.PATH)
	root.get_node("GameManager").settings = GameSettings.new()

	_check_names()
	await _check_opening()
	await _check_drills()
	await _check_mistakes()
	await _check_finishing()

	if had_file:
		FileAccess.open(TrainingProgress.PATH, FileAccess.WRITE).store_buffer(own_file)
	else:
		DirAccess.remove_absolute(TrainingProgress.PATH)
	_check("every part ran to the end", _finished == 5)
	print("Training checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_names() -> void:
	_check("keyboard names", ControlNames.of("tackle", true) == "F" and ControlNames.of("pass", true) == "left click"
			and ControlNames.of("sprint", true) == "Shift")
	_check("controller names", ControlNames.of("tackle", false) == "right bumper"
			and ControlNames.of("pass", false) == "A" and ControlNames.of("jockey", false) == "left trigger")
	_finished += 1


func _check_opening() -> void:
	root.get_node("GameManager").return_to_main_menu()
	await _frames(3)
	_check("Player Career can be opened", not current_scene.get_node("%PlayerCareerButton").disabled)
	current_scene.get_node("%TrainingButton").pressed.emit()
	await _frames(3)
	_ground = current_scene
	_check("the button opens the training ground", _ground.name == "TrainingGround")
	_check("it opens on the drills, stopped", _ground.get_node("%TrainingMenu").visible and paused)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check("a controller moves down the list", _ground.get_node("%TrainingMenu")._shown == 1)
	_check("…and takes the controls", not _ground._slots[0].is_keyboard)
	await _tap(JOY_BUTTON_DPAD_UP)
	await _tap(JOY_BUTTON_A)
	_check("a press starts the drill", not paused and _ground.drill == _ground.drills[0] and _ground._is_trying)
	_finished += 1


## Every drill can be done, by somebody who does what it says.
func _check_drills() -> void:
	for d: RefCounted in _ground.drills:
		_ground.open_drill(d)
		_ground.rng.seed = 7
		var tries := 0
		var verdicts: Array[String] = []
		var was_trying := true
		_frame = 0
		while _ground.done < 3 and _frame < LIMIT:
			if _ground._is_trying:
				_play(d)
			else:
				_let_go()
				_kick_from = -1
				if was_trying:
					tries += 1
					verdicts.append(_ground.get_node("%Verdict").get_parsed_text())
			was_trying = _ground._is_trying
			_frame += 1
			await physics_frame
		_let_go()
		_check("%s can be done (%d of %d) %s" % [d.id, _ground.done, tries, verdicts], _ground.done >= 3)
	_finished += 1


## What a person is told not to do doesn't count.
func _check_mistakes() -> void:
	_check("standing still loses the tackle", await _attempt(&"tackle", func(_d: RefCounted) -> void: pass) == 0)
	_check("standing still loses the catch", await _attempt(&"catch", func(_d: RefCounted) -> void: pass) == 0)
	_check("diving first is sent the wrong way", await _attempt(&"save", func(_d: RefCounted) -> void:
		_steer(Vector2.RIGHT)
		_hold(JOY_BUTTON_RIGHT_SHOULDER, _ground._penalty_duel.turns_at - _ground._penalty_time < 0.2)) == 0)
	_check("nobody dives for them", await _attempt(&"save_shot", func(_d: RefCounted) -> void: pass) == 0)
	_check("standing still blocks nothing", await _attempt(&"block", func(_d: RefCounted) -> void: pass) == 0)
	_check("nor does standing in the way", await _attempt(&"block", func(d: RefCounted) -> void:
		var gap: Vector2 = d._foe.global_position + d._foe.facing * 38.0 - _ground.trainee.global_position
		_steer(gap if gap.length() > 6.0 else Vector2.ZERO)) == 0)
	_check("without the shield they lose it", await _attempt(&"shield", func(_d: RefCounted) -> void: pass) == 0)
	_check("they have to be sent", await _attempt(&"team_press", func(_d: RefCounted) -> void: pass) == 0)
	_check("mashing doesn't win a tackle", await _attempt(&"tackle", func(_d: RefCounted) -> void:
		_hold(JOY_BUTTON_RIGHT_SHOULDER, _frame % 8 < 4)) == 0)
	_check("running with no solo gives too many steps", await _attempt(&"carry", func(_d: RefCounted) -> void:
		_steer(Vector2.RIGHT)) == 0)
	_check("a kick isn't a hand pass", await _attempt(&"hand_pass", func(_d: RefCounted) -> void:
		_hold_for(JOY_BUTTON_A, 0.5)) == 0)
	_check("a shot at a standstill isn't a curler", await _attempt(&"curler", func(_d: RefCounted) -> void:
		_hold_for(JOY_BUTTON_B, 0.6)) == 0)
	_check("a hand pass isn't a kick", await _attempt(&"kick_pass", func(_d: RefCounted) -> void:
		_hold(JOY_BUTTON_A, _frame > 5 and _frame < 9)) == 0)
	_check("passing without the dash isn't a one-two", await _attempt(&"one_two", func(d: RefCounted) -> void:
		_steer(_ground.trainee.global_position.direction_to(d._mate.global_position) if _frame < 6 else Vector2.ZERO)
		_hold(JOY_BUTTON_A, _frame > 20 and _frame < 24)) == 0)
	_check("a runner has to be sent", await _attempt(&"called_run", func(_d: RefCounted) -> void:
		_hold_for(JOY_BUTTON_A, 0.5)) == 0)
	_check("the match goes on as usual", Engine.time_scale == 1.0 and _ground._play_state == 0)
	_finished += 1


## Doing a drill enough times ends it, saves it and moves on.
func _check_finishing() -> void:
	var d: RefCounted = _ground.drills[0]
	_ground.open_drill(d)
	for i in d.goal:
		_ground.succeed("")
		if i < d.goal - 1:
			_ground._start_attempt()
	await _frames(110)
	var menu: Node = _ground.get_node("%TrainingMenu")
	_check("the drills open again when one is done", menu.visible and paused)
	_check("…on the next one", menu._shown == 1)
	_check("it is saved", TrainingProgress.load_saved().is_done(d.id)
			and TrainingProgress.load_saved().best(d.id) >= d.goal)
	await _frames(60)
	await _tap(JOY_BUTTON_A)
	_check("a press starts the next", _ground.drill == _ground.drills[1] and not paused)
	await _tap(JOY_BUTTON_START)
	_check("Start opens the menu", menu.visible)
	await _tap(JOY_BUTTON_START)
	_check("…and closes it", not menu.visible and not paused)
	await _tap(JOY_BUTTON_START)
	menu.leave_requested.emit()
	await _frames(3)
	_check("leaving goes to the main menu", current_scene.name == "MainMenu" and not paused)
	_finished += 1


## Play one attempt of `id` with `how`, and return how many times it went right.
func _attempt(id: StringName, how: Callable) -> int:
	for d: RefCounted in _ground.drills:
		if d.id == id:
			_ground.rng.seed = 7
			_ground.open_drill(d)
	_frame = 0
	while _ground._is_trying and _frame < 1200:
		how.call(_ground.drill)
		_frame += 1
		await physics_frame
	_let_go()
	print("      %s" % _ground.get_node("%Verdict").get_parsed_text())
	return _ground.done


# ── The scripted player ───────────────────────────────────────────────────────

func _play(d: RefCounted) -> void:
	var me: AIPlayer = _ground.trainee
	var ball: Ball = _ground._ball
	var t := int(d.elapsed * 60.0)
	match d.id:
		&"hand_pass":
			_steer(me.global_position.direction_to(d._mate.global_position) if t < 6 else Vector2.ZERO)
			_hold(JOY_BUTTON_A, t > 20 and t < 24)
		&"kick_pass", &"points", &"two_points", &"goals":
			var target: Vector2 = d._mate.global_position if d.id == &"kick_pass" \
					else Vector2(PitchGeometry.HALF_LENGTH, 0.0) if d.id in [&"points", &"two_points"] \
					else Vector2(PitchGeometry.HALF_LENGTH, -signf(me.global_position.y) * 42.0)
			var far := me.global_position.distance_to(target)
			_steer(me.global_position.direction_to(target) if t < 6 else Vector2.ZERO)
			if d.id == &"goals":   # aim at one corner, and move to the other late
				_steer(me.global_position.direction_to(target * Vector2(1.0, -1.0)) if t < 6
						else Vector2(0.0, signf(target.y)) if t > 36 else Vector2.ZERO)
			if d.id == &"two_points":
				_hold(JOY_BUTTON_B, t > 20 and t < 20 + int(66 * ShotRules.TWO_POWER))
			elif d.id == &"points":
				_hold(JOY_BUTTON_B, t > 20 and t < 20 + int(66 * AIBrain.point_power(far)))
			else:
				var power := BallPhysics.kick_pass_power_for_distance(far) if d.id == &"kick_pass" else 0.68
				_hold_for(JOY_BUTTON_A if d.id == &"kick_pass" else JOY_BUTTON_RIGHT_SHOULDER, power, t)
		&"curler":   # up to speed, then shoot and bring the aim in between the posts
			if t < 25:
				_steer(Vector2(0.0, d._way))
			else:
				_steer(Vector2(0.0, -signf(me._aim_y)) if absf(me._aim_y) > 6.0 else Vector2.ZERO)
			_hold(JOY_BUTTON_B, t >= 25 and t < 25 + 60)
		&"carry":
			_steer(me.global_position.direction_to(d._ring))
			_hold(JOY_BUTTON_X, me.steps_taken > 3.0)
		&"solo_and_go":
			_steer(me.global_position.direction_to(d._ring))
			_hold(JOY_BUTTON_X, t == 20 or me.steps_taken > 3.0)
		&"free":
			var far := me.global_position.distance_to(Vector2(PitchGeometry.HALF_LENGTH, 0.0))
			_steer(me.global_position.direction_to(Vector2(PitchGeometry.HALF_LENGTH, 0.0)) if t < 12 else Vector2.ZERO)
			_hold(JOY_BUTTON_B, t > 20 and t < 20 + int(66 * AIBrain.point_power(far)))
		&"penalty":
			_steer(Vector2.LEFT if t < 15 else Vector2.RIGHT if t > 96 else Vector2.ZERO)
			_hold(JOY_BUTTON_B, t > 80 and t < 80 + 45)
		&"save_shot":
			# Somebody who sees where it is going, a third of a second late.
			var spot := me.place_to_be() if d._struck_at >= 0.0 and d.elapsed > d._struck_at + 0.2 else Vector2.INF
			var across := spot.y - me.global_position.y if spot.is_finite() else 0.0
			_steer(Vector2(0.0, signf(across)) if absf(across) > 9.0 else Vector2.ZERO)
			_hold(JOY_BUTTON_RIGHT_SHOULDER, absf(across) > 9.0)
		&"save":
			# Somebody who sees the taker turn, a quarter of a second late.
			var duel: PenaltyDuel = _ground._penalty_duel
			var saw: bool = duel.has_turned and d.elapsed > duel.turns_at + 0.25
			_steer(Vector2(duel.side, 0.0) if saw else Vector2.ZERO)
			_hold(JOY_BUTTON_RIGHT_SHOULDER, saw and duel.side != 0.0)
		&"kickout":
			_play_kickout(me, ball)
		&"block":
			var gap: Vector2 = d._foe.global_position + d._foe.facing * 38.0 - me.global_position
			_steer(gap if gap.length() > 6.0 else Vector2.ZERO)
			_hold(JOY_BUTTON_RIGHT_SHOULDER, me.block_left < 0.2)
		&"dash":
			_steer(Vector2.RIGHT)
			_trigger(JOY_AXIS_TRIGGER_RIGHT, _ground._windup_defender != null)
			_hold(JOY_BUTTON_X, me.steps_taken > 3.0)
		&"shield":   # until they are close, and then aim at them for a moment
			_trigger(JOY_AXIS_TRIGGER_LEFT, t > 3 and me.is_carrying)
			var is_near: bool = d._mate.global_position.distance_to(me.global_position) < 110.0
			_steer(me.global_position.direction_to(d._mate.global_position) if is_near else Vector2.ZERO)
			_kick_from = t if is_near and _kick_from < 0 else _kick_from
			_hold(JOY_BUTTON_A, is_near and t > _kick_from + 6 and t < _kick_from + 10)
		&"tackle":
			var gap: Vector2 = d._foe.global_position - me.global_position
			if d._foe.is_carrying and gap.x > 0.0:   # stay in their way and let them come
				_steer(Vector2(0.0, gap.y) if absf(gap.y) > 6.0 else Vector2.ZERO)
			else:
				_steer((ball.global_position if ball.carrier == null else d._foe.global_position + Vector2(-60.0, 0.0))
						- me.global_position)
			_hold(JOY_BUTTON_RIGHT_SHOULDER, me.tackle_phase() == TackleRules.Phase.WHITE)
		&"catch", &"contest", &"punch":
			var contest: HighBall = _ground._high_ball
			var gap := contest.spot - me.global_position if contest != null else Vector2.ZERO
			_steer(gap if gap.length() > 8.0 else Vector2.ZERO)
			_hold(JOY_BUTTON_A if d.id == &"punch" else JOY_BUTTON_RIGHT_SHOULDER,
					contest != null and me.catch_left <= 0.0)
		&"one_two":
			_steer(me.global_position.direction_to(d._mate.global_position) if t < 6 else Vector2.ZERO)
			_hold(JOY_BUTTON_A, t > 20 and t < 24)
			if d._struck_at >= 0.0:   # on past the defender, on the side away from the team-mate
				_steer(Vector2(1.0, 0.0))
			_trigger(JOY_AXIS_TRIGGER_RIGHT, d._struck_at >= 0.0 and d.elapsed < d._struck_at + 0.15)
		&"called_run":
			var spot := me._pass_spot(d._mate)
			_steer(me.global_position.direction_to(d._mate.global_position if t < 8 else spot) if me.is_carrying else Vector2.ZERO)
			_hold(JOY_BUTTON_LEFT_SHOULDER, t > 10 and t < 14)
			_hold_for(JOY_BUTTON_A, BallPhysics.kick_pass_power_for_distance(me.global_position.distance_to(spot)), t)
		&"attack":
			var on: AIPlayer = _ground._slots[0].controlled
			var goal := Vector2(PitchGeometry.HALF_LENGTH, 0.0)
			_steer(on.global_position.direction_to(goal))
			_hold(JOY_BUTTON_B, on.is_carrying and t % 60 < int(66 * AIBrain.point_power(on.global_position.distance_to(goal))))
		&"team_press":   # hold it, and stand between the two of them
			_hold(JOY_BUTTON_Y, t > 5)
			var foe: AIPlayer = ball.carrier
			var to := ball.global_position
			if foe != null and foe.team == 1:
				to = foe.global_position.lerp((d._other if foe == d._foe else d._foe).global_position, 0.6)
			_steer(to - me.global_position if to.distance_to(me.global_position) > 8.0 else Vector2.ZERO)
		&"defend":
			var on: AIPlayer = _ground._slots[0].controlled
			var foe: AIPlayer = ball.carrier
			if foe == null or foe.team == 0:
				_steer(ball.global_position - on.global_position)
				return
			var ahead := foe.global_position + Vector2(-40.0, 0.0)
			_steer(ahead - on.global_position)
			_hold(JOY_BUTTON_LEFT_SHOULDER, on.global_position.distance_to(foe.global_position) > 160.0 and t % 20 < 3)
			_hold(JOY_BUTTON_RIGHT_SHOULDER, on.tackle_phase() == TackleRules.Phase.WHITE)


## Look for a free runner, face where they will be and kick it to them. Then go for the ball.
func _play_kickout(keeper: AIPlayer, ball: Ball) -> void:
	if not keeper.is_carrying:
		var contest: HighBall = _ground._high_ball
		var on: AIPlayer = _ground._slots[0].controlled
		var to: Vector2 = contest.spot if contest != null else ball.predicted_landing_point()
		_steer(to - on.global_position if to.distance_to(on.global_position) > 8.0 else Vector2.ZERO)
		_hold(JOY_BUTTON_RIGHT_SHOULDER, contest != null and on.catch_left <= 0.0)
		return
	if _kick_from < 0 or _frame > _kick_from + 220:
		_target = keeper._free_kickout_target()
		_kick_from = _frame if _target != null else -1
	if _target == null:
		return
	var spot := keeper._pass_spot(_target)
	var is_held := _frame - _kick_from > 45   # time for the crosshair to get there
	_steer((spot - keeper.crosshair) / 60.0 if keeper.is_placing_kick() and not is_held else Vector2.ZERO)
	_hold(JOY_BUTTON_A, is_held and not keeper.is_on_crosshair() and _frame - _kick_from < 200)


## Hold `button` for `power`.
func _hold_for(button: JoyButton, power: float, t := _frame) -> void:
	var from := 30
	_hold(button, t >= from and t < from + ceili(66.0 * power))


func _steer(way: Vector2) -> void:
	way = way.limit_length(1.0)
	for axis: Array in [[JOY_AXIS_LEFT_X, way.x], [JOY_AXIS_LEFT_Y, way.y]]:
		_move_axis(axis[0], axis[1])


func _trigger(axis: JoyAxis, on: bool) -> void:
	_move_axis(axis, 1.0 if on else 0.0)


func _move_axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)


func _hold(button: JoyButton, on: bool) -> void:
	if _down.get(button, false) == on:
		return
	_down[button] = on
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = on
	Input.parse_input_event(e)


func _let_go() -> void:
	for button: JoyButton in _down:
		_hold(button, false)
	_steer(Vector2.ZERO)
	_trigger(JOY_AXIS_TRIGGER_RIGHT, false)
	_trigger(JOY_AXIS_TRIGGER_LEFT, false)


func _tap(button: JoyButton) -> void:
	_hold(button, true)
	await _frames(2)
	_hold(button, false)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
