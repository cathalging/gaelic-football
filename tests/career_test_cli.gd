extends SceneTree
## Plays through two seasons of a Manager Career with quick made-up results, and checks the
## fixtures, tables, finals, promotion and saving. Then simulates one real round through
## RoundSimulator, pausing it part way. Exits 1 on any failure.
##
##   godot --headless --path . -s tests/career_test_cli.gd

var _failures := 0


func _initialize() -> void:
	var career := CareerFactory.create("Kerry", 42)
	_check(career.clubs.size() == 32 and career.managed_club.club_name == "Kerry", "32 counties")
	_check(CareerStore.to_text(career) == CareerStore.to_text(CareerFactory.create("Kerry", 42)),
			"same seed gives the same career")
	for club in career.clubs:
		_check(_line_up_is_valid(club), "%s line-up" % club.club_name)
	_test_tactics()
	_test_old_saves()
	_test_decisions(career)
	for _season in 2:
		_play_season(career)
	_check(career.history.size() == 2 and career.season == CareerFactory.FIRST_SEASON + 2, "history")
	_check(CareerStore.from_text("{") == null and CareerStore.from_text("{\"version\":1}") == null
			and CareerStore.from_text("{\"version\":2}\n{}") == null and CareerStore.from_text("{\"version\":99}\n{}") == null,
			"a damaged save is refused")
	_test_round_simulator(career)
	print("career test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


## A career saved by every earlier version must still load, with nothing lost.
func _test_old_saves() -> void:
	var file := FileAccess.open_compressed("res://tests/saves/county_v1.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	var career := CareerStore.from_text(file.get_as_text())
	_check(career != null, "a version 1 save loads")
	if career == null:
		return
	_check(career.current_round == 4 and career.managed_club.club_name == "Kerry"
			and career.managed_club.squad[3].display_name == "Keeper Of Saves", "its progress is kept")
	_check(career.world == Career.COUNTY and career.leagues.size() == 4
			and career.managed_club.id == 1 and career.next_club_id == 33, "leagues and ids are added")
	_check(LeagueRules.table(career, 1)[0].played == 3, "its results still count")
	for p in career.managed_club.squad:
		_check(p.potential >= SquadRules.natural_rating(p), "players get a potential")
	_play_season(career)


func _test_decisions(career: Career) -> void:
	var club := career.managed_club
	var a := club.squad[2]
	var b := club.squad[20]
	_check(DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club,
			[a.id, b.id])) and club.squad[2] == b and club.squad[20] == a, "a swap decision")
	var before := CareerStore.to_text(career)
	for bad: ManagerDecision in [
		ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club, [a.id, 999999]),
		ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club, [a.id]),
		ManagerDecision.make(DecisionRules.SET_TACTIC, club, [0, 7]),
		ManagerDecision.make("nonsense", club),
	]:
		_check(not DecisionRules.apply(career, bad), "a bad %s decision is refused" % bad.kind)
	_check(CareerStore.to_text(career) == before, "and changes nothing")
	DecisionRules.apply(career, ManagerDecision.make(DecisionRules.PICK_BEST, club))


func _test_tactics() -> void:
	var fresh := TacticsData.new()
	for choice in TacticsChoices.CHOICES.size():
		var tactics := TacticsData.new()
		TacticsChoices.apply(tactics, choice, TacticsChoices.MIDDLE)
		for field: String in TacticsChoices.CHOICES[choice]["values"]:
			_check(tactics.get(field) == fresh.get(field), "%s middle option is the default" % field)
		for option in 3:
			TacticsChoices.apply(tactics, choice, option)
			_check(TacticsChoices.current(tactics, choice) == option, "tactics option reads back")


func _play_season(career: Career) -> void:
	if career.current_round == 1:
		_check_fixtures(career)
	while not LeagueRules.is_season_over(career):
		for f in career.fixtures:
			if f.round_number == career.current_round:
				f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed)
				f.played = true
		LeagueRules.add_fixtures_after(career, career.current_round)
		career.current_round += 1
	for division in range(1, 5):
		var rows := LeagueRules.table(career, division)
		var points := 0
		for row in rows:
			points += row.league_points()
			_check(row.played == 7, "everyone plays 7")
		_check(points == 56, "two points a match")
		_check(LeagueRules.champion(career, division) in [rows[0].club, rows[1].club], "champion")

	var text := CareerStore.to_text(career)
	var loaded := CareerStore.from_text(text)
	_check(loaded != null and CareerStore.to_text(loaded) == text, "save and load")
	_check(loaded.fixtures[0].home in loaded.clubs, "clubs are still shared after loading")

	var ids := career.next_player_id
	CareerFactory.start_next_season(career)
	for division in range(1, 5):
		_check(LeagueRules.clubs_in(career, division).size() == 8, "eight in each division")
	for club in career.clubs:
		_check(club.squad.size() == 26, "full panel")
	_check(career.next_player_id > ids, "youngsters replace retired players")


func _check_fixtures(career: Career) -> void:
	_check(career.fixtures.size() == 4 * 28, "28 league matches a division")
	for club in career.clubs:
		var opponents := {}
		var rounds := {}
		var home := 0
		for f in LeagueRules.club_fixtures(career, club):
			opponents[f.away if f.home == club else f.home] = true
			rounds[f.round_number] = true
			home += int(f.home == club)
		_check(opponents.size() == 7 and rounds.size() == 7 and not opponents.has(club),
				"everyone once, one a round")
		_check(home == 3 or home == 4, "home and away balance (%d)" % home)


func _test_round_simulator(career: Career) -> void:
	var f := career.fixtures[0]
	var simulator := RoundSimulator.new()
	simulator.add(f)
	simulator.resume()
	OS.delay_msec(500)
	simulator.pause()
	var reached := simulator.progress()
	_check(reached > 0.0 and reached < 1.0, "pause part way")
	OS.delay_msec(100)
	_check(simulator.progress() == reached, "stays paused")
	simulator.resume()
	while not simulator.is_done():
		OS.delay_msec(20)
	simulator.apply()
	_check(f.played and MatchReport.same_result(f.result, MatchRunner.simulate(f.home, f.away, f.match_seed)),
			"background result matches a direct one")


func _line_up_is_valid(club: ClubData) -> bool:
	for i in SquadRules.STARTERS:
		if club.squad[i].position != SquadRules.LINE_UP[i]:
			return false
	return true


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
