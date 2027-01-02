extends "res://tests/sharing_test_cli.gd"
## Checks a match played live from two computers, with two copies of the game on this one. The guest
## joins and plays through the real screens, over a connection made slow, uneven and lossy.
## Run: godot --headless --path . -s tests/live_match_test_cli.gd
## Leave out --fixed-fps: the two copies have to keep the same time. Exits with code 1 if any check
## fails on either side. Give it `-- <folder>`, without --headless, to save pictures there.

const DELAY := 0.04      # seconds each way
const JITTER := 0.02     # … and up to this much more
const LOSS := 0.03       # share of the packets that may get lost which are


func _initialize() -> void:
	_notes = "user://live_match_test_"
	_port = 24697
	_mode = 0
	_patience = 12_000
	super()


func _guest_arguments() -> PackedStringArray:
	var out := super()
	return out.slice(out.find("--path"))   # in real time


## Make this side's messages take as long as they would between two homes.
func _slow_down() -> void:
	var line: MatchLine = _game.match_line
	for sender: String in ["_send", "_send_fast"]:
		var send: Callable = line.get(sender)
		var order := [0]   # when the last one got there: they stay in order
		var tree := self
		line.set(sender, func(peer: int, a: Variant, b: Variant = null) -> void:
			if sender == "_send_fast" and randf() < LOSS:
				return
			var now := Time.get_ticks_msec()
			order[0] = maxi(order[0], now + int((DELAY + randf() * JITTER) * 1000.0))
			await tree.create_timer((order[0] - now) / 1000.0).timeout
			if not send.is_valid():
				return   # they left meanwhile
			if b == null:
				send.call(peer, a)
			else:
				send.call(peer, a, b)
			line.flush())


# ── The host ──────────────────────────────────────────────────────────────────

