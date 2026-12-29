extends "res://tests/live_career_test_cli.gd"
## Checks matches played live between the people of a shared Player Career, with three copies of the
## game on this computer. Ann shares it, Ben and Cian join, and all have a player at one club. Ann
## starts a match first, then Ben starts one that she sits out, and last Ann has Dara beside her.
## Run: godot --headless --path . -s tests/live_player_career_test_cli.gd
## Leave out --fixed-fps, as for live_match_test_cli.gd. Exits with code 1 if any check fails anywhere.


func _initialize() -> void:
	super()
	_save = "user://live_player_career_test.json"
	_notes = "user://live_player_career_test_"
	_port = 24697
	_mode = 2


# ── Ann, the host ─────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	_careers._set_career(PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster"))
	var career := _career()
	var club := career.managed_club
	for who: Array in [["Ben", "Murphy"], ["Cian", "Walsh"]]:
		_check("%s can join" % who[0], _careers.add_player(club.id, _form(who[0], who[1])))
	_put_in_team(career)
	_game.open_career_hub()
	await _frames(3)
	_careers.start_sharing(_port)
	_leave_note("code", _careers.sharing_code())
	var guests: Array[int] = []
	for who: String in ["Ben", "Cian"]:
		OS.set_environment(ROLE, who)
		guests.append(OS.create_process(OS.get_executable_path(), _guest_arguments()))
	await _until(func() -> bool: return _careers.guest_count() == 2)

	await _start_one(career)
	await _sit_one_out(career)
	await _play_with_dara(career)
	await _until(func() -> bool: return _has_note("ben-done") and _has_note("cian-done"))
	_careers.stop_sharing()
	for guest in guests:
		_check("a guest is done", await _until(func() -> bool: return not OS.is_process_running(guest)))
		_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_is_finished = true


## Ann starts the match. Ben plays, and Cian sits it out.
func _start_one(career: Career) -> void:
	var hub := current_scene
	var home: Node = hub.get_node("%HomePanel")
	var invite: Control = hub.get_node("%InvitePanel")
	hub.get_node("%Handover/%Take").pressed.emit()   # all three were here when it opened
	await _until(func() -> bool: return career.managers[1].is_ready and career.managers[2].is_ready)
	_check("the last to finish can start it", home.get_node("%Play").visible)
	home.get_node("%Play").pressed.emit()
	_check("Ann waits for the others", invite.visible and invite.get_node("%Start").visible)
	await _picture("live-player-waiting")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	_check("Ann and Ben each have their player", scene._slots.size() == 2 and _own(scene, 0) == career.managers[0].player
			and _own(scene, 1) == career.managers[1].player and scene._slots[1].is_away and not scene._slots[0].is_away)
	_check("the camera is close to hers", is_equal_approx(scene._camera.usual_zoom(), scene.OWN_PLAYER_ZOOM) and scene._place_guides.size() == 1)
	var bens: AIPlayer = scene._slots[1].controlled
	var mate: AIPlayer = _mate(scene, bens)
	var called := [false]
	_leave_note("call", "")
	_check("Ben can call for the ball", await _until(func() -> bool:
		if not mate.is_carrying:
			_give_ball(scene, mate)
		called[0] = called[0] or bens.calling > 0.0
		return called[0]))
	_leave_note("called", "")
	bens.stats.points += 9
	bens.stats.assists += 9
	bens.stats.passes_completed += 20
	bens.stats.catches += 9
	await create_timer(0.7).timeout
	bens.stats.points -= 9

	# Ben goes off, then Ann too.
	var squad: MatchSquad = scene._squads[bens.team]
	_replace(scene, squad, career.managers[1].player)
	_check("with Ben off, the match goes on at its own speed", scene._slots[1].controlled == null and not scene._watched)
	_leave_note("ben-off", "")
	await _until(func() -> bool: return _has_note("seen-off"))
	_replace(scene, squad, career.managers[0].player)
	_check("with both off, it can be speeded up", scene._watched and scene.get_node("%WatchBar").visible)
	_check("by Ben too", await _until(func() -> bool: return Engine.time_scale == 4.0))
	scene._home_points = 4
	scene._half = 2
	scene._on_half_over()
	var f: FixtureData = _careers._playing
	_check("the result is kept", f.played and f.result["home_score"]["points"] == 4 and not _careers._meetings.is_any_on())
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	_check("and the week moves on", await _until(func() -> bool: return career.current_round == 2))


