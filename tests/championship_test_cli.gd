extends SceneTree
## Plays championships on their own (QuickChampionship) from every county, checks each bracket, saving and
## coming back, and goes through the screens with a match played by the AI.
## Run: godot --headless --fixed-fps 60 --path . -s tests/championship_test_cli.gd
## Exits with code 1 if any check fails.

const CUPS: Array[String] = ["Connacht", "Leinster", "Munster", "Ulster", "All-Ireland", "Tailteann Cup"]

var _failures := 0
var _replays := 0
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	root.size = Vector2i(1920, 1080)
	var all := CountyWorld.clubs()
	for i in range(0, all.size(), 3):
		_play_through(all[i].club_name, 100 + i, i == 0)
	_play_with_friends()
	_check("every final but the Tailteann Cup's was replayed (%d)" % _replays, _replays >= 5)
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(_careers.CHAMPIONSHIP_PATH)
	await _test_screens()
	await _test_friends_here()
	if kept.is_empty():
		_careers.delete_save(_careers.CHAMPIONSHIP_PATH)
	else:
		FileAccess.open(_careers.CHAMPIONSHIP_PATH, FileAccess.WRITE).store_buffer(kept)
	print("Championship checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## With `level_finals`, every final that can be replayed is level after extra time, which is rare otherwise.
func _play_through(county: String, career_seed: int, level_finals: bool) -> void:
	var career := QuickChampionship.create(county, career_seed)
	_check("%s start at a match" % county, LeagueRules.club_fixture(career, career.managed_club, career.current_round) != null)
	_check("%s start in the championship" % county, career.current_round >= QuickChampionship.first_week(career))
	while not LeagueRules.is_season_over(career):
		_check_brackets(career, false)
		if career.current_round % 4 == 0:   # as after a break
			var again := CareerStore.from_text(CareerStore.to_text(career))
			_check("%s come back the same" % county, again != null and again.is_championship_only
					and CareerStore.to_text(again) == CareerStore.to_text(career))
			career = again
		var was_out := QuickChampionship.is_out(career)
		_check("%s have no match once they are out" % county, not was_out
				or LeagueRules.club_fixture(career, career.managed_club, career.current_round) == null)
		for f in career.fixtures:
			if level_finals and f.round_number == career.current_round and ChampionshipRules.can_be_replayed(f):
				f.result = {"home_score": {"goals": 1, "points": 15}, "away_score": {"goals": 2, "points": 12},
						"extra_time": true}
				f.played = true
		WeekRules.finish_week(career)
	_check_brackets(career, true)
	_replays += career.fixtures.filter(func(f: FixtureData) -> bool: return f.is_replay).size()
	for cup in CUPS:
		_check("%s, %s has a winner" % [county, cup], ChampionshipRules.winner(career, cup) != null)
	_check("%s are out at the end" % county, QuickChampionship.is_out(career))
	_check("%s play in the summer" % county, QuickChampionship.own_matches(career).size() >= 3)


## Every match has a place in its bracket, and no round has more than there is room for.
func _check_brackets(career: Career, is_over: bool) -> void:
	for cup in CUPS:
		var shown := 0
		for column in ChampionshipBracket.rounds(career, cup):
			shown += column.matches.size() + column.replays.size()
			_check("%s %s has %d matches, not %d" % [cup, column.title, column.size, column.matches.size()],
					column.matches.size() == column.size or (column.matches.is_empty() and not is_over))
		_check("every %s match is shown" % cup, shown == career.fixtures.filter(
				func(f: FixtureData) -> bool: return f.cup == cup).size())


## Four people to the end, by the rules alone: each round waits for those with a match and nobody else.
func _play_with_friends() -> void:
	var career := QuickChampionship.gather("Kerry", 5, "Ann")
	_check("friends gather before the first match", career.is_gathering and career.current_round == QuickChampionship.first_week(career)
			and not DecisionRules.set_ready(career, true))
	for county: String in ["Wicklow", "Antrim", "Dublin"]:
		_check("%s can be taken" % county, Managers.join(career, "", _county(career, county)) != -1)
	_check("but not twice", Managers.join(career, "", _county(career, "Dublin")) == -1)
	career.seat = 1
	_check("a county can be changed", QuickChampionship.change_county(career, _county(career, "Cork"))
			and career.managers[1].club.club_name == "Cork" and not QuickChampionship.change_county(career, _county(career, "Kerry")))
	career.seat = 0
	QuickChampionship.begin(career)
	_check("nor after the start", not QuickChampionship.change_county(career, _county(career, "Mayo")))
	while not LeagueRules.is_season_over(career):
		var playing := career.managers.filter(func(m: ManagerData) -> bool:
			return LeagueRules.club_fixture(career, m.club, career.current_round) != null)
		_check("the round waits for those who play", career.managers.all(func(m: ManagerData) -> bool:
			return m.is_ready == (not playing.is_empty() and m not in playing)))
		WeekRules.finish_week(career)
	_check("nobody is ready at the end", not career.managers.any(func(m: ManagerData) -> bool: return m.is_ready))
	_check("no county that is out can be taken", Managers.problem(career, _county(career, "Mayo")) != "")
	var again := QuickChampionship.gather_again(career, 9)
	_check("they can play another together", again.is_gathering and again.managers.map(Managers.called) == career.managers.map(Managers.called)
			and range(4).all(func(i: int) -> bool: return again.managers[i].club.club_name == career.managers[i].club.club_name))


func _county(career: Career, named: String) -> ClubData:
	return career.clubs.filter(func(c: ClubData) -> bool: return c.club_name == named)[0]


## Two people at one computer, through the screens, to the end.
func _test_friends_here() -> void:
	_game.open_championship_start()
	await _frames(4)
	await _pick("Kerry")
	current_scene.get_node("%WithFriends").pressed.emit()
	await _frames(4)
	if _careers.active_career == null or not _careers.active_career.is_gathering:   # asked twice
		current_scene.get_node("%WithFriends").pressed.emit()
		await _frames(4)
	var career: Career = _careers.active_career
	var page := current_scene
	var friends: Node = page.get_node("%Friends")
	_check("friends gather on their page", career.is_gathering and friends.visible and page.get_node("%Onward").visible
			and not page.get_node("%Play").visible)
	friends.get_node("%NewName").text = "Ben"
	friends.get_node("%Add").pressed.emit()
	await _frames(2)
	_check("a friend is added", career.managers.size() == 2 and career.managers[1].manager_name == "Ben")
	_careers.show_person(1)
	_careers.change_county(_county(career, "Cork").id)
	await _frames(2)
	_check("and changes county", page.get_node("%County").text == "Cork")
	page.get_node("%Onward").pressed.emit()
	await _settle()
	_check("the championship starts", not career.is_gathering and _careers.can_kick_off())
	var presses := 0
	var has_met := false
	var has_shared := false
	while not LeagueRules.is_season_over(career) and presses < 60:
		presses += 1
		var f: FixtureData = _careers.managed_fixture()
		if f == null:
			_check("with no match, somebody can go on", page.get_node("%Onward").visible and not page.get_node("%Play").visible)
			page.get_node("%Onward").pressed.emit()
			await _settle()
			continue
		_check("whoever has a match is shown", not f.played and page.get_node("%Play").visible
				and page.get_node("%County").text == career.managed_club.club_name)
		var is_meeting := Managers.opponent_in(career, f, career.managed_club) != null
		if (is_meeting and has_met) or (not is_meeting and has_shared):
			_careers._kick_off()
			root.get_node("MatchEngine").report_play_result(MatchSimulator.simulate(f.home, f.away, f.match_seed, ChampionshipRules.ending_of(f)))
			_careers.resume_background()
			await _settle()
			continue
		has_met = has_met or is_meeting
		has_shared = has_shared or not is_meeting
		page.get_node("%Play").pressed.emit()
		await _frames(4)
		_check("everybody here can join in", current_scene.name == "MatchSetup")
		current_scene._join_seat(true, 0)
		_check("on their side", is_meeting or current_scene._seats[0].team == int(f.away == career.managed_club))
		current_scene._join_seat(false, 0)
		current_scene._start_multi()
		await _frames(20)
		var config: MatchConfig = _game.match_config
		_check("the match has both", config.slots.size() == 2 and config.both_managed == is_meeting)
		root.get_node("MatchEngine").report_play_result(MatchSimulator.simulate(f.home, f.away, 4, config.ending))
		_game.leave_match()
		await _settle()
		page = current_scene
		_check("it counts", f.played and f.report != null)
	_check("friends get to the end", LeagueRules.is_season_over(career) and page.get_node("%Again").visible)
	_check("having met each other", has_met and has_shared)
	page.get_node("%Again").pressed.emit()
	await _settle()
	career = _careers.active_career
	_check("and gather again", career.is_gathering and career.managers.size() == 2 and page.get_node("%Friends").visible)
	var saved: SaveSummary = _careers.saved_championship()
	_check("the save names both counties", saved.club == "Kerry and Cork" and saved.progress == "ready to start")
	_careers.remove_manager(1)
	_careers.begin_championship()
	await _settle()
	_check("one can go on alone", not _careers.is_shared() and page.get_node("%Play").visible)
	_game.return_to_main_menu()
	await _frames(4)


func _test_screens() -> void:
	if FileAccess.file_exists(_careers.CHAMPIONSHIP_PATH):
		DirAccess.remove_absolute(_careers.CHAMPIONSHIP_PATH)
	_game.open_championship_start()
	await _frames(4)
	_check("nothing to carry on with", not current_scene.get_node("%Continue").visible)
	await _pick("Kerry")
	current_scene.get_node("%Start").pressed.emit()
	await _frames(4)
	var career: Career = _careers.active_career
	_check("the championship opens", career != null and career.is_championship_only
			and current_scene.get_node("%Play").visible)
	_check("it isn't among the careers", _careers.saves().all(func(s: SaveSummary) -> bool:
		return s.path != _careers.CHAMPIONSHIP_PATH))

	# A match watched to the end counts, and comes back here.
	current_scene.get_node("%Watch").pressed.emit()
	await _frames(20)
	_check("the match opens", _game.current_state == _game.State.MATCH)
	var result := MatchSimulator.simulate(_game.match_config.home_club, _game.match_config.away_club, 4,
			_game.match_config.ending)
	var week := career.current_round
	root.get_node("MatchEngine").report_play_result(result)
	_game.leave_match()
	await _settle()
	_check("a played round is over", career.current_round == week + 1)
	_check("its report is kept", QuickChampionship.own_matches(career)[0].report != null)

	# Leave, and carry on.
	current_scene.get_node("%Menu" if current_scene.has_node("%Menu") else "Margin/Page/Left/Menu").pressed.emit()
	await _frames(4)
	_careers.active_career = null
	_game.open_championship_start()
	await _frames(4)
	_check("it can be carried on with", current_scene.get_node("%Continue").visible
			and root.gui_get_focus_owner() == current_scene.get_node("%Continue"))
	await _pick("Leitrim")
	var start: Button = current_scene.get_node("%Start")
	start.pressed.emit()
	await _frames(4)
	_check("giving up a championship is asked twice", current_scene.has_node("%Continue"))
	current_scene.get_node("%Continue").pressed.emit()
	await _frames(4)
	career = _careers.active_career
	_check("back where it was", career.managed_club.club_name == "Kerry" and career.current_round == week + 1)

	# On to the end, one press at a time.
	var presses := 0
	var is_simulated := false
	while not LeagueRules.is_season_over(career) and presses < 30:
		presses += 1
		if not is_simulated and _careers.can_kick_off():   # one with the full simulator is enough
			is_simulated = true
			current_scene.get_node("%Simulate").pressed.emit()
			await _settle()
			continue
		var f: FixtureData = _careers.managed_fixture()
		if f != null:
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed, ChampionshipRules.ending_of(f))
			f.played = true
			_careers._prepare_round()
			await _settle()
		else:
			current_scene.get_node("%Onward").pressed.emit()
			await _frames(3)
		_check("something has the focus", root.gui_get_focus_owner() != null)
	_check("it comes to an end", current_scene.get_node("%Again").visible)
	current_scene.get_node("%Again").pressed.emit()
	await _frames(4)
	_check("and starts again", _careers.active_career != career and current_scene.get_node("%Play").visible)
	_game.return_to_main_menu()
	await _frames(4)


func _pick(county: String) -> void:
	for button: Button in current_scene.get_node("%Counties").find_children("*", "Button", true, false):
		if button.text.begins_with(county):
			button.pressed.emit()
	await _frames(2)


func _settle() -> void:
	await _frames(4)
	while _careers.is_closing_round():
		await process_frame
	await _frames(4)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("FAILED: %s" % what)
