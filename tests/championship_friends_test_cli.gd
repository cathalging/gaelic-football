extends "res://tests/live_match_test_cli.gd"
## Checks a championship with friends at other computers, with three copies of the game on this one: Ann,
## who shares it, and Ben and Cian, who join. Ben helps Ann in a match against the computer. Then Ben and
## Ann meet, and Cian watches. Then Ann helps Ben, and everybody gathers for another one.
## Run: godot --headless --path . -s tests/championship_friends_test_cli.gd
## Leave out --fixed-fps, as for live_match_test_cli.gd. Exits with code 1 if any check fails anywhere.

const ROLE := "CHAMPIONSHIP_TEST_ROLE"


func _initialize() -> void:
	super()
	_save = "user://championship_friends_test.json"
	_notes = "user://championship_friends_test_"
	_port = 24689
	_mode = 3
	_patience = 45_000


# ── Ann, the host ─────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	var career := QuickChampionship.gather("Kerry", 5, "Ann")
	# Somebody with a match in the first round.
	var first := LeagueRules.round_fixtures(career, career.current_round, 0)[0]
	QuickChampionship.change_county(career, first.home)
	_careers._set_career(career)
	_game.open_career_hub()
	await _frames(3)
	_careers.start_sharing(_port)
	_leave_note("code", _careers.sharing_code())
	var guests: Array[int] = []
	for who: String in ["Ben", "Cian"]:
		OS.set_environment(ROLE, who)
		guests.append(OS.create_process(OS.get_executable_path(), _guest_arguments()))
	_check("friends join", await _until(func() -> bool: return _careers.guest_count() == 2))
	_check("and change county", await _until(func() -> bool:
		return career.managers.slice(1).map(func(m: ManagerData) -> String: return m.club.club_name) == ["Kerry", "Galway"]))
	var ben := career.managers.filter(func(m: ManagerData) -> bool: return m.manager_name == "Ben")[0] as ManagerData
	await _until(func() -> bool: return _has_note("Ben-in") and _has_note("Cian-in"))
	await _frames(5)
	await _picture("gathering")
	current_scene.get_node("%Onward").pressed.emit()
	await _frames(5)
	_check("only Ann has a match", not career.managers[0].is_ready and ben.is_ready
			and current_scene.get_node("%Play").visible and current_scene.get_node("%Together").visible)
	await _picture("first-round")

	# Ben helps, and Cian would rather not.
	var week := career.current_round
	current_scene.get_node("%Together").pressed.emit()
	_check("she waits for them", _careers.invite != null and current_scene.get_node("%InvitePanel/%Start").visible)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	var scene := current_scene
	_check("Ben is on her team", scene._slots.size() == 2 and scene._slots[1].is_away
			and scene._slots[0].controlled.team == scene._slots[1].controlled.team)
	_check("which is hers to manage", scene._club_of(scene._managed_team) == career.managed_club
			and _game.match_config.manager_peers.count(-1) == 1)
	_check("and he runs", await _until(func() -> bool: return _has_note("ben-ran")))
	_finish(scene)
	var f: FixtureData = _careers._playing
	_check("the result counts", f.played)
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	_check("and the round is over", await _until(func() -> bool: return career.current_round == week + 1))

	# Ann and Ben meet, and Cian watches.
	await _pair(career, career.managers[0].club, ben.club)
	_check("they meet", current_scene.get_node("%Play").visible and not current_scene.get_node("%Together").visible
			and "You meet Ben" in current_scene.get_node("%Detail").text)
	_leave_note("meeting", "")
	await _until(func() -> bool: return _careers.invite != null)
	_check("Ann is asked by Ben", "Ben wants to play" in current_scene.get_node("%InvitePanel/%Heading").text)
	await _until(func() -> bool: return _has_note("cian-answered"))
	await create_timer(0.3).timeout
	_careers.answer_invite(Meetings.PLAY)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	scene = current_scene
	_check("against each other", scene._slots.size() == 2 and scene._slots[0].controlled.team != scene._slots[1].controlled.team)
	_check("with Cian there", scene._live._line.others.size() == 2)
	await _until(func() -> bool: return _has_note("cian-saw"))
	week = career.current_round
	_finish(scene)
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	_check("and that round is over too", await _until(func() -> bool: return career.current_round == week + 1))

	# Ann helps Ben, and so the match runs here.
	await _pair(career, ben.club, career.clubs.filter(func(c: ClubData) -> bool: return not Managers.is_run_by_a_person(career, c))[0])
	_check("Ann has nothing to do", "Waiting for Ben" in current_scene.get_node("%Heading").text
			and not current_scene.get_node("%Play").visible)
	_leave_note("bens", "")
	await _until(func() -> bool: return _careers.invite != null)
	_check("until Ben asks her along", "Ben wants you" in current_scene.get_node("%InvitePanel/%Heading").text
			and current_scene.get_node("%InvitePanel/%Play").visible)
	await _picture("asked-along")
	current_scene.get_node("%InvitePanel/%Play").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "MatchScene" and not paused)
	scene = current_scene
	_check("the match runs at Ann's, for Ben's county", scene._managed_team == -1 and scene._slots.size() == 2
			and scene._club_of(scene._slots[0].controlled.team) == ben.club)
	await _picture("helping")
	week = career.current_round
	_finish(scene)
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	_check("it counts for Ben", await _until(func() -> bool: return career.current_round == week + 1))

	# To the end of one with all its matches, and another one.
	career = QuickChampionship.gather_again(career, 6)
	QuickChampionship.begin(career)
	_careers._session.follow(_career().managers, career.managers)
	_careers.active_career = career
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_careers._prepare_round()
	_careers._start_week()
	await _frames(3)
	current_scene.get_node("%Again").pressed.emit()
	await _frames(3)
	career = _career()
	_check("everybody is still here for another one", career.is_gathering and _careers.guest_count() == 2
			and not _careers.is_here(career.managers[1]) and not _careers.is_here(career.managers[2]))
	await _until(func() -> bool: return _has_note("Ben-again") and _has_note("Cian-again"))
	_careers.stop_sharing()
	for guest in guests:
		_check("a guest is done", await _until(func() -> bool: return not OS.is_process_running(guest)))
		_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_is_finished = true


