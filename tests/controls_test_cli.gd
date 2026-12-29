extends SceneTree
## Checks how a match copes with the things that happen to real controls: very quick taps, switching
## to another window, and a controller that comes out.
## Run: godot --headless --fixed-fps 60 --path . -s tests/controls_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
var _match: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start_match()
	await _check_taps()
	await _check_window()
	await _check_carrying()
	await _check_unplugging()
	await _check_boards()
	await _check_control_bar()
	await _check_learning()
	_check("every part ran to the end", _finished == 7)
	print("Control checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## The keyboard against a controller.
func _start_match() -> void:
	var cfg := MatchConfig.single_player()
	var pad := MatchPlayerSlot.new()
	pad.is_keyboard = false
	pad.device_id = 3
	pad.team = 1
	cfg.slots.append(pad)
	root.get_node("GameManager").start_match(cfg)
	await _frames(4)
	_match = current_scene


func _check_taps() -> void:
	var seat: PlayerInput = _match._slots[0]
	_send_key(KEY_F, true)
	_send_key(KEY_F, false)
	Input.flush_buffered_events()
	_check("a tap shorter than a frame counts", seat.just_pressed("tackle") and seat.pressed("tackle"))
	await _frames(2)
	_check("and only once", not seat.just_pressed("tackle") and not seat.pressed("tackle"))

	var trigger: PlayerInput = _match._slots[1]
	var presses := 0
	for amount: float in [0.3, 0.6, 0.7, 0.8, 1.0, 0.9, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.device = 3
		e.axis = JOY_AXIS_TRIGGER_RIGHT
		e.axis_value = amount
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		presses += int(trigger.just_pressed("sprint"))
		await _frames(2)
	_check("a trigger pulled slowly is one press", presses == 1)
	_check("and it is let go", not trigger.pressed("sprint"))
	_finished += 1


func _check_window() -> void:
	var seat: PlayerInput = _match._slots[0]
	_send_key(KEY_E, true)
	await _frames(2)
	_check("a held key is held", seat.pressed("jockey"))
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("switching to another window stops the match", paused and _match.get_node("%MatchMenu").visible)
	_check("and lets go of every button", not seat.pressed("jockey"))
	_match.get_node("%MatchMenu").close()
	await _frames(2)
	_check("the match goes on afterwards", not paused and not seat.pressed("jockey"))
	_send_key(KEY_E, false)
	_finished += 1


## The line at the bottom says what can be pressed now, on the device in use.
func _check_control_bar() -> void:
	var game := root.get_node("GameManager")
	game.settings = GameSettings.new()
	_check("with two people here there is no one answer", not _match._hud.control_bar.visible)
	game.start_match(MatchConfig.single_player())
	await _frames(4)
	_match = current_scene
	var bar: Node = _match._hud.control_bar
	var seat: PlayerInput = _match._slots[0]
	_match._end_high_ball()
	_match._end_throw_in()
	var me: AIPlayer = _match._team_a[9]
	me.global_position = Vector2(300.0, 200.0)
	me.pick_up_ball()
	_match._assign(seat, me)
	await _frames(15)
	_check("with the ball it says how to shoot", bar.visible and "Space hold for a goal" in bar._text.get_parsed_text())
	seat.is_keyboard = false
	await _frames(15)
	_check("…on a controller too", "right bumper hold for a goal" in bar._text.get_parsed_text())
	seat.is_keyboard = true
	_match._award_kickout(1)
	await _frames(15)
	_check("it changes with the play", not "for a goal" in bar._text.get_parsed_text())
	var widest := 0.0
	for moment: int in ControlGuide.AT:
		for is_keyboard: bool in [true, false]:
			bar.follow(moment, is_keyboard, 1.0)
			await _frames(2)
			widest = maxf(widest, bar._text.size.x if bar.visible else 0.0)
	var seat_line: Control = _match._hud._player_panels[0]["root"]
	_check("it is clear of the line about who somebody is playing as",
			seat_line.get_global_rect().end.y <= bar.get_global_rect().position.y)
	_check("it never reaches the minimap (%d px)" % widest, widest > 300.0 and widest < 1380.0)
	game.settings.reminders = GameSettings.Reminders.OFF
	await _frames(15)
	_check("it can be turned off", not bar.visible)
	game.settings = GameSettings.load_saved()
	_finished += 1


## Reminders go once somebody has done what they say, and can be brought back.
func _check_learning() -> void:
	const SCRATCH := "user://hints_test.cfg"
	var known := HintProgress.new()
	known._path = SCRATCH
	var bar := ControlBar.new()
	root.add_child(bar)
	var seat := PlayerInput.new()
	var me := AIPlayer.new()
	seat.controlled = me
	var press := func(moment: ControlGuide.Moment, action: String, wins: bool) -> void:
		bar.follow(moment, true, 1.0, known)
		me.is_carrying = false
		for held: bool in [true, true, false]:
			seat._pressed[action] = held
			bar.watch(seat, known, true, 0.1)
		me.is_carrying = wins
		bar.watch(seat, known, true, 0.1)
		bar.follow(ControlGuide.Moment.NONE, true, 1.0, known)
	const M := ControlGuide.Moment
	for i in HintProgress.USES - 1:
		press.call(M.ON_BALL, "solo", false)
	bar.follow(M.ON_BALL, true, 1.0, known)
	_check("a reminder stays until it has been done a few times", "solo" in bar._text.get_parsed_text())
	press.call(M.ON_BALL, "solo", false)
	bar.follow(M.ON_BALL, true, 1.0, known)
	_check("then only that one goes", not "solo" in bar._text.get_parsed_text()
			and "hold for a goal" in bar._text.get_parsed_text())
	bar.follow(M.ON_BALL, false, 1.0, known)
	_check("but not for a controller", "solo" in bar._text.get_parsed_text())
	for i in 20:
		press.call(M.DEFENDING, "tackle", false)
	bar.follow(M.DEFENDING, true, 1.0, known)
	_check("missing tackles isn't knowing how", "white flash" in bar._text.get_parsed_text())
	for i in HintProgress.WINS:
		press.call(M.DEFENDING, "tackle", true)
	bar.follow(M.DEFENDING, true, 1.0, known)
	_check("winning them is", not "white flash" in bar._text.get_parsed_text())
	for i in HintProgress.TIMES_IGNORED:
		bar.follow(M.TEAM_BALL, true, 1.0, known)
		bar.follow(M.NONE, true, 1.0, known)
	bar.follow(M.TEAM_BALL, true, 1.0, known)
	_check("the line goes when nothing is left to say", not bar.visible)
	bar.follow(M.DEFENDING, true, 1.0)
	_check("and can always show everything", "white flash" in bar._text.get_parsed_text())
	known.save()
	_check("what is known is kept", HintProgress.load_saved(SCRATCH).is_known("{solo} hop / solo", true)
			and not HintProgress.load_saved(SCRATCH).is_known("{solo} hop / solo", false))
	known.forget()
	_check("until somebody asks for them again", not HintProgress.load_saved(SCRATCH).is_known("{solo} hop / solo", true))
	DirAccess.remove_absolute(SCRATCH)

	var game := root.get_node("GameManager")
	var own: GameSettings = game.settings
	game.settings = GameSettings.new()
	for i in HintProgress.USES:
		game.settings.hints.note_done("{solo} hop / solo", true)
	var page: Node = load("res://ui/controls_page/controls_page.tscn").instantiate()
	root.add_child(page)
	page.get_node("%RemindButton").pressed.emit()
	_check("the controls page brings them back", not game.settings.hints.is_known("{solo} hop / solo", true))
	game.settings = own
	for node: Node in [page, bar, seat, me]:
		node.free()
	_finished += 1


## One button hops and solos in turn, and all four steps are allowed.
func _check_carrying() -> void:
	var seat: PlayerInput = _match._slots[0]
	var me: AIPlayer = _match._team_a[9]
	me.global_position = Vector2.ZERO
	me.pick_up_ball()
	_match._assign(seat, me)
	var fouls := [0]
	me.foul_committed.connect(func(_at: Vector2, _team: int) -> void: fouls[0] += 1)
	var kinds := []
	for i in 4:
		me.steps_taken = 3.0
		await _press_solo()
		kinds.append("solo" if me._solo_slow > 0.0 else "hop")
		_check("press %d starts the steps again" % (i + 1), me.steps_taken < 1.0)
		me._solo_slow = 0.0
	_check("a hop and a solo in turn %s" % [kinds], kinds == ["hop", "solo", "hop", "solo"])
	await _check_time_to_kick(me)
	me.pick_up_ball()
	me.steps_taken = 4.6
	me._process_carry(0.0)
	_check("the fourth step isn't a foul", fouls[0] == 0 and me.is_carrying)
	await _press_solo()
	_check("and it isn't too late to hop", me.steps_taken < 1.0 and me.is_carrying)
	me.steps_taken = 5.0
	me._process_carry(0.0)
	_check("the fifth is", fouls[0] == 1 and not me.is_carrying)
	await _frames(2)
	_finished += 1


## Running flat out, there is time to look up and charge a kick without hopping first.
func _check_time_to_kick(me: AIPlayer) -> void:
	var run := AIPlayer.WALK_SPEED
	_check("jogging is free", AIPlayer.steps_covered(run * 0.5, 1.0, 9.0, -1.0) == 0.0)
	_check("so is just getting the ball", AIPlayer.steps_covered(run, 1.0, 0.2, -1.0) == 0.0)
	_check("so is charging a kick", AIPlayer.steps_covered(run, 1.0, 9.0, 0.6) == 0.0)
	_check("but not holding it when it is full", AIPlayer.steps_covered(run, 1.0, 9.0, 1.0) > 0.0)
	me.global_position = Vector2(-300.0, 0.0)
	me.pick_up_ball()
	for foe: AIPlayer in _match._team_b:
		foe.global_position.y = 560.0   # nobody to tackle them
	_send_key(KEY_D, true)
	await _frames(90)   # a second and a half to look up
	_check("a second and a half of running is within the steps (%.1f)" % me.steps_taken,
			me.is_carrying and me.steps_taken < 4.0)
	var before := me.steps_taken
	_send_key(KEY_SPACE, true)
	await _frames(int(KickPower.FULL_CHARGE_TIME * 60.0) - 6)
	_check("a long charge adds none", me.is_carrying and me.is_charging_kick() and me.steps_taken - before < 0.2)
	_send_key(KEY_SPACE, false)
	await _frames(3)
	_check("and the kick goes", not me.is_carrying)
	_send_key(KEY_D, false)
	await _frames(2)


func _press_solo() -> void:
	_send_key(KEY_C, true)
	await _frames(2)
	_send_key(KEY_C, false)
	await _frames(1)


func _check_unplugging() -> void:
	Input.joy_connection_changed.emit(5, false)
	_check("a controller nobody plays with doesn't matter", not paused)
	Input.joy_connection_changed.emit(3, false)
	_check("losing a player's controller stops the match", paused)
	_check("and says whose it is", "P2" in _match.get_node("%MatchMenu").get_node("%Note").text)
	_match.get_node("%MatchMenu").close()
	await _frames(2)
	_finished += 1


## Nobody runs through the advertising boards.
func _check_boards() -> void:
	var seat: PlayerInput = _match._slots[0]
	var runner: AIPlayer = seat.controlled
	runner.global_position = Vector2(300.0, PitchGeometry.HALF_WIDTH - 20.0)
	var furthest := 0.0
	_send_key(KEY_S, true)
	for i in 90:
		await _frames(1)
		if seat.controlled == runner:
			furthest = maxf(furthest, runner.global_position.y)
	_send_key(KEY_S, false)
	_check("a player can step over the line", furthest > PitchGeometry.HALF_WIDTH)
	_check("but not into the crowd (%.0f)" % furthest,
			furthest <= PitchGeometry.HALF_WIDTH + PitchGeometry.RUN_OFF)
	_finished += 1


func _send_key(keycode: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = keycode
	e.keycode = keycode
	e.pressed = pressed
	Input.parse_input_event(e)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	_failures += int(not passed)