func _be_host() -> void:
	_game.open_live_setup()
	await _frames(3)
	var page := current_scene
	page.get_node("%Name").text = "Ann"
	var session: LiveSession = _game.new_live_session()
	_check("somebody can host", session.host("Ann", _port) == OK and session.code.length() == 6)
	page._follow_session()
	page._refresh()
	_check("the page says how to join", session.code in page.get_node("%Invite").text)
	await _picture("live-hosting")
	_leave_note("code", session.code)
	var guest := OS.create_process(OS.get_executable_path(), _guest_arguments())
	_check("a friend joins, on the other team", await _until(func() -> bool:
		return session.people.size() == 2 and session.people[1].called == "Ben" and session.people[1].team == 1))
	_leave_note("swap", "")
	_check("they can change team", await _until(func() -> bool: return session.people[1].team == 0))
	_check("and back", await _until(func() -> bool: return session.people[1].team == 1))
	await _picture("live-lobby")

	page.get_node("%Start").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene")
	_slow_down()
	var scene := current_scene
	_check("the match waits for them", paused)
	_check("and then starts", await _until(func() -> bool: return not paused))
	var ben: FrameInput = scene._slots[1]
	_check("with a seat for each", scene._slots.size() == 2 and ben.is_away and ben.label == "Ben"
			and scene._slots[0].label == "Ann" and ben.controlled.team == 1)

	# Once the throw-in is won, Ben runs one way for a while, on open grass.
	await _until(func() -> bool: return not scene._throwing_in)
	await _frames(20)
	var from: Vector2 = ben.controlled.global_position
	_leave_note("run", "")
	_check("what they press moves their player", await _until(func() -> bool:
		return ben.controlled.global_position.y - from.y > 60.0 and ben.move_vector().y > 0.9))
	_check("and is known to be late (%.0f ms)" % (ben.lag * 1000.0), ben.lag > DELAY)
	await _until(func() -> bool: return _has_note("ran"))

	# He is given the ball, holds a shot and lets it go.
	var shooter: AIPlayer = ben.controlled
	_give_ball(scene, shooter)
	shooter.global_position = Vector2(shooter._goal_centre.x - signf(shooter._goal_centre.x) * 450.0, 300.0)   # in range
	_leave_note("shoot", "")
	_check("they can kick", await _until(func() -> bool: return scene._ball.shooter == shooter))
	_leave_note("shot-power", str(scene._ball.velocity.length()))

	# Ann has a penalty, with Ben in goal, who sees it from behind her.
	await _until(func() -> bool: return scene._play_state == scene.Play.LIVE)
	scene._award_set_piece("Penalty!", scene._penalty_spot(0), scene._team_a[13])
	var keeper: AIPlayer = scene._team_b[0]
	_check("they go in goal for a penalty", ben.controlled == keeper and keeper.keeps_line)
	_leave_note("penalty", "")
	_check("and dive to the side that is right for them", await _until(func() -> bool: return keeper.is_diving())
			and keeper.velocity.y > 0.0)
	_check("having seen it from behind the kicker", await _until(func() -> bool: return _has_note("penalty-seen")))
	scene._play_state = scene.Play.LIVE
	scene._end_penalty()

	# Ann scores, and it is seen at both ends.
	await _until(func() -> bool: return scene._play_state == scene.Play.LIVE)
	scene._ball.shooter = scene._team_a[13]
	scene._ball.is_two = true
	scene._score_for_home(false)
	_check("the guest sees the score", await _until(func() -> bool: return _has_note("scored")))

	_check("the guest's team presses as they asked, and the host isn't told", scene._squads[1].quick == QuickTactics.Kind.PRESS
			and scene._squads[0].quick == QuickTactics.Kind.NONE and scene._hud._player_panels[1]["quick"].text == "")
	_check("the guest can stop the match", await _until(func() -> bool:
		return paused and scene.get_node("HUD")._status_label.text == "Paused by Ben"))
	_check("and start it again", await _until(func() -> bool: return not paused))
	await create_timer(0.5).timeout
	scene._open_menu()
	await _until(func() -> bool: return _has_note("both-paused"))
	scene.get_node("%MatchMenu").close()
	await _frames(20)
	_check("it stays stopped while either has the menu open", paused)
	_leave_note("host-closed", "")
	_check("until both are done", await _until(func() -> bool: return not paused))

	scene._half = 1
	scene._play_state = scene.Play.LIVE   # the only time a half can end
	scene._on_half_over()
	_check("the guest can cut half time short", await _until(func() -> bool:
		return scene._half == 2 and not scene._halftime_pause))
	_check("by a press (after %.1f s)" % scene._break_age, scene._break_age < scene.HALF_TIME_LENGTH - 2.0)
	await _until(func() -> bool: return _has_note("second-half"))
	await _until(func() -> bool: return scene._play_state == scene.Play.LIVE and not scene._throwing_in)
	scene._ball.shooter = scene._team_a[13]
	scene._score_for_home(true)
	_check("the guest can skip a replay", await _until(func() -> bool:
		return scene._play_state == scene.Play.SET_PIECE and scene._goal_age < 6.0))
	await _until(func() -> bool: return _has_note("goal"))
	scene._play_state = scene.Play.LIVE
	scene._on_half_over()
	_check("they both get to full time", await _until(func() -> bool: return _has_note("full-time")))
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(3)
	page = current_scene
	_check("and back to the lobby, still together", page.name == "LiveSetup" and page.get_node("%Lobby").visible
			and session.people.size() == 2)
	await _until(func() -> bool: return _has_note("in-lobby"))

	# Another match, which Ben walks out of.
	page.get_node("%Start").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	scene = current_scene
	scene._wait_for_parade(MatchOccasion.new())
	_check("a parade is seen at both ends", await _until(func() -> bool: return _has_note("parade")))
	scene._break_left = 0.6
	await _until(func() -> bool: return not scene._halftime_pause)
	scene._squads[0].book(12, Referee.Card.RED, scene._recorder)
	scene._award_free(1, Vector2.ZERO)
	_check("a player sent off is gone at both ends", scene._team_a.size() == 14
			and await _until(func() -> bool: return _has_note("sent-off")))
	_leave_note("leave", "")
	_check("when they leave, the computer takes over", await _until(func() -> bool: return scene._slots.size() == 1))
	await _frames(30)
	_check("and the match goes on", not paused and _game.live_session.people.size() == 1)
	scene._hud.update_score(2, 3, 0, 1)
	_leave_note("come-back", "")
	_check("and joining again puts them back in it", await _until(func() -> bool: return scene._slots.size() == 2)
			and scene._slots[1].label == "Ben" and scene._slots[1].team == 1 and session.people.size() == 2)
	_check("where they can play", await _until(func() -> bool: return _has_note("back-in-it")))
	scene._leave()
	await _frames(3)
	_check("the friend comes back", await _until(func() -> bool: return session.people.size() == 2))
	current_scene.get_node("%Start").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	_game.quit_live_match()
	_check("the guest is told when the host goes", await _until(func() -> bool: return not OS.is_process_running(guest)))
	_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_is_finished = true