func _finish(scene: Node) -> void:
	scene._home_points = 3
	scene._half = 2
	scene._on_half_over()


## A new round where only these two meet, of those who play.
func _pair(career: Career, home: ClubData, away: ClubData) -> void:
	var rng := RandomNumberGenerator.new()
	career.fixtures = career.fixtures.filter(func(f: FixtureData) -> bool: return f.round_number < career.current_round)
	var f := LeagueRules.make_fixture(career, home, away, career.current_round, 0, rng)
	f.cup = ChampionshipRules.TAILTEANN   # which has no replays
	f.competition = "Tailteann Cup round 1"
	career.fixtures.append(f)
	QuickChampionship._start_round(career)
	_careers._first_turn()
	_careers._prepare_round()
	_careers._start_week()
	await _frames(3)


# ── Ben and Cian ──────────────────────────────────────────────────────────────

func _play_as_guest() -> void:
	var who := OS.get_environment(ROLE)
	_game.open_championship_start()
	await _frames(3)
	current_scene.get_node("%Join").pressed.emit()
	var view: Node = current_scene.get_node("%JoinView")
	view.get_node("%Address").text = _address()
	view.get_node("%Code").text = _read_note("code")
	view.get_node("%Connect").pressed.emit()
	await _until(func() -> bool: return view.get_node("%Lobby").visible)
	view.get_node("%Name").text = who
	if who == "Ben":
		await _picture("joining")
	else:
		await _until(func() -> bool: return view._lobby.managers.size() == 2)
	view.get_node("%Club").select(0 if who == "Ben" else 2)
	view.get_node("%Take").pressed.emit()
	_check("%s is in" % who, await _until(func() -> bool:
		return current_scene != null and current_scene.name == "Championship"))
	await _frames(3)
	var page := current_scene
	_check("and waits for the start", "Waiting for Ann" in page.get_node("%Detail").text and not page.get_node("%Onward").visible
			and page.get_node("%Friends/%Switch").visible and not page.get_node("%Friends/%Add").visible)
	var wanted := "Kerry" if who == "Ben" else "Galway"
	for club: ClubData in _career().clubs:
		if club.club_name == wanted:
			_careers.change_county(club.id)
	_check("with another county", await _until(func() -> bool: return page.get_node("%County").text == wanted))
	_leave_note(who + "-in", "")
	if who == "Ben":
		await _be_ben()
	else:
		await _be_cian()
	await _until(func() -> bool: return _career() != null and _career().is_gathering)
	await _frames(3)
	_check("%s is asked to another one" % who, current_scene.name == "Championship" and _career().managers.size() == 3
			and _career().managers[_career().seat].manager_name == who and current_scene.get_node("%Friends").visible)
	_leave_note(who + "-again", "")
	await _until(func() -> bool: return _career() == null)
	await _frames(3)
	_check("and is told when it is over", current_scene.name == "ChampionshipStart"
			and "Lost the connection" in current_scene.get_node("%JoinView/%Status").text)
	_is_finished = true


