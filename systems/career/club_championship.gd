class_name ClubChampionship
extends RefCounted
## ClubChampionship — the autumn of a county career: when the county season is over, the clubs of
## each managed county play for its title. Two groups of four, then semi-finals and a final. The
## champions go on to ProvincialClubs, whose weeks count as rounds here. Pure functions over a Career.
##
## Fixtures belong to no league (division 0) and FixtureData.cup is name_in(county). The knockout
## matches finish on the day, with extra time and then penalties.

const GROUP_ROUNDS := 3
## Rounds inside the county. Any after them are ProvincialClubs'.
const COUNTY_ROUNDS := 5
const ROUND_NAMES: Array[String] = ["Club championship round 1", "Club championship round 2",
		"Club championship round 3", "Club semi-finals", "Club finals"]
const SHORT_NAMES: Array[String] = ["Round 1", "Round 2", "Round 3", "Semi-finals", "Final"]
## What FixtureData.cup of every match between clubs ends with.
const SUFFIX := " Club Championship"
const _SEMI_FINALS := 4
const _FINAL := 5
## Who meets in each round of a group of four, by place in it. The first is at home.
const _PAIRS: Array[Array] = [[[0, 1], [2, 3]], [[3, 0], [1, 2]], [[0, 2], [1, 3]]]


# ── The weeks ──────────────────────────────────────────────────────────────────

static func rounds(career: Career) -> int:
	return 0 if career.county_clubs.is_empty() else COUNTY_ROUNDS + ProvincialClubs.rounds(career)


## Which round is played in a week: 1 to rounds(), or 0 outside the championship.
static func round_at(career: Career, week: int) -> int:
	var number := week - LeagueRules.main_season_end(career)
	return number if number >= 1 and number <= rounds(career) else 0


static func is_on(career: Career) -> bool:
	return round_at(career, career.current_round) > 0


static func round_name(number: int) -> String:
	return (ROUND_NAMES + ProvincialClubs.ROUND_NAMES)[number - 1]


static func short_name(number: int) -> String:
	return (SHORT_NAMES + ProvincialClubs.SHORT_NAMES)[number - 1]


# ── Questions ──────────────────────────────────────────────────────────────────

## The name of a county's championship, which is FixtureData.cup of its matches.
static func name_in(county: ClubData) -> String:
	return county.club_name + SUFFIX


static func is_club_match(f: FixtureData) -> bool:
	return f.cup.ends_with(SUFFIX)


## A county's matches this season, or in one round.
static func fixtures(career: Career, county: ClubData, number: int = 0) -> Array[FixtureData]:
	var first := LeagueRules.main_season_end(career)
	return career.fixtures.filter(func(f: FixtureData) -> bool:
		return f.cup == name_in(county) and (number == 0 or f.round_number == first + number))


## What somebody in a county sees of a round, wherever it is played.
static func seen_from(career: Career, county: ClubData, number: int) -> Array[FixtureData]:
	return fixtures(career, county, number) if number <= COUNTY_ROUNDS \
			else ProvincialClubs.seen_from(career, county, number - COUNTY_ROUNDS)


## The four clubs of a group (0 or 1), or none before the draw.
static func group(career: Career, county: ClubData, number: int) -> Array[ClubData]:
	var matches := fixtures(career, county).filter(func(f: FixtureData) -> bool: return not f.is_final)
	if matches.is_empty():
		return []
	# The first group is one club and everybody it meets.
	var first: Array[ClubData] = [matches[0].home]
	var second: Array[ClubData] = []
	for f: FixtureData in matches:
		if first[0] in [f.home, f.away]:
			first.append(f.away if f.home == first[0] else f.home)
	for f: FixtureData in matches:
		for club: ClubData in [f.home, f.away]:
			if club not in first and club not in second:
				second.append(club)
	return first if number == 0 else second


## The table of a group so far, best club first.
static func table(career: Career, county: ClubData, number: int) -> Array[LeagueRow]:
	var rows: Array[LeagueRow] = []
	for club in group(career, county, number):
		var row := LeagueRow.new()
		row.club = club
		for f in fixtures(career, county):
			if f.played and not f.is_final and club in [f.home, f.away]:
				var scored := [LeagueRules.home_total(f), LeagueRules.away_total(f)]
				if f.away == club:
					scored.reverse()
				LeagueRules.count_result(row, scored[0], scored[1])
		rows.append(row)
	rows.sort_custom(LeagueRules.ranks_above)
	return rows


## The table of the group a club is in.
static func table_of(career: Career, club: ClubData) -> Array[LeagueRow]:
	var county := CountyClubs.county_of(career, club)
	return table(career, county, 0 if club in group(career, county, 0) else 1)


## Whether the manager in the seat has no more matches before next season.
static func can_skip(career: Career) -> bool:
	return is_on(career) and not LeagueRules.club_fixtures(career, career.managed_club).any(
			func(f: FixtureData) -> bool: return not f.played)


