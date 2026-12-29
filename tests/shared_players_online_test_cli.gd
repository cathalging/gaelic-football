extends "res://tests/sharing_test_cli.gd"
## Checks a Player Career shared between two computers, with two copies of the game on this one, as
## the test it extends does for managers. Ann hosts, and Ben joins her club with a player of his own.
## Run: godot --headless --fixed-fps 60 --path . -s tests/shared_players_online_test_cli.gd
## Exits with code 1 if any check fails on either side. `-- <folder>` saves pictures there.


func _initialize() -> void:
	_save = "user://players_online_test.json"
	_notes = "user://players_online_test_"
	_port = 24701
	_mode = 2
	super()


func _run() -> void:
	if not _is_guest:
		_check_forms()
	super()


## What a guest sends to say who they are is checked before a player is made from it.
func _check_forms() -> void:
	var form := PlayerForm.new()
	form.first_name = "Ben"
	form.surname = "Murphy"
	form.nationality = "Ireland"
	form.province = "Ulster"
	form.kind = 1
	var data: Dictionary = JSON.parse_string(JSON.stringify(form.to_data()))
	_check("a new player survives being sent", PlayerForm.from_data(data).to_data() == form.to_data())
	var refused := true
	for change: Array in [["names", 0, ""], ["names", 1, 5], ["names", 2, "Atlantis"], ["names", 3, "Cork"],
			["choices", 0, 99], ["choices", 0, -1], ["choices", 1, 3000], ["choices", 3, 1e300],
			["choices", 4, "x"], ["choices", 6, 2]]:
		var bad := data.duplicate(true)
		bad[change[0]][change[1]] = change[2]
		refused = refused and PlayerForm.from_data(bad) == null
	_check("unless it makes no sense", refused and PlayerForm.from_data({}) == null
			and PlayerForm.from_data({"names": [], "choices": 3}) == null)


# ── The host ──────────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	_careers._set_career(PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster"))
	_game.open_career_hub()
	await _frames(3)
	var hub := current_scene
	var home: Node = hub.get_node("%HomePanel")
	hub.get_node("%PeopleButton").pressed.emit()
	_check("a player career can be shared", _careers.start_sharing(_port))
	_check("the page says how to join",
			_careers.sharing_code() in hub.get_node("%PeoplePanel/%SharingNote").text)
	await _picture("p-sharing")
	_leave_note("code", _careers.sharing_code())
	var guest := OS.create_process(OS.get_executable_path(), _guest_arguments())

	_check("a guest joins", await _until(func() -> bool: return _careers.guest_count() == 1))
	var career := _career()
	var ann := career.managers[0]
	var ben := career.managers[1]
	_check("with a player at the same club", career.managers.size() == 2 and ben.club == ann.club
			and ben.player in ann.club.squad and ben.player.display_name == "Ben Murphy")
	_check("the host isn't asked whose turn it is", career.seat == 0 and not hub.get_node("%Handover").visible)
	await _picture("p-people")
	await _compare("planned", "what a guest plans happens on both sides")
	_check("to them and not to the host", ben.life.effort == 2 and ann.life.effort != 2
			and ben.life.talk_wait > 0 and ann.life.talk_wait == 0)
	_careers.decide_as_player(PlayerDecisions.PLAN_WEEK, [1, 0, 1] as Array[int])
	_check("and the host's plan is the host's", ann.life.effort == 0 and ben.life.effort == 2)
	await _compare("host-planned", "on both sides")
	await _train(3)
	_check("the host can train while a guest does", ann.life.session_score == 3
			and await _until(func() -> bool: return ben.life.session_score == 8))
	await _compare("trained", "and both know how it went")
	home = current_scene.get_node("%HomePanel")
	hub = current_scene

	# Ann finishes. Ben is the last of the two in the match, so he plays it.
	_put_in_team(career)
	_careers._session.send_career(career, false)
	var week := career.current_round
	home.get_node("%Simulate").pressed.emit()
	await _frames(3)
	_check("the host waits", home.get_node("%Match").text == "Waiting for Ben Murphy"
			and not home.get_node("%Play").visible)
	await _picture("p-waiting")
	home.get_node("%Simulate").pressed.emit()
	await _frames(3)
	_check("and can go back to their week", not ann.is_ready
			and home.get_node("%Match").text != "Waiting for Ben Murphy")
	home.get_node("%Simulate").pressed.emit()
	_leave_note("ready", "")
	_check("the guest plays it, and the week goes on",
			await _until(func() -> bool: return career.current_round == week + 1))
	var played := career.fixtures.filter(func(f: FixtureData) -> bool:
		return f.round_number == week and ann.club in [f.home, f.away])
	_check("with the guest's result", played[0].result["home_score"] == {"goals": 9, "points": 9})
	await _compare("new-week", "both have the new week")

	# This time Ben finishes first, so the host starts the match. He doesn't answer, and the computer
	# plays for him. live_player_career_test_cli.gd has him play.
	_put_in_team(career)
	_careers._session.send_career(career, false)
	_leave_note("your-turn", "")
	_check("the guest finishes first", await _until(func() -> bool: return ben.is_ready))
	await _frames(2)
	_check("so the host can start it", home.get_node("%Play").visible and career.seat == 0)
	await _until(func() -> bool: return _has_note("waited"))
	home.get_node("%Play").pressed.emit()
	hub.get_node("%InvitePanel/%Start").pressed.emit()
	await _frames(4)
	_check("without a seat for the guest", current_scene.name == "MatchScene"
			and _careers.active_career == career and _game.match_config.slots.size() == 1)
	root.get_node("MatchEngine").report_play_result(_big_win())
	current_scene._leave()
	_check("and the week goes on again", await _until(func() -> bool: return career.current_round == week + 2))
	await _compare("met", "with the same result for both")

	# Ben drops out, and is played here until he comes back.
	_leave_note("leave", "")
	_check("a guest leaves", await _until(func() -> bool: return _careers.guest_count() == 0))
	await _frames(2)
	_check("the host can play for them", _careers.managers_here().size() == 2)
	_leave_note("come-back", "")
	_check("they come back", await _until(func() -> bool: return _careers.guest_count() == 1))
	_check("as the same player", career.managers.size() == 2 and not _careers.is_here(ben))
	await _compare("back", "with the career as it is now")

	# A season's end, where Ben retires.
	ben.player.age = 34
	while not LeagueRules.is_season_over(career):
		for m in career.managers:
			m.life.has_retired = false
			for message in m.inbox:
				if message.kind == Inbox.OUT_OF_CONTRACT and Inbox.can_answer(message):
					Managers.as_manager_of(career, m.club, func() -> void: Inbox.answer(career, message.id, 0))
		WeekRules.finish_week(career)
	_careers._prepare_round()
	_careers._start_week()
	_leave_note("season-over", "")
	_check("a guest can retire", await _until(func() -> bool: return ben.life.has_retired))
	_check("and has nothing left to do", await _until(func() -> bool: return ben.is_ready))
	await _compare("retired", "on both sides")
	await _frames(3)
	var season := career.season
	_careers.finish_turn()
	_check("the next season starts without them", await _until(func() -> bool: return career.season == season + 1))
	await _compare("next-season", "and they can follow it")

	_careers.stop_sharing()
	_check("the guest is told it is over", await _until(func() -> bool:
		return not OS.is_process_running(guest)))
	_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_check("the host carries on", not _careers.is_sharing() and _career() == career)
	_is_finished = true


