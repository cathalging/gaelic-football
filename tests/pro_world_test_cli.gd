extends SceneTree
## Plays through ten seasons of a Pro World career with instant results, and checks the world
## stays sound: panels, contracts, values, league levels, saving. Prints how long a save takes
## and how the clubs drift. Exits 1 on any failure.
##
##   godot --headless --path . -s tests/pro_world_test_cli.gd

const SEASONS := 10

var _failures := 0
# Totals over every week played, for the report.
var _weeks := 0
var _injured := 0
var _condition := 0
var _low_morale := 0
var _factor_low := 1.0
var _factor_high := 1.0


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

	var club_weeks := float(_weeks * career.clubs.size())
	print("a club has %.1f injured and %.1f unhappy, and its starters' condition is %.0f" % [
			_injured / club_weeks, _low_morale / club_weeks, _condition / club_weeks / 15.0])
	print("match factor of one player: %.3f to %.3f" % [_factor_low, _factor_high])
	var asked := career.inbox.filter(func(m: InboxMessage) -> bool: return not m.choices.is_empty())
	print("inbox: %d messages, %d to answer. Latest: %s" % [career.inbox.size(), asked.size(),
			career.inbox[0].title])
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
		_count_squad_life(career)
		var signed := _new_signings(career)
		WeekRules.finish_week(career)
		var now := _new_signings(career)
		_check(signed.keys().all(func(id: int) -> bool: return now.get(id, signed[id]) == signed[id]),
				"nobody is sold on in the season they joined")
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
	var on_loan := 0
	var agreed := 0
	for club in career.clubs:
		on_loan += LoanRules.borrowed(club).size()
		agreed += club.squad.filter(func(p: PlayerData) -> bool: return p.next_club != 0).size()
	print("%d: %d on loan, %d agreed to move" % [career.season, on_loan, agreed])


## The club of everyone who joined it this season, and isn't for sale or on loan, by player id.
func _new_signings(career: Career) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	for club in career.clubs:
		for p in club.squad:
			if p.joined_season == career.season and not p.is_listed and p.loan_from == 0:
				out[p.id] = club.id
	return out


func _count_squad_life(career: Career) -> void:
	_weeks += 1
	for club in career.clubs:
		for i in club.squad.size():
			var p := club.squad[i]
			_injured += int(p.injury_weeks > 0)
			if i < 15:
				_condition += p.condition
				_check(p.injury_weeks == 0, "nobody starts injured")
			_low_morale += int(p.morale < 35)
	_factor_low = minf(_factor_low, SquadLife.match_factor(career.managed_club.squad[5]))
	_factor_high = maxf(_factor_high, SquadLife.match_factor(career.managed_club.squad[5]))


func _check_world(career: Career) -> void:
	var seen := {}
	for p in career.free_agents:
		seen[p.id] = true
	for number in range(1, career.leagues.size() + 1):
		_check(LeagueRules.clubs_in(career, number).size() == 10, "ten in each league")
	for club in career.clubs:
		_check(club.squad.size() >= 20 and club.squad.size() <= 33, "%d in a panel" % club.squad.size())
		_check(club.squad.filter(func(p: PlayerData) -> bool: return p.position == "GK").size() >= 2,
				"two keepers")
		_check(club.wage_budget > 0 and club.accounts != null and club.aim_position > 0, "budgets")
		var home := 0
		for f in LeagueRules.club_fixtures(career, club):
			home += int(f.home == club)
		_check(home == 9, "nine home matches")
		for p in club.squad:
			_check(not seen.has(p.id), "nobody is in two places")
			seen[p.id] = true
			_check(p.contract_until >= career.season and p.wage > 0, "everyone has a contract")
			_check(PlayerMarket.value(p, career.season) > 0, "everyone has a value")
			_check(p.condition == 100 and p.season_start_rating > 0, "everyone starts afresh")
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
	var broke := 0
	var fees := 0
	var spread: Array[float] = []
	for club in career.clubs:
		broke += int(club.balance < 0)
		if club.last_accounts != null:
			fees += club.last_accounts.fees
		spread.append(float(club.balance) / Finance.ordinary_wages(club.reputation))
	spread.sort()
	print("  %d free agents, %d clubs in debt, %s spent on players last season. Balances of %.0f to %.0f weeks' wages, median %.0f" % [
			career.free_agents.size(), broke, PlayerMarket.money_text(fees), spread[0], spread[-1], spread[35]])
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
