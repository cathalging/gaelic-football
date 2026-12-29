extends "res://tests/live_player_career_test_cli.gd"
## Checks coming back to a match that goes on, in a shared Player Career, with three copies of the game on
## this computer. Ben loses the connection to a match at Ann's and joins the career again. Then Ben runs one,
## which Cian leaves by the menu and goes back to, by way of Ann's.
## Run: godot --headless --path . -s tests/live_return_test_cli.gd
## Leave out --fixed-fps, as for live_match_test_cli.gd. Exits with code 1 if any check fails anywhere.


func _initialize() -> void:
	super()
	_save = "user://live_return_test.json"
	_notes = "user://live_return_test_"
	_port = 24703


# ── Ann, the host ─────────────────────────────────────────────────────────────

func _start_one(career: Career) -> void:
	var hub := current_scene
	hub.get_node("%Handover/%Take").pressed.emit()   # all three were here when it opened
	await _until(func() -> bool: return career.managers[1].is_ready and career.managers[2].is_ready)
	hub.get_node("%HomePanel/%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	scene._home_goals = 1
	scene._home_points = 4
	scene._hud.update_score(1, 4, 0, 0)
	_replace(scene, scene._squads[0], scene._team_a[3].data)
	_leave_note("lose-it", str(scene._team_a[3].data.id))
	_check("when Ben's connection goes, the computer takes over", await _until(func() -> bool: return scene._slots.size() == 1))
	_check("and the match goes on", not paused)
	_check("he joins again, and is asked back", await _until(func() -> bool: return _has_note("asked-back")))
	_check("into his own seat", await _until(func() -> bool: return scene._slots.size() == 2)
			and scene._slots[1].is_away and _own(scene, 1) == career.managers[1].player and scene._all_seats[1] == scene._slots[1])
	_check("which works", await _until(func() -> bool: return _has_note("ran-again")) and scene._slots[1].lag > 0.0)
	scene._half = 2
	scene._play_state = scene.Play.LIVE
	scene._on_half_over()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible and _has_note("read-it"))
	scene._leave()
	_check("the week moves on as ever", await _until(func() -> bool: return career.current_round == 2))
	_check("and he has the result", await _until(func() -> bool: return _has_note("ben-result")))


## Ben runs this one, and Ann sits it out.
func _sit_one_out(career: Career) -> void:
	_put_in_team(career)
	_careers._session.send_career(career, false)
	_leave_note("second", "")
	_careers.finish_turn()
	await _until(func() -> bool: return current_scene.get_node("%InvitePanel").visible)
	current_scene.get_node("%InvitePanel/%Close").pressed.emit()
	_check("the match is between the others, and ends the week", await _until(func() -> bool: return career.current_round == 3))
	_check("with nothing to go back to", not _careers._session.can_return(career.managers[2]))


func _play_with_dara(_career_: Career) -> void:
	pass


# ── Ben ───────────────────────────────────────────────────────────────────────

func _be_ben() -> void:
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch") and _has_note("lose-it"))
	_careers.stop_sharing()   # as when the network goes
	_game.start_player_career()
	await _frames(5)
	_careers.lobby_opened.connect(func(_lobby: SessionLobby) -> void: _careers.take_seat(1), CONNECT_ONE_SHOT)
	_careers.join_career(_address(), _read_note("code"))
	_check("the match he was in is offered again", await _until(func() -> bool: return _is_asked_back()))
	await _picture("live-return-asked")
	_leave_note("asked-back", "")
	current_scene.get_node("%InvitePanel/%Play").pressed.emit()
	await _until(func() -> bool: return _in("GuestMatch"))
	var scene := current_scene
	_check("he has his own player again", await _until(func() -> bool:
		return _own(scene, 1) != null and _own(scene, 1).display_name == "Ben Murphy"))
	_check("the score is right", await _until(func() -> bool: return scene.get_node("HUD")._home_label.text == "1-04"))
	_check("and who is on", scene._team_a[3].data.id == _read_note("lose-it").to_int())
	await _run_about(scene, 1)
	_leave_note("ran-again", "")
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	var asked := [false]
	_careers.invite_changed.connect(func() -> void: asked[0] = asked[0] or _careers.invite != null)
	scene._leave()
	await create_timer(0.7).timeout
	_check("nobody is asked back to one that is over", not asked[0])
	_leave_note("read-it", "")
	_check("the result counts for him", await _until(func() -> bool: return _career().current_round == 2))
	_leave_note("ben-result", "")

	await _until(func() -> bool: return _has_note("second") and _can_start(2))
	await _frames(3)
	current_scene.get_node("%HomePanel/%Play").pressed.emit()
	await _until(func() -> bool: return _in("MatchScene"))
	scene = current_scene
	_check("his computer runs the next", scene._live != null and scene._slots.size() == 2)
	_leave_note("cian-go", "")
	_check("Cian leaves it", await _until(func() -> bool: return scene._slots.size() == 1))
	_leave_note("cian-gone", "")
	_check("and comes back", await _until(func() -> bool: return scene._slots.size() == 2)
			and _own(scene, 1).display_name == "Cian Walsh")
	await _until(func() -> bool: return _has_note("cian-ran"))
	scene._half = 2
	scene._on_half_over()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(5)


# ── Cian ──────────────────────────────────────────────────────────────────────

func _be_cian() -> void:
	await _answer("%Close")
	await _until(func() -> bool: return _has_note("second") and _career().current_round == 2 \
			and current_scene.name == "PlayerHub" and not _careers.is_closing_round())
	_check("nobody who sat it out is asked back", _careers.invite == null)
	await _frames(3)
	_careers.finish_turn()
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch") and _has_note("cian-go"))
	current_scene._open_menu()
	await _until(func() -> bool: return current_scene.get_node("%MatchMenu").visible)
	current_scene._leave()
	_check("leaving by the menu, he can go back", await _until(func() -> bool: return _is_asked_back()))
	await _until(func() -> bool: return _has_note("cian-gone"))
	current_scene.get_node("%InvitePanel/%Play").pressed.emit()
	await _until(func() -> bool: return _in("GuestMatch"))
	var scene := current_scene
	_check("to his own player", await _until(func() -> bool:
		return _own(scene, 1) != null and _own(scene, 1).display_name == "Cian Walsh"))
	await _run_about(scene, 1)
	_leave_note("cian-ran", "")
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _until(func() -> bool: return _career().current_round == 3)


func _is_asked_back() -> bool:
	return current_scene != null and current_scene.name == "PlayerHub" and current_scene.get_node("%InvitePanel").visible \
			and _careers.invite.kind == MatchInvite.Kind.STILL_ON


func _run_about(scene: Node, seat: int) -> void:
	_key(KEY_S, true)
	var from: Vector2 = scene._slots[seat].controlled.global_position
	_check("and can run", await _until(func() -> bool: return scene._slots[seat].controlled.global_position.y > from.y + 50.0))
	_key(KEY_S, false)