## Go to this week's training session, and come back with `score` good tries.
func _train(score: int) -> void:
	var button: Button = current_scene.get_node("%HomePanel/%Practise")
	current_scene.get_node("%HomeButton").pressed.emit()
	await _frames(2)
	_check("there is training this week", button.is_visible_in_tree() and not button.disabled)
	button.pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and current_scene.get("drills") != null)
	await _frames(20)
	current_scene.drill = current_scene.drills[0]
	current_scene.done = score
	current_scene._leave()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub")
	await _frames(3)


## Beginners seldom make the team, so make sure of it.
func _put_in_team(career: Career) -> void:
	for i in career.managers.size():
		var m := career.managers[i]
		m.player.injury_weeks = 0
		var place := m.club.squad.find(m.player)
		var other: PlayerData = m.club.squad[10 + i]
		m.club.squad[10 + i] = m.player
		m.club.squad[place] = other


func _big_win() -> Dictionary:
	var f: FixtureData = _careers._playing
	var result := MatchSimulator.simulate(f.home, f.away, 1)
	result["home_score"] = {"goals": 9, "points": 9}
	return result


# ── The guest ─────────────────────────────────────────────────────────────────

func _play_as_guest() -> void:
	# A Manager Career's screen is the wrong place for this.
	_game.start_manager_career()
	await _frames(3)
	var view := await _connect_to_host()
	_check("a manager is sent to the other screen", await _until(func() -> bool:
		return "Player Career" in view.get_node("%Status").text))
	_game.start_player_career()
	await _frames(3)
	view = await _connect_to_host()
	_check("the code opens the lobby", await _until(func() -> bool: return view.get_node("%Lobby").visible))
	_check("where the host's own player is taken", view.get_node("%Seats").get_child_count() == 1
			and view.get_node("%Seats").get_child(0).disabled)
	await _picture("p-lobby")
	view.get_node("%NewPlayer").pressed.emit()
	var start := current_scene
	_check("they make a player", start.get_node("%CreateView").visible)
	start.get_node("%FirstName").text = "Ben"
	start.get_node("%Surname").text = "Murphy"
	start.get_node("%Continue").pressed.emit()
	await _picture("p-clubs")
	for league: Button in start.get_node("%ClubPicker/%Leagues").get_children():
		league.pressed.emit()
		for button: Button in start.get_node("%ClubPicker/%Clubs").get_children():
			if "Tobernash" in button.text:
				button.pressed.emit()
	_check("and pick the host's club", "Tobernash" in start.get_node("%Start").text)
	start.get_node("%Start").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub")
	await _frames(3)
	var hub := current_scene
	_check("they are in the career", _career().controlled_player.display_name == "Ben Murphy"
			and hub.get_node("%PlayerName").text == "Ben Murphy" and not hub.get_node("%Handover").visible)
	_check("and can't change who plays", not hub.get_node("%PeoplePanel/%Joining").visible
			and not hub.get_node("%PeoplePanel/%Sharing").visible)
	await _picture("p-guest")

	# Decisions that aren't allowed, and ones that are.
	_careers.decide_as_player(PlayerDecisions.PLAN_WEEK, [90, -1, 2] as Array[int])
	_careers.decide_as_player("no such thing", [1] as Array[int])
	_careers.decide(ManagerDecision.make(DecisionRules.BID, _career().managed_club, [1, 2]))
	hub._ask(PlayerDecisions.ASK_FOR_GAMES)
	await _until(func() -> bool: return _career().player_life.talk_wait > 0)
	await _frames(1)
	_check("the manager's answer is shown", hub.get_node("%InboxPanel").visible and not hub._is_asking)
	_careers.decide_as_player(PlayerDecisions.PLAN_WEEK, [0, 2, 1] as Array[int])
	await _until(func() -> bool: return _career().player_life.effort == 2)
	await _show_host("planned")
	await _until(func() -> bool: return _career().managers[0].life.effort == 0)
	await _show_host("host-planned")
	await _train(8)
	await _until(func() -> bool: return _career().player_life.session_score == 8 and _career().managers[0].life.session_score == 3)
	await _show_host("trained")
	hub = current_scene

	await _until(func() -> bool: return _has_note("ready") and _career().managers[0].is_ready)
	await _frames(2)
	var home: Node = hub.get_node("%HomePanel")
	_check("the last to finish can start the match", home.get_node("%Play").visible)
	hub.get_node("%HomeButton").pressed.emit()
	await _picture("p-start")
	var week := _career().current_round
	home.get_node("%Play").pressed.emit()
	hub.get_node("%InvitePanel/%Start").pressed.emit()
	_check("they can play their match", await _until(func() -> bool:
		return current_scene != null and current_scene.name == "MatchScene"))
	await _frames(4)
	root.get_node("MatchEngine").report_play_result(_big_win())
	await _frames(3)
	current_scene._leave()
	await _until(func() -> bool: return _career().current_round == week + 1)
	await _frames(3)
	await _show_host("new-week")

	await _until(func() -> bool: return _has_note("your-turn"))
	await _frames(5)
	home = current_scene.get_node("%HomePanel")
	_check("the first to finish can't", not home.get_node("%Play").visible)
	home.get_node("%Simulate").pressed.emit()
	await _until(func() -> bool: return _career().managers[1].is_ready)
	await _frames(2)
	_check("and waits", home.get_node("%Match").text == "Waiting for Ann Kelly")
	_leave_note("waited", "")
	await _until(func() -> bool: return _career().current_round == week + 2)
	await _show_host("met")

	await _until(func() -> bool: return _has_note("leave"))
	current_scene._on_menu_pressed()
	await _frames(3)
	_check("leaving goes to the menu", current_scene.name == "MainMenu" and _career() == null)
	await _until(func() -> bool: return _has_note("come-back"))
	_game.start_player_career()
	await _frames(3)
	view = await _connect_to_host()
	await _until(func() -> bool: return view.get_node("%Lobby").visible)
	_check("their own player is free", not view.get_node("%Seats").get_child(1).disabled)
	view.get_node("%Seats").get_child(1).pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "PlayerHub")
	await _frames(3)
	await _show_host("back")

	await _until(func() -> bool: return _has_note("season-over") and LeagueRules.is_season_over(_career()))
	await _frames(3)
	current_scene._on_retire_requested()
	await _until(func() -> bool: return _career().player_life.has_retired)
	await _frames(3)
	home = current_scene.get_node("%HomePanel")
	await _picture("p-retired")
	if not _career().managers[1].is_ready:
		_check("a retired player can only hand over", home.get_node("%NextSeason").visible)
		home.get_node("%NextSeason").pressed.emit()
	await _until(func() -> bool: return _career().managers[1].is_ready)
	await _frames(2)
	_check("and has no more to do", not home.get_node("%NextSeason").visible
			and not home.get_node("%Simulate").visible and not home.get_node("%Play").visible)
	await _show_host("retired")
	var season := _career().season
	await _until(func() -> bool: return _career().season == season + 1)
	await _frames(3)
	await _show_host("next-season")
	await _until(func() -> bool: return _career() == null)
	await _frames(3)
	_check("they are told why it ended", current_scene.name == "PlayerStart"
			and "Lost the connection" in current_scene.get_node("%JoinView/%Status").text)
	_is_finished = true


func _connect_to_host() -> Node:
	current_scene.get_node("%JoinFriend").pressed.emit()
	await _frames(1)
	var view: Node = current_scene.get_node("%JoinView")
	view.get_node("%Address").text = _address()
	view.get_node("%Code").text = _read_note("code")
	view.get_node("%Connect").pressed.emit()
	return view