func _be_ben() -> void:
	await _until(func() -> bool: return _careers.invite != null)
	var invite: Control = current_scene.get_node("%InvitePanel")
	_check("Ben is asked to help", "Ann wants you" in invite.get_node("%Heading").text and invite.get_node("%Play").visible
			and invite.get_node("%Watch").visible)
	invite.get_node("%Play").pressed.emit()
	await _in_match()
	var scene := current_scene
	_check("he plays, but doesn't manage", scene._managed_team == -1 and scene._seat_number == 1)
	_key(KEY_S, true)
	var from: Vector2 = scene._slots[1].controlled.global_position
	_check("and runs", await _until(func() -> bool: return scene._slots[1].controlled.global_position.y > from.y + 50.0))
	_key(KEY_S, false)
	_leave_note("ben-ran", "")
	await _leave_at_end(scene)

	await _until(func() -> bool:
		return _has_note("meeting") and _careers.managed_fixture() != null \
				and current_scene.name == "Championship")
	await _frames(3)
	current_scene.get_node("%Play").pressed.emit()
	await _in_match()
	await _leave_at_end(current_scene)

	await _until(func() -> bool:
		return _has_note("bens") and _careers.managed_fixture() != null \
				and not _careers.managed_fixture().played and _careers.can_ask_for_help())
	await _frames(3)
	current_scene.get_node("%Together").pressed.emit()
	await _in_match()
	_check("Ben manages his own county", current_scene._club_of(current_scene._managed_team).id == _career().managed_club.id)
	await _leave_at_end(current_scene)


func _be_cian() -> void:
	await _until(func() -> bool: return _careers.invite != null)
	current_scene.get_node("%InvitePanel/%Close").pressed.emit()
	await _until(func() -> bool: return _has_note("meeting") and _careers.invite != null)
	var invite: Control = current_scene.get_node("%InvitePanel")
	_check("Cian is asked to watch", "Ben is about to play" in invite.get_node("%Heading").text
			and not invite.get_node("%Play").visible and invite.get_node("%Watch").visible)
	invite.get_node("%Watch").pressed.emit()
	_leave_note("cian-answered", "")
	await _in_match()
	_check("and sees it", current_scene._managed_team == -1 and current_scene._seat_number == -1)
	await _picture("watching")
	_leave_note("cian-saw", "")
	await _leave_at_end(current_scene)
	await _until(func() -> bool: return _has_note("bens") and _careers.invite != null)
	current_scene.get_node("%InvitePanel/%Close").pressed.emit()


func _in_match() -> void:
	await _until(func() -> bool:
		return current_scene != null and current_scene.name == "GuestMatch" and current_scene._newest_step > 30)


func _leave_at_end(scene: Node) -> void:
	await _until(func() -> bool: return scene.get_node("%MatchMenu").visible)
	scene._leave()
	await _frames(3)
