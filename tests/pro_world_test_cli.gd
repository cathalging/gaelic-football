extends SceneTree
## Plays through ten seasons of a Pro World career with instant results, and checks the world
## stays sound: panels, contracts, values, league levels, saving. Prints how long a save takes
## and how the clubs drift. Exits 1 on any failure.
##
##   godot --headless --path . -s tests/pro_world_test_cli.gd

const SEASONS := 10

var _failures := 0


func _initialize() -> void:
	var start := Time.get_ticks_msec()
	var career := CareerFactory.create("Glenvarra", 7, Career.PRO)
	print("created in %d ms" % (Time.get_ticks_msec() - start))
	_check(career.clubs.size() == 70 and career.leagues.size() == 7, "70 clubs in 7 leagues")
	_check(CareerStore.to_text(career) == CareerStore.to_text(
			CareerFactory.create("Glenvarra", 7, Career.PRO)), "same seed gives the same world")
	var names := {}
	for club in career.clubs:
		names[club.club_name] = true
		names[club.short_name] = true
	_check(names.size() == 140, "every club has its own name and short name")
	_check_world(career)
	_report(career)
	for _season in SEASONS:
		_play_season(career)
		CareerFactory.start_next_season(career)
		_check_world(career)
	_report(career)

	start = Time.get_ticks_msec()
	var text := CareerStore.to_text(career)
	var written := Time.get_ticks_msec()
	var loaded := CareerStore.from_text(text)
	print("save: %d KB, written in %d ms, read in %d ms" % [text.length() / 1024,
			written - start, Time.get_ticks_msec() - written])
	_check(loaded != null and CareerStore.to_text(loaded) == text, "save and load")
	print("pro world test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


func _play_season(career: Career) -> void:
	while not LeagueRules.is_season_over(career):
		for f in career.fixtures:
			if f.round_number == career.current_round:
				f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed)
				f.result.erase("events")
				f.played = true
		LeagueRules.add_fixtures_after(career, career.current_round)
		career.current_round += 1
	for number in range(1, career.leagues.size() + 1):
		for row in LeagueRules.table(career, number):
			_check(row.played == 18, "everyone plays 18")
		_check(LeagueRules.champion(career, number) != null, "every league has a champion")
	var seeds := CupRules.seeds(career)
	_check(seeds.size() == 8 and LeagueRules.champion(career, 7) in seeds, "eight in the cup")
	_check(CupRules.fixtures(career, 0).size() == 4 and CupRules.fixtures(career, 1).size() == 2
			and CupRules.fixtures(career, 2).size() == 1, "three cup rounds")
	_check(CupRules.winner(career) in seeds, "the cup has a winner")
	_check(career.current_round == 22, "21 weeks")


func _check_world(career: Career) -> void:
	for number in range(1, career.leagues.size() + 1):
		_check(LeagueRules.clubs_in(career, number).size() == 10, "ten in each league")
	for club in career.clubs:
		_check(club.squad.size() == 26, "full panel")
		var home := 0
		for f in LeagueRules.club_fixtures(career, club):
			home += int(f.home == club)
		_check(home == 9, "nine home matches")
		for i in SquadRules.STARTERS:
			_check(club.squad[i].position == SquadRules.LINE_UP[i], "%s line-up" % club.club_name)
		for p in club.squad:
			_check(p.contract_until >= career.season and p.wage > 0, "everyone has a contract")
			_check(PlayerMarket.value(p, career.season) > 0, "everyone has a value")
			_check(p.age < PlayerGrowth.RETIRES_AT, "nobody plays on for ever")


func _report(career: Career) -> void:
	var lines: Array[String] = []
	for number in range(1, career.leagues.size() + 1):
		var ratings: Array[int] = []
		var gap := 0
		for club in LeagueRules.clubs_in(career, number):
			ratings.append(SquadRules.team_rating(club))
			gap += SquadRules.team_rating(club) - club.strength
		ratings.sort()
		lines.append("%s %d-%d (%+.1f on strength)" % [LeagueRules.league(career, number).league_name,
				ratings[0], ratings[-1], gap / 10.0])
	print("%d: %s" % [career.season, ", ".join(lines)])
	var best := career.clubs[0].squad[0]
	for club in career.clubs:
		for p in club.squad:
			if PlayerMarket.value(p, career.season) > PlayerMarket.value(best, career.season):
				best = p
	var wages := 0
	for p in career.clubs[0].squad:
		wages += p.wage
	print("  dearest: %s, %d, rated %d, %s, %s a week. %s wages %s a week" % [best.display_name,
			best.age, SquadRules.natural_rating(best),
			PlayerMarket.money_text(PlayerMarket.value(best, career.season)),
			PlayerMarket.money_text(best.wage), career.clubs[0].club_name,
			PlayerMarket.money_text(wages)])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
