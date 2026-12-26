extends SceneTree
## Checks several managers taking turns at one computer: joining on the Managers page, handing
## over, the week waiting for everyone, and playing and watching a match between two of them.
## Run: godot --headless --fixed-fps 60 --path . -s tests/taking_turns_test_cli.gd
## Exits with code 1 if any check fails. The player's own careers are left alone. Give it
## `-- <folder>`, without --headless, to save pictures of the screens there.

const SAVE := "user://turns_test.json"

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null
var _pictures := ""


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_pictures = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	await _check_joining()
	await _check_a_week()
	await _check_playing_each_other()
	await _check_watching_each_other()
	await _check_season_end()
	await _check_leaving()
	_check("every part ran to the end", _finished == 6)
	DirAccess.remove_absolute(SAVE)
	print("Turn-taking checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_joining() -> void:
	_careers.save_path = SAVE
	_careers._set_career(CareerFactory.create("Glenvarra", 7, Career.PRO))
	_game.career_mode = _game.CareerMode.MANAGER
	_game.open_career_hub()
	await _frames(3)
	var hub := current_scene
	_check("one manager is not asked whose turn it is", not hub.get_node("%Handover").visible
			and hub.get_node("%Margin").visible)
	hub.get_node("%ManagersButton").pressed.emit()
	await _picture("managers-alone")
	var page: Node = hub.get_node("%ManagersPanel")
	page.get_node("%NewName").text = "Ben"
	var rival: ClubData = page._choices[0]
	page._on_add_pressed()
	var career := _career()
	_check("a friend joins", career.managers.size() == 2 and career.managers[1].club == rival
			and career.managers[1].manager_name == "Ben" and career.managers[0].manager_name == "Manager 1")
	_check("their club can't be picked again", rival not in page._choices)
	page.get_node("%PickedName").text = "Ann"
	page._on_rename_pressed()
	_check("a new name", career.managers[0].manager_name == "Ann"
			and hub.get_node("%Season").text.begins_with("Ann"))
	page.get_node("%League").select(3)
	page._on_league_selected(3)
	page.get_node("%NewName").text = "Cara"
	page._on_add_pressed()
	_check("and another, in another league", career.managers.size() == 3 and career.managers[2].club.division == 4)
	await _picture("managers")
	_finished += 1


## Ann and Ben don't meet. The week is played when all three are done.
func _check_a_week() -> void:
	_go_to_meeting(false)
	var hub := await _open_hub()
	var career := _career()
	var week := career.current_round
	_check("it is Ann's turn", hub.get_node("%Handover").visible and not hub.get_node("%Margin").visible
			and career.seat == 0)
	await _picture("handover")
	await _take_turn(hub)
	await _picture("shared-overview")
	_check("she can play or simulate", hub.get_node("%OverviewPanel/%Play").visible)
	hub.get_node("%OverviewPanel/%Simulate").pressed.emit()
	await _frames(2)
	_check("then it is Ben's", career.seat == 1 and hub.get_node("%Handover").visible
			and career.current_round == week and hub.get_node("%ClubName").text == career.managers[1].club.club_name)
	var saved := CareerStore.read(SAVE)
	_check("and saved so", saved.seat == 1 and saved.managers[0].is_ready)
	await _take_turn(hub)

	# Ben plays, and is done when the match is.
	hub.get_node("%OverviewPanel/%Play").pressed.emit()
	await _frames(3)
	_check("Ben plays his match", current_scene.name == "MatchScene" and current_scene._slots.size() == 1)
	var f: FixtureData = _careers._playing
	root.get_node("MatchEngine").report_play_result(MatchSimulator.simulate(f.home, f.away, 1))
	_check("which finishes his week", career.managers[1].is_ready and career.seat == 2 and f.played)
	current_scene._leave()
	await _frames(3)
	hub = current_scene
	_check("Cara is asked for", hub.get_node("%Handover").visible and "Cara" in hub.get_node("%Handover/%Whose").text)
	await _take_turn(hub)
	hub.get_node("%OverviewPanel/%Simulate").pressed.emit()
	await _week_after(week)
	_check("the week is played, and Ann is first again", career.current_round == week + 1 and career.seat == 0
			and hub.get_node("%Handover").visible)
	_finished += 1


func _check_playing_each_other() -> void:
	_go_to_meeting(true)
	var hub := await _open_hub()
	var career := _career()
	var week := career.current_round
	var overview: Node = hub.get_node("%OverviewPanel")
	await _take_turn(hub)
	_check("the first can't decide alone", not overview.get_node("%Play").visible
			and "Ben manages them" in overview.get_node("%Detail").text)
	await _picture("meeting-first")
	overview.get_node("%Simulate").pressed.emit()
	await _frames(2)
	await _take_turn(hub)
	_check("the second can", overview.get_node("%Play").visible and overview.get_node("%Watch").visible
			and "Ann is ready" in overview.get_node("%Detail").text)
	await _picture("meeting-second")
	overview.get_node("%Play").pressed.emit()
	await _frames(3)
	var f: FixtureData = _careers._playing
	_check("they are asked who is playing", current_scene.name == "MatchSetup"
			and current_scene.get_node("%HomeTitle").text == f.home.club_name)
	current_scene._on_back_pressed()
	await _frames(3)
	_check("backing out returns to the career", current_scene.name == "CareerHub" and career.seat == 1
			and not f.played)
	current_scene.get_node("%OverviewPanel/%Play").pressed.emit()
	await _frames(3)
	current_scene._join_seat(true, 0)
	current_scene._join_seat(false, 0)
	current_scene._set_team(1, 1)
	current_scene._refresh_teams()
	await _picture("lobby")
	current_scene._on_start_pressed()
	await _frames(3)
	var scene := current_scene
	_check("one on each side", scene.name == "MatchScene" and scene._slots.size() == 2
			and scene._slots[0].team == 0 and scene._slots[1].team == 1
			and scene._home_club == f.home and scene._away_club == f.away)
	scene._open_menu()
	var menu: Node = scene.get_node("%MatchMenu")
	_check("the menu has the home team", menu.get_node("%Team").text == f.home.club_name)
	menu.get_node("%OtherTeamButton").pressed.emit()
	_check("and the away team", menu.get_node("%Team").text == f.away.club_name
			and menu.get_node("%Bench")._squad == scene._squads[1])
	menu.get_node("%BenchButton").pressed.emit()
	await _picture("match-menu")
	menu.close()
	root.get_node("MatchEngine").report_play_result(MatchSimulator.simulate(f.home, f.away, 1))
	_check("then only Cara is left", career.seat == 2 and f.played and f.report != null)
	scene._leave()
	await _frames(3)
	await _take_turn(current_scene)
	current_scene.get_node("%OverviewPanel/%Simulate").pressed.emit()
	await _week_after(week)
	_check("and the week moves on", career.current_round == week + 1)
	_finished += 1


func _check_watching_each_other() -> void:
	_go_to_meeting(true)
	var hub := await _open_hub()
	await _take_turn(hub)
	hub.get_node("%OverviewPanel/%Simulate").pressed.emit()
	await _frames(2)
	await _take_turn(hub)
	hub.get_node("%OverviewPanel/%Watch").pressed.emit()
	await _frames(3)
	var scene := current_scene
	_check("they watch together, each making their own changes", scene._watched and scene._slots.is_empty()
			and not scene._squads[0].has_assistant and not scene._squads[1].has_assistant)
	scene._leave()
	await _frames(3)
	_check("a match left early doesn't count", _career().seat == 1
			and not _careers.managed_fixture().played and current_scene.get_node("%Handover").visible)
	_finished += 1


func _check_season_end() -> void:
	var career := _new_career()
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_careers._set_career(career)
	var season := career.season
	var hub := await _open_hub()
	for seat in 3:
		_check("the season waits", career.season == season and career.seat == seat)
		await _take_turn(hub)
		hub.get_node("%OverviewPanel/%NextSeason").pressed.emit()
		await _frames(2)
	_check("until all three are ready", career.season == season + 1 and career.seat == 0
			and hub.get_node("%Handover").visible and not career.managers[0].is_ready)
	_finished += 1


func _check_leaving() -> void:
	var hub := await _open_hub()
	var career := _career()
	await _take_turn(hub)
	hub.get_node("%OverviewPanel/%Simulate").pressed.emit()
	await _frames(2)
	_careers.remove_manager(1)   # Ben, whose turn it is
	await _frames(2)
	_check("the turn goes to whoever is left", career.managers.size() == 2
			and career.managers[career.seat].manager_name == "Cara" and hub.get_node("%Handover").visible)
	_careers.remove_manager(1)
	await _frames(2)
	_check("one manager carries on alone", career.managers.size() == 1 and not career.managers[0].is_ready
			and hub.get_node("%OverviewPanel/%Simulate").text != "Finish my week")
	var week := career.current_round
	_careers.simulate_round()
	await _week_after(week)
	_check("as before", career.current_round == week + 1)
	_finished += 1


# ── Getting about ─────────────────────────────────────────────────────────────

func _career() -> Career:
	return _careers.active_career


func _new_career() -> Career:
	var career := CareerFactory.create("Glenvarra", 7, Career.PRO)
	Managers.rename(career, 0, "Ann")
	var others := LeagueRules.clubs_in(career, career.managed_club.division).filter(
			func(c: ClubData) -> bool: return c != career.managed_club)
	Managers.join(career, "Ben", others[0])
	Managers.join(career, "Cara", LeagueRules.clubs_in(career, 4)[0])
	return career


## A new shared career, in a week where Ann and Ben meet, or don't.
func _go_to_meeting(meet: bool) -> void:
	var career := _new_career()
	while (Managers.opponent_in(career, LeagueRules.club_fixture(career, career.managed_club,
			career.current_round), career.managed_club) != null) != meet:
		WeekRules.finish_week(career)
	career.managers.map(func(m: ManagerData) -> void: m.is_sacked = false)
	_careers._set_career(career)


func _open_hub() -> Node:
	_game.open_career_hub()
	await _frames(3)
	return current_scene


func _take_turn(hub: Node) -> void:
	hub.get_node("%Handover/%Take").pressed.emit()
	await _frames(2)


## Wait for the matches of the week to be worked out, on another thread.
func _week_after(week: int) -> void:
	var stop := Time.get_ticks_msec() + 20_000
	while _career().current_round == week and Time.get_ticks_msec() < stop:
		await process_frame
	await _frames(2)


func _picture(title: String) -> void:
	if _pictures == "":
		return
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png(_pictures.path_join(title + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
