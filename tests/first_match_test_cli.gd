extends SceneTree
## Plays the guided first match with a real controller's events, by somebody who does what the cards say
## and little else, and checks that the lessons come up, count and are remembered.
## Run: godot --headless --fixed-fps 60 --path . -s tests/first_match_test_cli.gd
## Exits with code 1 if any check fails. The player's own progress is put back at the end.
# Don't name FirstMatch or CoachCard here: a script run with -s is compiled before the autoloads they use.

const LIMIT := 30000   # frames
const JUMPS: Array[int] = [9000, 14000]   # when the clock goes on to the end of a half, to save time
const PAD: Dictionary[String, JoyButton] = {
	"pass": JOY_BUTTON_A, "shoot": JOY_BUTTON_B, "solo": JOY_BUTTON_X, "tackle": JOY_BUTTON_RIGHT_SHOULDER,
	"goal": JOY_BUTTON_RIGHT_SHOULDER, "switch_player": JOY_BUTTON_LEFT_SHOULDER, "team_press": JOY_BUTTON_Y, "ui_accept": JOY_BUTTON_A,
	"quick_press": JOY_BUTTON_DPAD_RIGHT,
}

var _failures := 0
var _finished := 0
var _match: Node = null
var _card: Node = null
var _down: Dictionary = {}
var _dash_down := false
var _hold := 0            # frames left to hold what is held for a kick
var _held := JOY_BUTTON_A
var _rest := 0            # frames before the next kick
var _seen: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var had_file := FileAccess.file_exists(TrainingProgress.PATH)
	var own_file := FileAccess.get_file_as_bytes(TrainingProgress.PATH)
	DirAccess.remove_absolute(TrainingProgress.PATH)
	seed(5)
	root.size = Vector2i(1920, 1080)
	root.get_node("GameManager").settings = GameSettings.new()

	_check_words()
	await _check_opening()
	await _check_cards()
	await _check_moments()
	await _play_match()
	await _check_all_done()

	if had_file:
		FileAccess.open(TrainingProgress.PATH, FileAccess.WRITE).store_buffer(own_file)
	else:
		DirAccess.remove_absolute(TrainingProgress.PATH)
	_check("every part ran to the end", _finished == 6)
	print("First match checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Every control named in a lesson has a name on both devices.
func _check_words() -> void:
	var is_whole := true
	for lesson: Lesson in Lesson.all() + [Lesson.welcome()]:
		for text in [lesson.how, lesson.press, lesson.hint]:
			for is_keyboard: bool in [true, false]:
				is_whole = is_whole and not "{" in ControlNames.fill_in(text, is_keyboard)
		is_whole = is_whole and InputMap.has_action(lesson.action)
	_check("every control in a lesson has a name", is_whole)
	_finished += 1


func _check_opening() -> void:
	root.get_node("GameManager").return_to_main_menu()
	await _frames(3)
	current_scene.get_node("%FirstMatchButton").pressed.emit()
	await _frames(3)
	_match = current_scene
	_card = _match.get_node("%CoachCard")
	_check("the button opens the match, stopped on a card", _match.name == "FirstMatch" and paused and _card.visible)
	_check("the other side is always on Easy", _match._difficulties[1].level == Difficulty.Level.EASY)
	await _tap(JOY_BUTTON_A)
	_check("a press at once doesn't close it unread", _card.visible)
	_check("a controller changes the words", "A" in _card.get_node("%Press").get_parsed_text()
			and "left stick" in _card.get_node("%How").get_parsed_text())
	await _frames(45)
	await _tap(JOY_BUTTON_A)
	_check("then it does", not _card.visible and not paused)
	_finished += 1


## A card closes with its control, which then counts in the match, or without.
func _check_cards() -> void:
	var seat: PlayerInput = _match._seat
	for lesson: Lesson in Lesson.all():
		if lesson.id != &"solo":
			continue
		var me := _give_ball(Vector2(-200.0, 0.0))
		me.steps_taken = 3.0
		_match._stop_for(lesson)
		await _frames(45)
		await _tap(JOY_BUTTON_RIGHT_SHOULDER)
		_check("another control doesn't close a card", _card.visible)
		_press(JOY_BUTTON_X, true)
		await _frames(5)
		_check("its own does, and it counts in the match", not _card.visible and not paused and me.steps_taken < 1.0)
		_press(JOY_BUTTON_X, false)
		await _frames(3)
		_check("and is let go", not seat.pressed("solo"))
		_check("which does the lesson", _match.done.has(&"solo"))
		me = _give_ball(Vector2(-200.0, 0.0))
		_match._stop_for(lesson)
		await _frames(45)
		await _tap(JOY_BUTTON_START)
		_check("Start carries on without", not _card.visible and not paused and not _match.get_node("%MatchMenu").visible)
	_match.done.clear()
	var card_for_mouse: Lesson = Lesson.all().filter(func(l: Lesson) -> bool: return l.id == &"kick_pass")[0]
	var on_ball := _give_ball(Vector2(-200.0, 0.0))
	_match._stop_for(card_for_mouse)
	await _frames(45)
	_click(true)
	await _frames(20)
	_check("a mouse button closes a card, and holding it charges the kick", not _card.visible and seat.is_keyboard
			and on_ball.windup_power() > 0.1)
	_click(false)
	await _frames(4)
	_check("letting it go kicks", not on_ball.is_carrying)
	_finished += 1


## Those that may not come up in one match, or that somebody good does before they are told.
func _check_moments() -> void:
	_match._award_kickout(0)
	await _wait_for(&"kickout")
	await _answer_card()
	await _until_kicked()
	_check("a free is another lesson", not _match.done.has(&"free"))
	await _frames(60)
	_match._award_free(0, Vector2(PitchGeometry.HALF_LENGTH - 400.0, 60.0))
	await _wait_for(&"free")
	await _answer_card()
	await _until_kicked()
	_check("taking a free does the lesson", _match.done.has(&"free"))

	var me := _give_ball(Vector2(PitchGeometry.HALF_LENGTH - 180.0, 0.0))
	_clear_defence(me)
	await _wait_for(&"goal")
	await _answer_card()
	await _until_kicked()
	await _frames(3)
	_check("going for goal does the lesson", _match.done.has(&"goal"))
	await _until_live()

	me = _give_ball(Vector2(-100.0, 0.0))
	_clear_defence(me)
	var mate: AIPlayer = _match._team_a[10]
	for t: AIPlayer in _match._team_a.slice(1):
		if t != me and t.global_position.distance_to(me.global_position) < 250.0:
			t.global_position.x = -600.0
	mate.global_position = me.global_position + Vector2(60.0, 95.0)
	mate.ordered_to = mate.global_position
	_match.done[&"kick_pass"] = true
	_match.done[&"solo"] = true
	_match.done[&"hand_pass"] = true
	_match._ball.carried_for = 1.0
	await _wait_for(&"one_two")
	_let_go()
	await _frames(45)
	_steer(Vector2(0.55, 0.85))
	_match._seat.controlled.facing = me.global_position.direction_to(mate.global_position)
	_press(JOY_BUTTON_A, true)
	await _frames(4)
	_press(JOY_BUTTON_A, false)
	await _frames(3)
	mate.ordered_to = Vector2.INF
	_steer(Vector2.RIGHT)
	_dash(true)
	await _frames(90)
	_dash(false)
	_check("a one-two does the lesson", _match.done.has(&"one_two"))
	await _until_live()

	me = _give_ball(Vector2(-100.0, 0.0))
	_clear_defence(me)
	var foe: AIPlayer = _match._team_b[9]
	_match.done.erase(&"tackle")
	me.is_carrying = false
	me.data = PlayerData.new()   # neither is stronger, so that the ring is full before they are past
	foe.data = PlayerData.new()
	foe.global_position = me.global_position + Vector2(110.0, 0.0)
	foe.teammates = [foe]
	foe.pick_up_ball()
	await _wait_for(&"tackle")
	_check("the match stops for a tackle on the white", foe.ring_phase == TackleRules.Phase.WHITE)
	await _answer_card()
	await _frames(40)
	_check("which wins the ball, but isn't yet the lesson done", not foe.is_carrying and not _match.done.has(&"tackle")
			and "wait for it" in _match.get_node("%Reminder").get_parsed_text())
	foe.teammates = _match._team_b
	_match.done.clear()
	_match._shown.clear()
	_seen.clear()
	_finished += 1


## Nobody else near `me`.
func _clear_defence(me: AIPlayer) -> void:
	for t: AIPlayer in _match._team_b.slice(1):
		if t.global_position.distance_to(me.global_position) < 300.0:
			t.global_position = Vector2(-500.0, t.global_position.y)


## Play on until the match stops for `id`, going past any other card.
func _wait_for(id: StringName) -> void:
	_match._shown.erase(id)
	_match._chances.erase(id)
	_match._since_card = 100.0
	for i in 400:
		if _card.visible and _card._lesson.id == id:
			break
		if _card.visible:
			_card.visible = false
			_card.closed.emit(null, "")
			_match._since_card = 100.0
		await physics_frame
	_check("the match stops for %s" % id, _card.visible and _card._lesson.id == id)


func _until_kicked() -> void:
	while _hold > 0:
		_hold -= 1
		_steer(Vector2.RIGHT)
		await physics_frame
	_let_go()
	await _frames(5)


func _until_live() -> void:
	for i in 900:
		if _match._play_state == 0 and not paused:
			break
		if _card.visible:
			_card.visible = false
			_card.closed.emit(null, "")
		if _match._play_state == 1 and _match._seat.controlled.is_set_piece_taker:
			_match._seat.controlled.take_set_piece(true, false)
		await physics_frame


## Do what the cards say, and otherwise go for goal and for the ball.
func _play_match() -> void:
	var frame := 0
	while not _match._full_time and frame < LIMIT:
		frame += 1
		if frame in JUMPS:
			_match._match_time = maxf(_match._match_time, MatchEnding.seconds(_match._half) - 60.0)
		if _card.visible:
			await _answer_card()
		else:
			_play()
		await physics_frame
	_let_go()
	var ids: Array = _match.done.keys()
	print("      cards: %s" % [_seen])
	print("      done:  %s, in %d steps" % [ids, frame])
	_check("the match is played to the end", _match._full_time)
	_check("no card comes up more than it should", Lesson.all().all(func(l: Lesson) -> bool:
		return _seen.count(l.id) <= (1 if not l.is_timed else 1 + int(_match._shown.get(l.id, 0) / 4))))
	for id: StringName in [&"hand_pass", &"switch", &"team_press", &"quick", &"dash", &"runner", &"shield"]:
		_check("%s comes up and can be done" % id, id in _seen and id in ids)
	_check("what they do before being told counts too", &"tackle" in ids and &"kick_pass" in ids and &"solo" in ids and &"point" in ids)
	var frames := 0
	while not _match.get_node("%MatchMenu").visible and frames < 3000:
		frames += 1
		await process_frame
	await _frames(3)
	_check("the end says what is left", "Training Ground" in _match.get_node("%MatchMenu/%Note").text
			or _match._left().is_empty())
	_finished += 1


## The last lesson done is remembered on this computer.
func _check_all_done() -> void:
	_match._full_time = false
	_match._trying = null
	for lesson: Lesson in Lesson.all():
		_match._did(lesson.id)
	_check("doing everything is saved", _match._left().is_empty() and TrainingProgress.load_saved().is_done(&"first_match"))
	_finished += 1


func _answer_card() -> void:
	var lesson: Lesson = _card._lesson
	_seen.append(lesson.id)
	_let_go()
	await _frames(45)
	if lesson.action == "sprint":
		_dash(true)
		await _frames(3)
		_dash(false)
		return
	if lesson.action == "jockey":   # the other trigger, held for long enough to count
		_move_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		await _frames(40)
		_move_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		return
	_press(PAD[lesson.action], true)
	_held = PAD[lesson.action]
	_hold = {&"kick_pass": 26, &"kickout": 40, &"free": 40, &"point": 34, &"goal": 34, &"team_press": 40}.get(lesson.id, 3)
	_rest = 40
	await _frames(1)


func _play() -> void:
	_rest -= 1
	if _hold > 0:
		_hold -= 1
		if _hold == 0:
			_press(_held, false)
		else:
			_steer(_aim_at())
		return
	var me := _match._seat.controlled as AIPlayer
	if me == null:
		return
	var ball: Ball = _match._ball
	var foe: AIPlayer = _match._opponent_carrier_of(0)
	var contest: HighBall = _match._high_ball
	_dash(false)
	_press(JOY_BUTTON_Y, not me.is_carrying and _match._shown.has(&"team_press"))
	if me.is_carrying:
		var to_goal: float = 900.0 - me.global_position.x
		_steer(_aim_at())
		if _match._windup_victim == me:
			_dash(true)
		elif _rest > 0:
			_press(JOY_BUTTON_X, me.steps_taken > 2.6)
		elif _match._play_state == 1:   # a set piece
			_kick(JOY_BUTTON_A, 40)
		elif to_goal < 350.0:
			_kick(JOY_BUTTON_B, int(66 * AIBrain.point_power(to_goal)))
		elif not _match.done.has(&"hand_pass") and _match._shown.has(&"hand_pass"):
			_kick(JOY_BUTTON_A, 3)
		elif not _match.done.has(&"kick_pass") and _match._shown.has(&"kick_pass"):
			_kick(JOY_BUTTON_A, 28)
		else:
			_press(JOY_BUTTON_X, me.steps_taken > 2.6)
	elif foe != null:
		var ahead := foe.global_position + Vector2(-40.0, 0.0) - me.global_position
		_steer(ahead if ahead.length() > 8.0 else Vector2.ZERO)
		_press(JOY_BUTTON_X, false)
		_press(JOY_BUTTON_LEFT_SHOULDER, ahead.length() > 170.0 and _match._shown.has(&"switch") and frame_in(40) < 3)
		_press(JOY_BUTTON_RIGHT_SHOULDER, me.tackle_phase() == TackleRules.Phase.WHITE)
	else:
		var to := (contest.spot if contest != null else ball.global_position) - me.global_position
		_steer(to if to.length() > 8.0 else Vector2.ZERO)
		_press(JOY_BUTTON_LEFT_SHOULDER, false)
		_press(JOY_BUTTON_RIGHT_SHOULDER, contest != null and me.catch_on)


func frame_in(count: int) -> int:
	return Engine.get_physics_frames() % count


## The goal when it is near, and otherwise the team-mate ahead who is nearest.
func _aim_at() -> Vector2:
	var me := _match._seat.controlled as AIPlayer
	if me.is_shooting() or me.global_position.x > 550.0:
		return me.global_position.direction_to(Vector2(PitchGeometry.HALF_LENGTH, 0.0)) if not me.is_lining_up() \
				else Vector2(0.0, -signf(me._aim_y) if absf(me._aim_y) > 6.0 else 0.0)
	if _match.done.has(&"kick_pass"):
		return Vector2.RIGHT
	var best := Vector2(PitchGeometry.HALF_LENGTH, 0.0)
	for t: AIPlayer in me.teammates:
		if t != me and not t.is_keeper and t.global_position.x > me.global_position.x \
				and t.global_position.distance_to(me.global_position) < best.distance_to(me.global_position):
			best = t.global_position
	return me.global_position.direction_to(best)


func _kick(button: JoyButton, frames: int) -> void:
	_press(JOY_BUTTON_X, false)
	_held = button
	_hold = frames
	_rest = 50
	_press(button, true)


func _give_ball(at: Vector2) -> AIPlayer:
	_match._end_high_ball()
	_match._end_throw_in()
	var me: AIPlayer = _match._team_a[9]
	for t: AIPlayer in _match._all_players():
		t.is_carrying = false
	me.global_position = at
	me.pick_up_ball()
	_match._assign(_match._seat, me)
	return me


func _let_go() -> void:
	for button: JoyButton in _down.keys():
		_press(button, false)
	_hold = 0
	_dash(false)
	_steer(Vector2.ZERO)


func _press(button: JoyButton, on: bool) -> void:
	if _down.get(button, false) == on:
		return
	_down[button] = on
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = on
	Input.parse_input_event(e)


func _dash(on: bool) -> void:
	if on != _dash_down:
		_dash_down = on
		_move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if on else 0.0)


func _steer(way: Vector2) -> void:
	way = way.limit_length(1.0)
	_move_axis(JOY_AXIS_LEFT_X, way.x)
	_move_axis(JOY_AXIS_LEFT_Y, way.y)


func _move_axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)


func _click(on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = Vector2(1200.0, 500.0)
	e.global_position = e.position
	e.pressed = on
	Input.parse_input_event(e)


func _tap(button: JoyButton) -> void:
	_press(button, true)
	await _frames(2)
	_press(button, false)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
