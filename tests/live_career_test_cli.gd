extends "res://tests/live_match_test_cli.gd"
## Checks matches played live between the managers of a shared career, with three copies of the game on
## this computer: Ann, who shares it, and Ben and Cian, who join. First Ann meets Ben, and then Ben meets
## Cian, which Ann's computer only passes on.
## Run: godot --headless --path . -s tests/live_career_test_cli.gd
## Leave out --fixed-fps, as for live_match_test_cli.gd. Exits with code 1 if any check fails anywhere.

const ROLE := "LIVE_CAREER_TEST_ROLE"


func _initialize() -> void:
	super()
	_save = "user://live_career_test.json"
	_notes = "user://live_career_test_"
	_port = 24693
	_mode = 1
	_patience = 45_000   # some of it goes on simulating weeks


# ── Ann, the host ─────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	_careers._set_career(CareerFactory.create("Glenvarra", 7, Career.PRO))
	var career := _career()
	Managers.rename(career, 0, "Ann")
	var first: FixtureData = _careers.managed_fixture()
	var bens := first.away if first.home == career.managed_club else first.home
	var cians := career.clubs.filter(func(c: ClubData) -> bool:
		return c.division == bens.division and c not in [bens, career.managed_club])[0] as ClubData
	_careers.add_manager("Ben", bens.id)
	_careers.add_manager("Cian", cians.id)
	_game.open_career_hub()
	await _frames(3)
	_careers.start_sharing(_port)
	_leave_note("code", _careers.sharing_code())
	var guests: Array[int] = []
	for who: String in ["Ben", "Cian"]:
		OS.set_environment(ROLE, who)
		guests.append(OS.create_process(OS.get_executable_path(), _guest_arguments()))
	await _until(func() -> bool: return _careers.guest_count() == 2)

	await _meet_ben(career)
	await _let_them_meet(career)
	await _watch_with_ben(career)
	await _until(func() -> bool: return _has_note("ben-left"))
	_careers.stop_sharing()
	for guest in guests:
		_check("a guest is done", await _until(func() -> bool: return not OS.is_process_running(guest)))
		_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_is_finished = true