## Ben starts the next one. Ann sits it out, and Cian first doesn't answer, and then plays.
func _sit_one_out(career: Career) -> void:
	_put_in_team(career)
	_careers._session.send_career(career, false)
	_leave_note("second", "")
	_careers.finish_turn()
	for time in 2:
		await _until(func() -> bool: return current_scene.get_node("%InvitePanel").visible)
		_check("Ann is asked", "Ben Murphy is starting" in current_scene.get_node("%InvitePanel/%Heading").text)
		if time == 0:
			await _picture("live-player-asked")
		current_scene.get_node("%InvitePanel/%Close").pressed.emit()
		if time == 0:
			_check("Ben starts it alone", await _until(func() -> bool: return _careers._meetings.is_any_on()))
			_check("and gives it up, which the host hears", await _until(func() -> bool: return not _careers._meetings.is_any_on()))
	_check("the match is between the others", await _until(func() -> bool: return _careers._meetings.is_any_on())
			and _careers._line == null and current_scene.name == "PlayerHub")
	_check("its result ends the week", await _until(func() -> bool: return career.current_round == 3))
	var f := LeagueRules.club_fixture(career, career.managed_club, 2)
	_check("with their score", f.result["home_score"]["goals"] == 2)


## Dara plays at Ann's computer. Ben asks both of them.
func _play_with_dara(career: Career) -> void:
	_check("Dara joins Ann", _careers.add_player(career.managed_club.id, _form("Dara", "Burke")))
	_put_in_team(career)
	for seat in [0, 2, 3]:
		career.managers[seat].is_ready = true
	_careers._session.send_career(career, false)
	_leave_note("third", "")
	await _until(func() -> bool: return current_scene.get_node("%InvitePanel").visible)
	var hub := current_scene
	_check("they are asked together", "Ann Kelly and Dara Burke" in hub.get_node("%InvitePanel/%Detail").text)
	hub.get_node("%InvitePanel/%Play").pressed.emit()
	var seats: Control = hub.get_node("%MatchSeats")
	_check("then what each plays with", seats.visible and not hub.get_node("%InvitePanel").visible)
	seats._cancel()
	_check("they can go back", hub.get_node("%InvitePanel").visible and not seats.visible)
	hub.get_node("%InvitePanel/%Play").pressed.emit()
	seats._take(true, 0)
	seats._take(false, 0)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	var away: Array = scene._slots.map(func(s: PlayerInput) -> bool: return s.is_away)
	_check("four play, two of them here", away.count(true) == 2 and away.count(false) == 2)
	_check("each as themselves", range(4).all(func(i: int) -> bool: return scene._slots.any(func(s: PlayerInput) -> bool:
		return s.controlled != null and s.controlled.data == career.managers[i].player)))
	_check("with the camera on those two", is_equal_approx(scene._camera.usual_zoom(), scene.OWN_PLAYERS_ZOOM) and scene._place_guides.size() == 2)
	await _until(func() -> bool: return _has_note("cian-four"))
	scene._wait_for_parade(MatchOccasion.new())   # as before a final
	await _until(func() -> bool: return scene._parade_note == "")
	scene._break_left = 0.6
	_check("after a parade, each is told about their own player", await _until(func() -> bool: return _has_note("cian-told"))
			and "Kelly" in scene.get_node("HUD")._event_label.text)
	_leave_note("four", "")
	_check("when Ben leaves, the others stay", await _until(func() -> bool: return scene._slots.size() == 3))
	await _frames(5)
	_leave_note("ben-gone", "")
	_check("and Cian still has his own", await _until(func() -> bool: return _has_note("cian-seen")))
	scene._leave()
	await _frames(3)
	_check("left early, it doesn't count", not _careers.managed_fixture().played and not _careers._meetings.is_any_on())


func _target_text(scene: Node, seat: int) -> String:
	return (scene.get_node("HUD")._player_panels[seat]["target"] as Label).text


func _own(scene: Node, seat: int) -> PlayerData:
	return scene._slots[seat].controlled.data if scene._slots[seat].controlled != null else null


