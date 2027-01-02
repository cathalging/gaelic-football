class_name QuickChampionship
extends RefCounted
## QuickChampionship — the All-Ireland championship on its own, outside the careers: pick a county and
## play from the provinces to the All-Ireland final.
##
## It is a county Career with `is_championship_only` set, so ChampionshipRules, the match and saving all
## work as they do there. The league is over before it starts, with instant results, because it decides
## who is seeded and who makes the All-Ireland series. Nothing else of a career happens between
## rounds: nobody tires, gets injured or loses form, there is no board, and no year after it.
##
## Friends can play in one, each with a county of their own, as the managers of a shared career do (see
## Managers). It starts with everybody gathering (Career.is_gathering). Then a round waits only for
## those with a match in it: ManagerData.is_ready is set for the rest. When nobody has one, it goes on
## once everybody has seen where they stand.


## A new championship, at the first match of the named county.
static func create(county: String, career_seed: int) -> Career:
	var career := CareerFactory.create(county, career_seed, Career.COUNTY, true)
	career.inbox.clear()   # the board has nothing to ask
	begin(career)
	return career


## A new championship for friends, who can join it until begin().
static func gather(county: String, career_seed: int, person: String) -> Career:
	var career := CareerFactory.create(county, career_seed, Career.COUNTY, true)
	career.inbox.clear()
	while career.current_round < first_week(career):
		finish_round(career)
	career.is_gathering = true
	Managers.rename(career, 0, person)
	return career


## Another one with the same people and counties as one that is over. They keep their places.
static func gather_again(old: Career, career_seed: int) -> Career:
	var career := gather(old.managers[0].club.club_name, career_seed, Managers.name_of(old, 0))
	for i in range(1, old.managers.size()):
		var club := career.clubs[old.clubs.find(old.managers[i].club)]   # the same list every time
		Managers.join(career, Managers.name_of(old, i), club)
	return career


## On to the first round with a match for anybody.
static func begin(career: Career) -> void:
	career.is_gathering = false
	while career.current_round < first_week(career) or not has_match(career):
		finish_round(career)
	_start_round(career)


## Whether anybody has a match in this round.
static func has_match(career: Career) -> bool:
	return career.managers.any(func(m: ManagerData) -> bool: return _match_of(career, m) != null)


static func _match_of(career: Career, m: ManagerData) -> FixtureData:
	return LeagueRules.club_fixture(career, m.club, career.current_round)


static func _start_round(career: Career) -> void:
	for m in career.managers:
		m.is_ready = false
	rest_those_without_a_match(career)


## The round doesn't wait for people who have no match in it, or whose match is over, as long as it waits
## for somebody.
static func rest_those_without_a_match(career: Career) -> void:
	var needed := career.managers.filter(func(m: ManagerData) -> bool:
		var f := _match_of(career, m)
		return f != null and not f.played)
	if career.is_gathering or needed.is_empty():
		return
	for m in career.managers:
		if m not in needed:
			m.is_ready = true


## Why somebody can't play with a county, or "" if they can.
static func problem(career: Career, county: ClubData) -> String:
	return "%s are out of the championship." % county.club_name \
			if not career.is_gathering and has_lost(career, county) else ""


## A county a person takes over plays the usual way, for them to use as they like.
static func take_over(career: Career, county: ClubData) -> void:
	county.tactics = TacticsData.new()
	SquadRules.pick_best(county)
	rest_those_without_a_match(career)


## Somebody changes their mind about their county, before the start. Returns false if they can't.
static func change_county(career: Career, county: ClubData) -> bool:
	if not career.is_gathering or county == null or Managers.is_run_by_a_person(career, county):
		return false
	ClubStyles.give(career.managed_club)
	SquadRules.pick_best(career.managed_club)
	career.managed_club = county
	take_over(career, county)
	return true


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
	_start_round(career)


## The county's matches so far and the next one, in order.
static func own_matches(career: Career) -> Array[FixtureData]:
	return LeagueRules.club_fixtures(career, career.managed_club).filter(
			func(f: FixtureData) -> bool: return f.cup != "")


## Whether the county has no more to play, though the championship may go on.
static func is_out(career: Career) -> bool:
	return has_lost(career, career.managed_club)


static func has_lost(career: Career, county: ClubData) -> bool:
	return LeagueRules.is_season_over(career) or ChampionshipRules.is_out(career, county)


## How somebody stands, in a few words for the list of friends.
static func standing(career: Career, county: ClubData) -> String:
	if career.is_gathering:
		return ""
	if LeagueRules.is_season_over(career) or ChampionshipRules.is_out(career, county):
		return CountyBoard.reached_text(CountyBoard.reached(career, county))
	var f := LeagueRules.club_fixture(career, county, career.current_round)
	if f == null:
		return "Waiting for a later round"
	var text := "%s v %s" % [f.competition, (f.away if f.home == county else f.home).club_name]
	return text if not f.played else "%s: %s" % [text, "won" if LeagueRules.winner(f) == county
			else "drew" if LeagueRules.winner(f) == null else "lost"]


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
	if career.is_gathering:
		return "ready to start"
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