func _give_ball(scene: Node, to: AIPlayer) -> void:
	scene._give_ball_to(to, to.global_position)
	to._tackle_immunity = 5.0
	for t in scene._team_a:
		t._tackle_cd = 5.0


# ── The guest ─────────────────────────────────────────────────────────────────

func _be_guest() -> void:
	var settings: GameSettings = _game.settings
	var typed := [settings.friend_address, settings.manager_name]
	await _play_as_guest()
	settings.friend_address = typed[0]
	settings.manager_name = typed[1]
	settings.save()


## A guest's match with somebody from the home team sent off.
func _is_short(scene: Node) -> bool:
	var gone: AIPlayer = scene._everyone[0][12]
	return scene.get_node("HUD")._absent.size() == 1 and absf(gone.global_position.y) > 1000.0


func _join(code: String) -> void:
	current_scene.get_node("%Name").text = "Ben"
	current_scene.get_node("%Address").text = _address()
	current_scene.get_node("%Code").text = code
	current_scene.get_node("%Join").pressed.emit()


func _play_as_guest() -> void:
	_check_packets()
	_game.open_live_setup()
	await _frames(3)
	_join("WRONG1")
	_check("a wrong code is refused", await _until(func() -> bool:
		return current_scene.get_node("%Status").text == "That is not the host's code."))
	_join(_read_note("code").to_lower())
	_check("the right one opens the lobby", await _until(func() -> bool:
		return current_scene.get_node("%Lobby").visible))
	_check("where only the host can start", not current_scene.get_node("%Start").visible)
	await _until(func() -> bool: return _has_note("swap"))
	current_scene.get_node("%Switch").pressed.emit()
	await _until(func() -> bool: return _game.live_session.people[1].team == 0)
	await create_timer(0.2).timeout
	current_scene.get_node("%Switch").pressed.emit()

	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch")
	_slow_down()
	var scene := current_scene
	_check("the match arrives", await _until(func() -> bool: return scene._newest_step > 30))
	_check("with this computer's own seat", scene._seat_number == 1 and scene._slots[1].controlled != null
			and scene._slots[1].controlled.team == 1)
	await _picture("live-guest")

	# Run. The player goes at once, though the host hears of it a tenth of a second later.
	await _until(func() -> bool: return _has_note("run"))
	var own: AIPlayer = scene._slots[1].controlled
	var still := own.global_position
	_key(KEY_S, true)
	for i in 5:
		await physics_frame
	_check("their own player runs at once (%.1f px)" % (own.global_position.y - still.y),
			own.global_position.y - still.y > 2.0)
	var worst_slip := 0.0
	var worst_step := 0.0
	var backwards := 0
	var last := own.global_position
	for i in 60:
		await physics_frame
		if scene._own != own:
			break
		worst_slip = maxf(worst_slip, scene._slip.length())
		worst_step = maxf(worst_step, own.global_position.distance_to(last))
		backwards += int(own.global_position.y < last.y - 0.1)
		last = own.global_position
	_check("smoothly (at most %.1f px a step, guess off by %.1f)" % [worst_step, worst_slip],
			worst_step < 8.0 and backwards == 0 and worst_slip < 12.0)
	_key(KEY_S, false)
	_check("the rest is a little behind (%.1f steps)" % (scene._newest_step - scene._shown),
			scene._newest_step - scene._shown < 12.0)
	_leave_note("ran", "")

	await _until(func() -> bool: 
		own = scene._slots[1].controlled
		return _has_note("shoot") and own != null and own.is_carrying)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await create_timer(0.6).timeout
	var shown_power: float = scene.get_node("HUD")._power_bar.value / 100.0
	_check("the power bar follows the button (%.2f)" % shown_power, scene.get_node("HUD")._power_bar.visible)
	await _picture("live-guest-shot")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _until(func() -> bool: return _has_note("shot-power"))
	var speed: float = BallPhysics.shot(Vector2.RIGHT, shown_power, false)["velocity"].length()
	_check("and is what the kick gets", absf(speed - _read_note("shot-power").to_float()) < speed * 0.12)

	await _until(func() -> bool: return _has_note("penalty"))
	_check("a penalty is seen from behind the kicker", await _until(func() -> bool:
		var on: AIPlayer = scene._slots[1].controlled
		return scene._penalty_view.is_open and scene._device.head_on == scene._penalty_view and on != null and on.is_keeper))
	await _picture("live-guest-penalty")
	_key(KEY_D, true)
	await _frames(12)
	_key(KEY_F, true)
	await _frames(12)
	_key(KEY_F, false)
	_key(KEY_D, false)
	_leave_note("penalty-seen", "")
	_check("and the usual view comes back", await _until(func() -> bool:
		return not scene._penalty_view.is_open and scene._device.head_on == null))

	_key(KEY_2, true)
	await _frames(3)
	_key(KEY_2, false)
	_check("they can have their team press, and see that it does", await _until(func() -> bool:
		return scene._hud._player_panels[1]["quick"].text == "Press"))
	_check("a score is seen", await _until(func() -> bool:
		return scene.get_node("HUD")._home_label.text == "0-02"))
	_leave_note("scored", "")
	await _until(func() -> bool: return not paused)
	await _press_pause()
	_check("the menu opens", await _until(func() -> bool:
		return paused and scene.get_node("%MatchMenu").visible))
	await _picture("live-guest-menu")
	scene.get_node("%MatchMenu").close()
	_check("and closes", await _until(func() -> bool: return not paused))
	await _until(func() -> bool: return paused)
	_check("they see who stopped the match", scene.get_node("HUD")._status_label.text == "Paused by Ann"
			and not scene.get_node("%MatchMenu").visible)
	await _press_pause()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	_leave_note("both-paused", "")
	await _until(func() -> bool: return _has_note("host-closed"))
	scene.get_node("%MatchMenu").close()
	var board: CanvasLayer = scene.get_node("%BreakBoard")
	_check("half time is seen, with everyone walking off", await _until(func() -> bool:
		return board.visible and board.get_node("%Title").text == "Half time")
			and board.get_node("%HomeScore").text == "0-02" and board.get_node("%Details").visible
			and scene._ceremony.get_child_count() == 30 and not own.visible)
	await create_timer(1.5).timeout
	await _picture("live-guest-half-time")
	_mouse(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.1).timeout
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check("then the second half", await _until(func() -> bool: return not board.visible) and own.visible)
	_leave_note("second-half", "")
	var hud: HUD = scene.get_node("HUD")
	_check("a goal is seen, with celebrations", await _until(func() -> bool:
		return hud._goal_banner.is_open and scene._ceremony.get_child_count() == 30) and not own.visible)
	_check("and what is said of it (%s)" % hud.commentary.shown(), hud.commentary.shown() != "")
	_check("then the replay, close up", await _until(func() -> bool:
		return hud._replay_bars.visible and scene._camera.zoom.x >= PlayView.REPLAY_WIDEST - 0.01)
			and scene._ceremony.get_child_count() == 0 and own.visible and not hud._goal_banner.is_open)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.1).timeout
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check("and play goes on", await _until(func() -> bool: return not hud._replay_bars.visible))
	_leave_note("goal", "")
	_check("the winners are seen celebrating", await _until(func() -> bool:
		return board.visible and board.get_node("%Title").text == "Full time") and scene._ceremony._winner == 0)
	_check("full time comes with the report", await _until(func() -> bool:
		return scene.get_node("%MatchMenu").visible and scene._full_time and not scene._end_report.players.is_empty()))
	await _picture("live-guest-full-time")
	_leave_note("full-time", "")
	scene._leave()
	await _frames(3)
	_check("then the lobby again", current_scene.name == "LiveSetup" and current_scene.get_node("%Lobby").visible)
	_leave_note("in-lobby", "")

	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch")
	await _until(func() -> bool: return current_scene.get_node("%BreakBoard").visible \
			and current_scene._ceremony.get_child_count() > 40)
	_leave_note("parade", "")
	_check("they see a player go off, and the scoreboard say so", await _until(func() -> bool:
		return _is_short(current_scene)))
	_leave_note("sent-off", "")
	await _until(func() -> bool: return _has_note("leave"))
	_check("and play goes on after it", await _until(func() -> bool:
		return current_scene._ceremony.get_child_count() == 0 and current_scene._slots[1].controlled.visible))
	current_scene._leave()
	await _frames(3)
	_check("leaving goes to the menu", _game.live_session == null and current_scene.name == "MainMenu")
	_game.open_live_setup()
	await _until(func() -> bool: return _has_note("come-back"))
	_check("the code is remembered", current_scene.get_node("%Code").text == _read_note("code").to_lower())
	_join(_read_note("code"))
	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch")
	_check("the match is there again, with the score", await _until(func() -> bool:
		return current_scene._newest_step > 30 and current_scene.get_node("HUD")._home_label.text == "2-03"))
	_check("and still a player short", await _until(func() -> bool: return _is_short(current_scene)))
	own = current_scene._slots[1].controlled
	still = own.global_position
	_key(KEY_S, true)
	_check("and their own player", await _until(func() -> bool: return own.global_position.y > still.y + 40.0))
	_key(KEY_S, false)
	var left := current_scene.get_instance_id()
	_leave_note("back-in-it", "")
	# The lobby in between can be gone before it is looked at, when the host starts again at once.
	await _until(func() -> bool: return (current_scene != null and current_scene.name == "GuestMatch"
			and current_scene.get_instance_id() != left))
	_check("they are told why it ended", await _until(func() -> bool:
		return current_scene != null and current_scene.name == "LiveSetup" \
				and "Lost the connection" in current_scene.get_node("%Status").text))
	_is_finished = true