## Somebody from the same team who has no person.
func _mate(scene: Node, of: AIPlayer) -> AIPlayer:
	var team: Array = scene._team_a if of.team == 0 else scene._team_b
	return team.filter(func(t: AIPlayer) -> bool: return not t.is_keeper and not t.is_human_controlled)[0]


func _replace(scene: Node, squad: MatchSquad, off: PlayerData) -> void:
	squad.has_assistant = false
	var numbers: Array[int] = [off.id, squad.bench[0].id]
	scene.give_order(squad.team, MatchSquad.SUBSTITUTE, numbers)
	scene._make_changes()


func _form(first: String, surname: String) -> PlayerForm:
	var form := PlayerForm.new()
	form.first_name = first
	form.surname = surname
	form.nationality = "Ireland"
	form.province = "Ulster"
	form.kind = 1
	return form


## Beginners seldom make the team, so make sure of it.
func _put_in_team(career: Career) -> void:
	for i in career.managers.size():
		var m := career.managers[i]
		m.player.injury_weeks = 0
		var place := m.club.squad.find(m.player)
		var other: PlayerData = m.club.squad[10 + i]
		m.club.squad[10 + i] = m.player
		m.club.squad[place] = other


# ── Ben and Cian ──────────────────────────────────────────────────────────────

func _play_as_guest() -> void:
	var is_ben := OS.get_environment(ROLE) == "Ben"
	_game.start_player_career()
	await _frames(3)
	_careers.lobby_opened.connect(func(_lobby: SessionLobby) -> void: _careers.take_seat(1 if is_ben else 2), CONNECT_ONE_SHOT)
	_careers.join_career(_address(), _read_note("code"))
	await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub")
	await _frames(3)
	_careers.finish_turn()
	if is_ben:
		await _be_ben()
	else:
		await _be_cian()
	_leave_note("ben-done" if is_ben else "cian-done", "")
	await _until(func() -> bool: return _career() == null)
	_is_finished = true


func _be_ben() -> void:
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch"))
	var scene := current_scene
	_check("Ben has his own player", _own(scene, 1).display_name == "Ben Murphy" and scene._seat_number == 1)
	_check("and the camera is close to him", is_equal_approx(scene._camera.usual_zoom(), scene.OWN_PLAYER_ZOOM) and scene._place_guides.size() == 1)
	await _picture("live-player-guest")
	var asked := scene._slots[1] as PlayerInput
	_check("his target is on show", asked.target != MatchTargets.Kind.NONE and asked.target_amount > 0
			and "so far" in _target_text(scene, 1))
	_key(KEY_S, true)
	var from: Vector2 = asked.controlled.global_position
	_check("he runs", await _until(func() -> bool: return scene._slots[1].controlled.global_position.y > from.y + 50.0))
	_key(KEY_S, false)
	await _until(func() -> bool: return _has_note("call"))
	var is_called := false
	while not _has_note("called") or (not is_called and scene._slots[1].controlled != null and not _has_note("ben-off")):
		_mouse(MOUSE_BUTTON_LEFT, true)
		await _frames(4)
		_mouse(MOUSE_BUTTON_LEFT, false)
		await _frames(4)
		is_called = is_called or (scene._slots[1].controlled != null and scene._slots[1].controlled.calling > 0.0)
	_check("he sees himself call", is_called)
	_check("and how far he has got", await _until(func() -> bool: return "done" in _target_text(scene, 1)))
	await _until(func() -> bool: return _has_note("ben-off"))
	_check("taken off, he watches", await _until(func() -> bool: return scene._slots[1].controlled == null)
			and is_equal_approx(scene._camera.usual_zoom(), scene._usual_zoom) and not scene.get_node("%WatchBar").visible)
	_leave_note("seen-off", "")
	_check("and has the speed controls once Ann is off", await _until(func() -> bool: return scene.get_node("%WatchBar").visible))
	scene.get_node("%WatchBar").speed_chosen.emit(4)
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()

	# Ben starts one himself: alone, and then with Cian.
	await _until(func() -> bool: return _has_note("second") and _can_start(2))
	await _frames(3)
	for time in 2:
		current_scene.get_node("%HomePanel/%Play").pressed.emit()
		_check("Ben waits", _careers.invite != null and _careers.invite.kind == MatchInvite.Kind.WAITING)
		if time == 0:
			await _until(func() -> bool: return _has_note("cian-asked"))
			await create_timer(0.5).timeout
			current_scene.get_node("%InvitePanel/%Start").pressed.emit()
		await _until(func() -> bool: return _in("MatchScene"))
		scene = current_scene
		_check("it runs at his computer", scene._live != null and scene._slots.size() == 1 + time)
		if time == 0:
			scene._leave()
			await _frames(5)
			_leave_note("again", "")
			await _until(func() -> bool: return _has_note("cian-put-away"))
	_check("Cian's player is Cian's", _own(scene, 1).display_name == "Cian Walsh")
	await _until(func() -> bool: return _has_note("cian-ran"))
	scene._home_goals = 2
	scene._half = 2
	scene._on_half_over()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()

	await _until(func() -> bool: return _has_note("third") and _can_start(3) and _career().managers.size() == 4)
	await _frames(3)
	current_scene.get_node("%HomePanel/%Play").pressed.emit()
	await _until(func() -> bool: return _in("GuestMatch"))
	scene = current_scene
	await _until(func() -> bool: return _has_note("four") and _has_note("cian-four"))
	scene._open_menu()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(5)
	_check("Ben is back in the career", current_scene.name == "PlayerHub")


