class_name QuickChampionship
extends RefCounted
## QuickChampionship — the All-Ireland championship on its own, outside the careers: pick a county and
## play from the provinces to the All-Ireland final.
##
## It is a county Career with `is_championship_only` set, so ChampionshipRules, the match and saving all
## work as they do there. The league is over before it starts, with instant results, because it decides
## who is seeded and who makes the All-Ireland series. Nothing else of a career happens between
## rounds: nobody tires, gets injured or loses form, there is no board, and no year after it.


## A new championship, at the first match of the named county.
static func create(county: String, career_seed: int) -> Career:
	var career := CareerFactory.create(county, career_seed, Career.COUNTY, true)
	career.inbox.clear()   # the board has nothing to ask
	while LeagueRules.club_fixture(career, career.managed_club, career.current_round) == null \
			or career.current_round < first_week(career):
		finish_round(career)
	return career


## The week the provinces start.
static func first_week(career: Career) -> int:
	return ChampionshipRules.week_of(career, 0)


## Give every match of the round without a result an instant one, and make the next draw.
static func finish_round(career: Career) -> void:
	var is_championship := career.current_round >= first_week(career)
	for f in career.fixtures:
		if f.round_number != career.current_round:
			continue
		if not f.played:
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed, ChampionshipRules.ending_of(f))
			f.played = true
		if is_championship:
			WeekRules.file_report(career, f)
		else:   # so that the best players are those of the championship
			f.result.erase("report")
	LeagueRules.add_fixtures_after(career, career.current_round)
	career.current_round += 1
	career.current_day = Calendar.day_of(career, career.current_round)


## The county's matches so far and the next one, in order.
static func own_matches(career: Career) -> Array[FixtureData]:
	return LeagueRules.club_fixtures(career, career.managed_club).filter(
			func(f: FixtureData) -> bool: return f.cup != "")


## Whether the county has no more to play, though the championship may go on.
static func is_out(career: Career) -> bool:
	return LeagueRules.is_season_over(career) or ChampionshipRules.is_out(career, career.managed_club)


## The titles the county has won, for the middle of a sentence.
static func titles(career: Career) -> Array[String]:
	var out: Array[String] = []
	for cup: String in [ChampionshipRules.ALL_IRELAND, ChampionshipRules.TAILTEANN]:
		if ChampionshipRules.winner(career, cup) == career.managed_club:
			out.append("the %s" % cup)
	var province := CountyWorld.province_of(career.managed_club)
	if ChampionshipRules.winner(career, province) == career.managed_club:
		out.append("the %s championship" % province)
	return out


## Where it stands, for the button that carries on with it: "Munster semi-final v Cork".
static func progress_text(career: Career) -> String:
	if LeagueRules.is_season_over(career):
		return "finished: %s" % CountyBoard.reached_text(CountyBoard.reached(career, career.managed_club))
	var f := LeagueRules.club_fixture(career, career.managed_club, career.current_round)
	if f == null:
		return "out of the championship" if is_out(career) \
				else LeagueRules.round_name(career, career.current_round)
	return "%s v %s" % [f.competition, f.away.club_name if f.home == career.managed_club else f.home.club_name]


## What a county can hope for, by its place among them all.
static func prospects(county: ClubData, all: Array[ClubData]) -> String:
	var better := all.filter(func(c: ClubData) -> bool: return c.strength > county.strength).size()
	if better < 4:
		return "One of the favourites for the All-Ireland."
	if better < 8:
		return "Good enough for the last eight, and a good day away from more."
	if better < 16:
		return "An outsider. Expect to be in the All-Ireland series, with stronger teams all around you."
	if better < 24:
		return "Likely to be in the Tailteann Cup, unless you surprise somebody in the province."
	return "Rank outsiders. Any win is a good one."
