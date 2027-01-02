extends "res://tests/live_player_career_test_cli.gd"
## Checks a goalkeeper at another computer in a shared Player Career, with two copies of the game on this
## one: Ann shares it and Ben, who joins, is in goal. His messages take as long as between two homes, and
## he has to have the same chance of a save as he would at Ann's.
## Run: godot --headless --path . -s tests/live_keeper_test_cli.gd
## Leave out --fixed-fps, as for live_match_test_cli.gd. Exits with code 1 if any check fails anywhere.

const SHOTS := 10
const REACTION := 0.38   # seconds from seeing where a shot is going to pressing something


func _initialize() -> void:
	super()
	_save = "user://live_keeper_test.json"
	_notes = "user://live_keeper_test_"
	_port = 24701


# ── Ann, the host ─────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	_careers._set_career(PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster"))
	var career := _career()
	var form := _form("Ben", "Murphy")
	form.position = PlayerCareerFactory.POSITIONS.find("GK")
	_check("a goalkeeper can join", _careers.add_player(career.managed_club.id, form))
	_put_in_team(career)
	_game.open_career_hub()
	await _frames(3)
	_careers.start_sharing(_port)
	_leave_note("code", _careers.sharing_code())
	OS.set_environment(ROLE, "Ben")
	var guest := OS.create_process(OS.get_executable_path(), _guest_arguments())
	await _until(func() -> bool: return _careers.guest_count() == 1)
	current_scene.get_node("%Handover/%Take").pressed.emit()   # both were here when it opened
	await _until(func() -> bool: return career.managers[1].is_ready)
	current_scene.get_node("%HomePanel/%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	_slow_down()
	var scene := current_scene
	var ben: AIPlayer = scene._slots[1].controlled
	_check("Ben is in goal", ben != null and ben.is_keeper and ben.saves_by_hand() and ben.data == career.managers[1].player)
	scene._end_throw_in()

	_clear_the_way(scene, ben)
	_leave_note("move", "")
	await _until(func() -> bool: return _has_note("moved"))

	var saved := 0
	for i in SHOTS:
		saved += int(await _shoot_at(scene, ben, 1.0 if i % 3 != 1 else -1.0))
	_leave_note("shots-over", "")
	_check("seen as late as this (%.0f ms), as many are saved as at home (%d of %d)" % [scene._slots[1].lag * 1000.0,
			saved, SHOTS], saved >= SHOTS * 7 / 10)

	for p: AIPlayer in scene._all_players():
		p.frozen = false
	scene._award_kickout(ben.team)
	_check("the kickout is his", scene._sp_taker == ben)
	_leave_note("kickout", "")
	await _until(func() -> bool: return _has_note("crosshair"))
	var his := str_to_var(_read_note("crosshair")) as Vector2
	_check("his crosshair, moved with a stick, is where he sees it (%.1f px off)" % ben.crosshair.distance_to(his),
			ben.crosshair.distance_to(his) < 2.0 and ben.crosshair.distance_to(PlacedKick.start(ben.global_position, ben._goal_centre)) > 60.0)
	_leave_note("compared", "")
	_check("and he takes it", await _until(func() -> bool: return not ben.is_carrying))
	_leave_note("kicked", str(scene._ball.velocity.length()))
	await _until(func() -> bool: return _has_note("ben-done"))
	scene._leave()
	await _frames(3)
	_careers.stop_sharing()
	_check("the guest is done", await _until(func() -> bool: return not OS.is_process_running(guest)))
	_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_is_finished = true


func _put_in_team(career: Career) -> void:
	super(career)
	var squad := career.managed_club.squad
	var bens := squad.find(career.managers[1].player)
	var first := squad[0]
	squad[0] = squad[bens]
	squad[bens] = first


## Everybody stands still, well out of it, but Ben.
func _clear_the_way(scene: Node, ben: AIPlayer) -> void:
	for p: AIPlayer in scene._all_players():
		if p != ben:
			p.frozen = true
			p.global_position = Vector2(150.0 * ben._attack_dir.x + p.jersey * 12.0, 200.0 if p.team == 0 else -200.0)


## A low shot to one side of Ben, taken as an AI takes one. True if he keeps it out.
func _shoot_at(scene: Node, ben: AIPlayer, side: float) -> bool:
	var goal := -ben._goal_centre
	var saves := ben.stats.saves
	var foe: AIPlayer = ben.enemies[13]
	var from := goal + ben._attack_dir * 200.0
	_clear_the_way(scene, ben)
	scene._play_state = scene.Play.LIVE
	ben.get_up()
	ben.is_carrying = false
	ben._stun_timer = 0.0
	ben.global_position = Goalkeeping.guard_spot(from, goal.x)
	foe.global_position = from
	scene._give_ball_to(foe, from)
	var spot := goal + Vector2(0.0, 34.0 * side)
	foe._shot_rng.seed = 1
	for i in 60:   # he sees who has it, and lets go of the last one
		await physics_frame
	var charged := 0.0
	while charged < KickPower.charge_time(AIPlayer.AI_GOAL_POWER):
		foe.wind_up(charged)
		foe.facing = from.direction_to(spot)
		await physics_frame
		charged += 1.0 / 60.0
	foe.strike(spot)
	for step in 60:
		await physics_frame
		if ben.stats.saves > saves:
			break
		if scene._ball.global_position.x * signf(goal.x) > ben.global_position.x * signf(goal.x) + 8.0:
			scene._ball.shooter = null   # it would count, and there would be a replay
			break
	return ben.stats.saves > saves


# ── Ben ───────────────────────────────────────────────────────────────────────

func _be_ben() -> void:
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch"))
	_slow_down()
	var scene := current_scene
	var own: AIPlayer = scene._slots[1].controlled
	_check("he has the goalkeeper", own.is_keeper and own.data.display_name == "Ben Murphy")

	await _until(func() -> bool: return _has_note("move"))
	await create_timer(0.4).timeout
	var still := own.global_position
	_key(KEY_S, true)
	for i in 5:
		await physics_frame
	_check("who runs at once (%.1f px)" % (own.global_position.y - still.y), own.global_position.y - still.y > 2.0)
	await create_timer(0.4).timeout
	_key(KEY_S, false)
	_leave_note("moved", "")
	await _face_shots(scene, own)

	await _until(func() -> bool: return _has_note("kickout") and own.is_carrying and scene._play_state == scene.Play.SET_PIECE)
	await create_timer(0.3).timeout
	_stick(0.9)
	await create_timer(0.3).timeout
	_stick(0.0)
	await create_timer(0.6).timeout
	_leave_note("crosshair", var_to_str(own.crosshair))
	await _until(func() -> bool: return _has_note("compared"))
	_mouse(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.7).timeout
	var shown: float = scene.get_node("HUD")._power_bar.value / 100.0
	_check("the power bar shows his kick (%.2f)" % shown, scene.get_node("HUD")._power_bar.visible and shown > 0.4)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _until(func() -> bool: return _has_note("kicked"))


func _stick(up: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = -up
	Input.parse_input_event(event)


## Go the way of each shot, REACTION after seeing it.
func _face_shots(scene: Node, own: AIPlayer) -> void:
	var saw_at := -1
	var held := KEY_NONE
	var early := 0
	var jump := 0.0
	var last := own.global_position
	while not _has_note("shots-over"):
		await physics_frame
		if held != KEY_NONE:
			jump = maxf(jump, own.global_position.distance_to(last))
		last = own.global_position
		var place: Vector2 = scene._place_wanted(own)
		if not own.has_to_save():
			if saw_at != -1 and held != KEY_NONE and not own.is_down():
				_key(held, false)
				_key(KEY_F, false)
				held = KEY_NONE
			if held == KEY_NONE:
				saw_at = -1
			continue
		if saw_at == -1:
			saw_at = Time.get_ticks_msec()
			early += int(scene._ball.carrier != null)
			_check("the ring is shown", place.is_finite()) if early == 1 else null
			if early == 1:
				await _picture("live-keeper-ring")
		if held == KEY_NONE and place.is_finite() and Time.get_ticks_msec() - saw_at > REACTION * 1000.0:
			held = KEY_S if place.y > own.global_position.y else KEY_W
			_key(held, true)
			_key(KEY_F, true)
	_key(held, false)
	_key(KEY_F, false)
	_check("he sees the side before each shot is struck (%d of %d)" % [early, SHOTS], early >= SHOTS - 1)
	_check("and dives smoothly (at most %.1f px a step)" % jump, jump < 12.0)