func _be_cian() -> void:
	await _answer("%Close")
	await _until(func() -> bool: return _has_note("second") and _career().current_round == 2 \
			and current_scene.name == "PlayerHub" and not _careers.is_closing_round())
	await _frames(3)
	_careers.finish_turn()
	await _until(func() -> bool: return _careers.invite != null \
			and _careers.invite.kind == MatchInvite.Kind.ASKED)
	_check("Cian sat the first one out", _career().current_round == 2)
	_leave_note("cian-asked", "")
	_check("when he takes too long, they start without him", await _until(func() -> bool:
		return _careers.invite != null and _careers.invite.kind == MatchInvite.Kind.OFF and "without you" in _careers.invite.why))
	current_scene.get_node("%InvitePanel/%Close").pressed.emit()
	_leave_note("cian-put-away", "")
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch"))
	var scene := current_scene
	_key(KEY_S, true)
	var from: Vector2 = scene._slots[1].controlled.global_position
	_check("Cian runs in Ben's match", await _until(func() -> bool: return scene._slots[1].controlled.global_position.y > from.y + 50.0))
	_key(KEY_S, false)
	_leave_note("cian-ran", "")
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()

	await _until(func() -> bool: return _has_note("third"))
	await _answer("%Play")
	await _until(func() -> bool: return _in("GuestMatch"))
	scene = current_scene
	scene._wait_for_parade(null)
	_leave_note("cian-four", "")
	await _until(func() -> bool: return scene._parade_note == "")
	_check("Cian is told he is Cian", scene.get_node("HUD")._event_label.text.begins_with("You are Walsh"))
	_leave_note("cian-told", "")
	await _until(func() -> bool: return _has_note("ben-gone"))
	await create_timer(0.5).timeout
	_check("Cian keeps his player when Ben goes", _own(scene, scene._seat_number) != null
			and _own(scene, scene._seat_number).display_name == "Cian Walsh")
	_leave_note("cian-seen", "")
	_check("and is told when Ann ends it", await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub" \
			and _careers.invite != null and _careers.invite.kind == MatchInvite.Kind.OFF))


## Wait to be asked, and press one of the buttons.
func _answer(button: String) -> void:
	await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub" \
			and current_scene.get_node("%InvitePanel").visible and _careers.invite.kind == MatchInvite.Kind.ASKED)
	current_scene.get_node("%InvitePanel/" + button).pressed.emit()


## A match is on show and running.
func _in(scene_name: String) -> bool:
	return current_scene != null and current_scene.name == scene_name and not paused \
			and (scene_name == "MatchScene" or current_scene._newest_step > 30)


func _can_start(week: int) -> bool:
	return current_scene != null and current_scene.name == "PlayerHub" and _career().current_round == week \
			and _careers.can_kick_off() and current_scene.get_node("%HomePanel/%Play").visible