## Who won a county's championship this season, or null.
static func winner(career: Career, county: ClubData) -> ClubData:
	for f in fixtures(career, county, _FINAL):
		return LeagueRules.winner(f)
	return null


# ── Through the autumn ─────────────────────────────────────────────────────────

## Draw the matches that follow a finished week. Call once any replays of the county season are
## arranged, before the career moves on.
static func add_fixtures_after(career: Career, week: int, rng: RandomNumberGenerator) -> void:
	var ended := week - LeagueRules.main_season_end(career)
	if rounds(career) == 0 or ended < 0:
		return
	for m in career.managers:
		var county := Managers.county_of(m)
		if ended == 0:
			_draw_groups(career, county, week, rng)
		elif fixtures(career, county).is_empty():   # they came in the middle of it
			continue
		elif ended == GROUP_ROUNDS:
			var tables := [table(career, county, 0), table(career, county, 1)]
			for i in 2:
				_add(career, county, tables[i][0].club, tables[1 - i][1].club, week + 1, "semi-final", rng)
		elif ended == _SEMI_FINALS:
			var last := fixtures(career, county, _SEMI_FINALS)
			_add(career, county, LeagueRules.winner(last[0]), LeagueRules.winner(last[1]), week + 1, "final", rng)
	if ended >= COUNTY_ROUNDS:
		ProvincialClubs.add_fixtures_after(career, ended - COUNTY_ROUNDS, week, rng)


static func _draw_groups(career: Career, county: ClubData, week: int, rng: RandomNumberGenerator) -> void:
	var pot := CountyClubs.of_county(career, county)
	for i in range(pot.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := pot[i]
		pot[i] = pot[j]
		pot[j] = swapped
	for number in GROUP_ROUNDS:
		for start: int in [0, pot.size() / 2]:
			for pair: Array in _PAIRS[number]:
				var f := LeagueRules.make_fixture(career, pot[start + pair[0]], pot[start + pair[1]],
						week + number + 1, 0, rng)
				f.cup = name_in(county)
				f.competition = "%s round %d" % [f.cup, number + 1]
				career.fixtures.append(f)


static func _add(career: Career, county: ClubData, home: ClubData, away: ClubData, week: int,
		what: String, rng: RandomNumberGenerator) -> void:
	var f := LeagueRules.make_fixture(career, home, away, week, 0, rng)
	f.is_final = true
	f.cup = name_in(county)
	f.competition = "%s %s" % [f.cup, what]
	career.fixtures.append(f)


## Tell the manager in the seat about it, once the week's results are in.
static func after_week(career: Career) -> void:
	var county := CountyClubs.own_county(career)
	var ended := career.current_round - LeagueRules.main_season_end(career)
	if rounds(career) == 0 or ended < 0 or fixtures(career, county).is_empty():
		return
	if ended == 0:
		Inbox.post(career, Inbox.NEWS, "Your players go back to their clubs",
				"The county season is over, and the clubs of %s play for the county title.\n\n%s\n\n%s\n\nThe best two in each group play in the semi-finals. Watch for players who could do a job for the county: you can call them up on the Clubs screen." % [
				county.club_name, _group_text(career, county, 0), _group_text(career, county, 1)])
		AutumnClub.ask(career)
	elif ended == _FINAL:
		var final := fixtures(career, county, _FINAL)[0]
		var champion := winner(career, county)
		var next := "%s: four county champions are left in it. Win it, and you play for the All-Ireland." \
				% ProvincialClubs.cup_name(CountyWorld.province_of(county)) if champion == career.managed_club \
				else ProvincialClubs.story(career, county, champion)
		Inbox.post(career, Inbox.NEWS, "%s are the champions of %s" % [champion.club_name, county.club_name],
				"%s %s %s%s in the final.\n\n%s\n\n%s" % [final.home.club_name, LeagueRules.score_text(final),
				final.away.club_name, MatchEnding.text(final.result), next, _stand_outs(career, county)])


static func _group_text(career: Career, county: ClubData, number: int) -> String:
	return "Group %d: %s" % [number + 1, ", ".join(group(career, county, number).map(
			func(c: ClubData) -> String: return c.club_name))]


## The best of the championship who aren't in the county's panel.
static func _stand_outs(career: Career, county: ClubData) -> String:
	var lines: Array[String] = ["Best players outside your panel:"]
	for row in SeasonStats.top_rated(CountyClubs.of_county(career, county), career.season, 60):
		if row[0] not in county.squad and lines.size() <= 5:
			var total: PlayerSeasonStats = row[1]
			lines.append("%s, %s, %d, %s: %.1f a match" % [row[0].display_name,
					PlayerWords.ROLE_NAMES[row[0].position].to_lower(), row[0].age, total.club.club_name,
					total.average_rating()])
	return "\n".join(lines)