## Anything at all can come over the network.
func _check_packets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shot := MatchSnapshot.new()
	for i in MatchSnapshot.PLAYERS:
		shot.positions.append(Vector2(i * 20.0 - 300.0, i))
		shot.facings.append(1.0)
		shot.poses.append(i)
		shot.marks.append(MatchSnapshot.Mark.DOWN)
	shot.seats = [MatchSnapshot.Seat.new(), MatchSnapshot.Seat.new()]
	shot.seats[1].place = Vector2(10.0, -20.0)
	shot.seats[1].runner = 12
	shot.seats[1].run_to = Vector2(300.0, 40.0)
	var bytes := shot.to_bytes()
	var back := MatchSnapshot.from_bytes(bytes)
	_check("a snapshot survives the trip (%d bytes)" % bytes.size(), back != null
			and back.to_bytes() == bytes and back.seats[1].place == Vector2(10.0, -20.0)
			and back.seats[1].runner == 12 and back.seats[1].run_to == Vector2(300.0, 40.0) and back.seats[0].runner == MatchSnapshot.NOBODY)
	_check("and fits in one piece", bytes.size() < CareerLink.FAST_LIMIT)
	for i in 300:
		var junk := PackedByteArray()
		junk.resize(rng.randi_range(0, 60) if i % 2 == 0 else bytes.size())
		for j in junk.size():
			junk[j] = rng.randi() & 255

		MatchSnapshot.from_bytes(junk)
		InputFrame.read_all(junk)


# ── Pressing ──────────────────────────────────────────────────────────────────

func _key(code: Key, on: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = on
	Input.parse_input_event(event)


func _mouse(button: MouseButton, on: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = on
	Input.parse_input_event(event)


func _press_pause() -> void:
	_key(KEY_ESCAPE, true)
	await _frames(3)
	_key(KEY_ESCAPE, false)