## Ann plays, and Ben manages from the sideline.
func _meet_ben(career: Career) -> void:
	var ben := career.managers[1]
	var hub := current_scene
	var overview: Node = hub.get_node("%OverviewPanel")
	var invite: Control = hub.get_node("%InvitePanel")
	hub.get_node("%Handover/%Take").pressed.emit()   # all three were here when it opened
	await _until(func() -> bool: return ben.is_ready and career.managers[2].is_ready)
	_check("once the other has finished, Ann can ask", overview.get_node("%Play").visible
			and "another computer" in overview.get_node("%Detail").text)
	overview.get_node("%Play").pressed.emit()
	_check("she waits for an answer", invite.visible and not invite.get_node("%Play").visible)
	_check("Ben says no, and she is told", await _until(func() -> bool:
		return "Ben would rather not" in invite.get_node("%Detail").text))
	invite.get_node("%Close").pressed.emit()
	_check("which she can put away", not invite.visible and hub.get_viewport().gui_get_focus_owner() != null)
	overview.get_node("%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	_check("the match has her on the pitch", scene._slots.size() == 1 and not scene._slots[0].is_away)
	_check("in charge of her own team", scene._club_of(scene._managed_team) == career.managed_club and not scene._both_managed)
	var theirs: MatchSquad = scene._squads[1 - scene._managed_team]
	_check("with an assistant only for her", scene._squads[scene._managed_team].has_assistant and not theirs.has_assistant)
	_leave_note("started", "")
	_check("Ben's orders arrive", await _until(func() -> bool:
		return theirs.waiting.size() == 1))
	var off := theirs.waiting[0].numbers[0]
	await _until(func() -> bool: return not paused)
	scene._make_changes()
	_check("and are carried out", theirs.players.all(func(p: PlayerData) -> bool: return p.id != off))
	_leave_note("changed", "")
	await _until(func() -> bool: return _has_note("seen-change"))
	scene._home_points = 3
	scene._half = 2
	scene._on_half_over()
	var f: FixtureData = _careers._playing
	_check("the result is kept", f.played and f.result["home_score"]["points"] == 3 and _careers._meetings.of(ben) == null)
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	_check("and the week moves on", await _until(func() -> bool: return career.current_round == 2))


## Ben and Cian play each other. Ann has finished, and the week waits for them.
func _let_them_meet(career: Career) -> void:
	await _skip_to(career, career.managers[1], career.managers[2])
	_leave_note("cian", "")
	var week := career.current_round
	current_scene.get_node("%OverviewPanel/%Simulate").pressed.emit()
	_check("somebody else's match goes through the host", await _until(func() -> bool:
		return _careers._meetings.is_any_on() and _careers._line == null))
	_check("who stays in the menus", current_scene.name == "CareerHub")
	_leave_note("ann-ready", "")
	_check("the result comes, and the week ends", await _until(func() -> bool: return career.current_round == week + 1))
	var f := LeagueRules.club_fixture(career, career.managers[1].club, week)
	_check("with their score", f.result["home_score"]["goals"] == 2)


## Both on the sideline. Ben chooses the speed and then leaves, and Ann gives up on it.
func _watch_with_ben(career: Career) -> void:
	await _skip_to(career, career.managers[0], career.managers[1])
	_leave_note("ann-again", "")
	_careers.finish_turn()
	var hub := current_scene
	await _until(func() -> bool: return hub.get_node("%InvitePanel").visible)
	_check("Ann is asked", "Ben wants to play" in hub.get_node("%InvitePanel/%Heading").text)
	await _picture("live-asked")
	hub.get_node("%InvitePanel/%Watch").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	_check("both watch", scene._watched and scene._slots.is_empty())
	_check("Ben's speed counts", await _until(func() -> bool: return Engine.time_scale == 4.0))
	_leave_note("fast", "")
	var bens: MatchSquad = scene._squads[1 - scene._managed_team]
	_check("when Ben leaves, his assistant takes over", await _until(func() -> bool: return bens.has_assistant))
	await _frames(5)
	_check("and it goes on", not paused)
	_check("and gives the team back when he does", await _until(func() -> bool: return not bens.has_assistant))
	_check("for good", await _until(func() -> bool: return _has_note("ben-back")))
	scene._leave()
	await _frames(3)
	_check("left early, it doesn't count", not _careers.managed_fixture().played and not _careers._meetings.is_any_on()
			and Engine.time_scale == 1.0)


## Weeks go by until these two meet, with everybody still in their jobs and ready but the last.
func _skip_to(career: Career, a: ManagerData, b: ManagerData) -> void:
	while Managers.opponent_in(career, LeagueRules.club_fixture(career, a.club, career.current_round), a.club) != b:
		WeekRules.finish_week(career)
		if LeagueRules.is_season_over(career):
			CareerFactory.start_next_season(career)
	for m in career.managers:
		m.is_sacked = false
	_careers._first_turn()
	_careers._prepare_round()
	_careers._start_week()
	await _frames(2)


# ── Ben and Cian ──────────────────────────────────────────────────────────────

func _play_as_guest() -> void:
	var is_ben := OS.get_environment(ROLE) == "Ben"
	_game.start_manager_career()
	await _frames(3)
	_careers.lobby_opened.connect(func(_lobby: SessionLobby) -> void: _careers.take_seat(1 if is_ben else 2), CONNECT_ONE_SHOT)
	_careers.join_career(_address(), _read_note("code"))
	await _until(func() -> bool: return current_scene != null and current_scene.name == "CareerHub")
	await _frames(3)
	_careers.finish_turn()
	if is_ben:
		await _be_ben()
	else:
		await _be_cian()
	await _until(func() -> bool: return _career() == null)
	_is_finished = true


func _be_ben() -> void:
	var hub := current_scene
	var invite: Control = hub.get_node("%InvitePanel")
	await _until(func() -> bool: return invite.visible)
	_check("Ben is asked", "Ann wants to play" in invite.get_node("%Heading").text
			and hub.get_viewport().gui_get_focus_owner() == invite.get_node("%Play"))
	invite.get_node("%Close").pressed.emit()
	await _until(func() -> bool: return invite.visible)
	invite.get_node("%Watch").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch" and current_scene._newest_step > 30)
	var scene := current_scene
	_check("Ben sees the match", scene._managed_team != -1 and scene._seat_number == -1
			and scene._club_of(scene._managed_team).id == _career().managed_club.id)
	_check("at the ground it is played at", _game.match_config.occasion != null
			and _game.match_config.occasion.attendance > 0)
	await _until(func() -> bool: return _has_note("started"))
	scene._open_menu()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	_check("Ben has his team in the menu", scene.get_node("%MatchMenu/%BenchButton").visible)
	scene.get_node("%MatchMenu/%BenchButton").pressed.emit()
	await _picture("live-guest-bench")
	var squad: MatchSquad = scene._squads[scene._managed_team]
	var on := squad.bench[0].id
	scene.get_node("%MatchMenu").ordered.emit(MatchSquad.SUBSTITUTE, [squad.players[13].id, on] as Array[int])
	_check("his change is waiting", await _until(func() -> bool: return squad.waiting.size() == 1))
	scene.get_node("%MatchMenu").close()
	await _until(func() -> bool: return _has_note("changed"))
	_check("and the substitute comes on", await _until(func() -> bool:
		return (scene._team_a if squad.team == 0 else scene._team_b)[13].data.id == on))
	_leave_note("seen-change", "")
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	_check("he gets the report", "Full time" in scene.get_node("%MatchMenu/%Title").text)
	scene._leave()

	# Against Cian, who asks.
	await _until(func() -> bool: return _has_note("cian") and _is_against("Cian"))
	_careers.finish_turn()
	await _until(func() -> bool: return _careers.invite != null)
	_careers.answer_invite(Meetings.PLAY)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch" and current_scene._newest_step > 30)
	scene = current_scene
	_check("Ben plays against Cian", scene._seat_number == 1 and scene._slots[1].controlled != null)
	_key(KEY_S, true)
	var from: Vector2 = scene._slots[1].controlled.global_position
	_check("and runs", await _until(func() -> bool: return scene._slots[1].controlled.global_position.y > from.y + 50.0))
	_key(KEY_S, false)
	_leave_note("ben-ran", "")
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()

	# Against Ann again. Ben asks, and leaves before the end.
	await _until(func() -> bool: return _has_note("ann-again") and _is_against("Ann") and _career().managers[0].is_ready)
	await _frames(3)
	_careers.watch_match()
	_check("Ben waits for Ann", _careers.invite != null and _careers.invite.kind == MatchInvite.Kind.WAITING)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch" and current_scene._newest_step > 30)
	scene = current_scene
	_check("with the speed controls", scene.get_node("%WatchBar").visible)
	scene.get_node("%WatchBar").speed_chosen.emit(4)
	_check("which show the speed", await _until(func() -> bool: return scene._speed == 4))
	await _until(func() -> bool: return _has_note("fast"))
	scene._open_menu()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(5)
	_check("leaving goes back to the career", current_scene.name == "CareerHub" and not paused)
	_check("where he can go back", await _until(func() -> bool:
		return _careers.invite != null and _careers.invite.kind == MatchInvite.Kind.STILL_ON))
	await create_timer(0.5).timeout
	current_scene.get_node("%InvitePanel/%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "GuestMatch" and current_scene._newest_step > 30)
	_check("to his own team", current_scene._managed_team != -1 and not current_scene._squads[current_scene._managed_team].has_assistant)
	_leave_note("ben-back", "")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "CareerHub")
	_leave_note("ben-left", "")


func _be_cian() -> void:
	await _until(func() -> bool: return _has_note("cian") and _is_against("Ben") and _career().managers[1].is_ready)
	await _frames(3)
	_check("Cian can ask Ben", current_scene.get_node("%OverviewPanel/%Play").visible)
	current_scene.get_node("%OverviewPanel/%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	_check("Cian's computer runs it", scene._live != null and scene._slots.size() == 2 and scene._slots[1].is_away)
	await _until(func() -> bool: return _has_note("ben-ran") and _has_note("ann-ready"))
	var ben: FrameInput = scene._slots[1]
	_check("and hears what Ben presses", ben.lag > 0.0)
	scene._home_goals = 2
	scene._half = 2
	scene._on_half_over()
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(3)
	_check("then back to the career", current_scene.name == "CareerHub")


func _is_against(who: String) -> bool:
	var career := _career()
	if career == null or _careers.is_closing_round():
		return false
	var them := Managers.opponent_in(career, _careers.managed_fixture(), career.managed_club)
	return them != null and them.manager_name == who
