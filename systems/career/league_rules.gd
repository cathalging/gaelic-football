class_name LeagueRules
extends RefCounted
## LeagueRules — how a season works, as pure functions over a Career: the fixture list,
## tables, finals, and promotion and relegation. Each league's shape is its LeagueData.
##
## Leagues are known by number (see LeagueData), and every league plays in the same weeks.


# ── Leagues ────────────────────────────────────────────────────────────────────

static func league(career: Career, number: int) -> LeagueData:
	return career.leagues[number - 1]


## The league a club plays in, or for a club inside a county, its county.
static func league_of(career: Career, club: ClubData) -> LeagueData:
	return league(career, CountyClubs.county_of(career, club).division if club.county_id != 0 else club.division)


static func clubs_in(career: Career, number: int) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for club in career.clubs:
		if club.division == number:
			out.append(club)
	return out


## Rounds of league matches in one league.
static func rounds_in(career: Career, number: int) -> int:
	return (clubs_in(career, number).size() - 1) * league(career, number).meetings


# ── The season ─────────────────────────────────────────────────────────────────

## The week the last league matches are played.
static func league_rounds(career: Career) -> int:
	var most := 0
	for number in range(1, career.leagues.size() + 1):
		most = maxi(most, rounds_in(career, number))
	return most


## The last week with matches.
static func last_round(career: Career) -> int:
	return main_season_end(career) + ClubChampionship.rounds(career)


## The last week before the clubs' championship, or of the whole season where there is none.
static func main_season_end(career: Career) -> int:
	return league_rounds(career) + CupRules.rounds(career) \
			+ int(career.leagues.any(func(l: LeagueData) -> bool: return l.has_final)) \
			+ ChampionshipRules.rounds(career) + ChampionshipRules.replay_weeks(career) + SeriesRules.rounds(career)


static func is_season_over(career: Career) -> bool:
	return career.current_round > last_round(career)


## "Round 3", "Semi-final" or "League finals".
static func round_name(career: Career, round_number: int) -> String:
	var after := round_number - league_rounds(career)
	if after <= 0:
		return "Round %d" % round_number
	if CupRules.rounds(career) > 0 and after > CupRules.rounds(career) and SeriesRules.rounds(career) > 0:
		return SeriesRules.round_name(after - CupRules.rounds(career))
	if CupRules.rounds(career) > 0:
		return CupRules.ROUND_NAMES[mini(after, CupRules.ROUND_NAMES.size()) - 1]
	var club_round := ClubChampionship.round_at(career, round_number)
	if club_round > 0:
		return ClubChampionship.round_name(club_round)
	return "League finals" if after == 1 \
			else ChampionshipRules.round_name(career, round_number)


## The same for the middle of a sentence: "round 3", "All-Ireland finals".
static func round_name_in_text(career: Career, round_number: int) -> String:
	var name := round_name(career, round_number)
	return name if name.begins_with(ChampionshipRules.ALL_IRELAND) or name.begins_with(SeriesRules.NAME) \
			else name.to_lower()


## The same for one match of a round: "round 3", "All-Ireland final".
static func match_name_in_text(career: Career, round_number: int) -> String:
	var name := round_name_in_text(career, round_number)
	return name.trim_suffix("s") if name.ends_with("finals") else name


## Two or three letters for a round, for narrow columns: "4", "R2A", "SF", "F".
static func short_round(f: FixtureData) -> String:
	if f.cup == SeriesRules.NAME and not f.is_final:
		return "G"
	if not f.is_final:
		return f.competition.right(1) if ClubChampionship.is_club_match(f) else str(f.round_number)
	var name := f.competition.to_lower().trim_suffix(" replay")
	for pair: Array in [["quarter-final", "QF"], ["semi-final", "SF"], ["final", "F"], ["first round", "R1"]]:
		if name.ends_with(pair[0]):
			return pair[1]
	return "R" + f.competition.get_slice(" ", f.competition.get_slice_count(" ") - 1)


## Replace the career's fixtures with a new season's league rounds.
static func build_fixtures(career: Career, rng: RandomNumberGenerator) -> void:
	career.fixtures.clear()
	for number in range(1, career.leagues.size() + 1):
		_add_round_robin(career, number, rng)


## Add the matches that depend on how the season has gone so far. Call when a week is
## finished, before moving on to the next.
static func add_fixtures_after(career: Career, round_number: int) -> void:
	var after := round_number - league_rounds(career)   # 0 once the league rounds are done
	if after < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, "finals", after])
	if after < CupRules.rounds(career):
		for pair in CupRules.pairs(career, after):
			var f := make_fixture(career, pair[0], pair[1], round_number + 1, 0, rng)
			f.is_final = true
			f.competition = "%s %s" % [CupRules.CUP_NAME, CupRules.ROUND_NAMES[after]]
			career.fixtures.append(f)
	if after > 0:
		if ChampionshipRules.add_replays(career, round_number, rng):
			return
		var cup_round := ChampionshipRules.round_at(career, round_number) + 1
		if cup_round < ChampionshipRules.rounds(career):
			for row in ChampionshipRules.draw(career, cup_round, rng):
				var f := make_fixture(career, row[0], row[1], round_number + 1, 0, rng)
				f.is_final = true
				f.cup = row[2]
				f.competition = row[3]
				career.fixtures.append(f)
		ClubChampionship.add_fixtures_after(career, round_number, rng)
		return
	for number in range(1, career.leagues.size() + 1):
		if league(career, number).has_final:
			var rows := table(career, number)
			var f := make_fixture(career, rows[0].club, rows[1].club, round_number + 1, number, rng)
			f.is_final = true
			f.competition = "%s Final" % league(career, number).league_name
			career.fixtures.append(f)


# ── Fixtures and tables ────────────────────────────────────────────────────────

## One league's matches in a week.
static func round_fixtures(career: Career, round_number: int, number: int) -> Array[FixtureData]:
	var out: Array[FixtureData] = []
	for f in career.fixtures:
		if f.round_number == round_number and f.division == number:
			out.append(f)
	return out


## What to show for a week to someone following one league: its matches, or the cup's once the
## leagues are over.
static func week_fixtures(career: Career, round_number: int, number: int) -> Array[FixtureData]:
	var out := round_fixtures(career, round_number, number)
	return out if not out.is_empty() else round_fixtures(career, round_number, 0)


## The same for the manager of one club: in the weeks of the club championship, the matches of the
## clubs in their county.
static func seen_fixtures(career: Career, round_number: int, club: ClubData) -> Array[FixtureData]:
	var number := ClubChampionship.round_at(career, round_number)
	var county := CountyClubs.county_of(career, club) if club.county_id != 0 else club
	return ClubChampionship.seen_from(career, county, number) if number > 0 \
			else week_fixtures(career, round_number, county.division)


## The matches someone in charge of a club cares about in a week: those of its own championship if
## it has a match in one, or else all of seen_fixtures().
static func followed_fixtures(career: Career, round_number: int, club: ClubData) -> Array[FixtureData]:
	var out := seen_fixtures(career, round_number, club)
	var own := club_fixture(career, club, round_number)
	if own == null or own.cup == "":
		return out
	return out.filter(func(f: FixtureData) -> bool: return f.cup == own.cup)


## The club's match in a week, or null if it has none.
static func club_fixture(career: Career, club: ClubData, round_number: int) -> FixtureData:
	for f in career.fixtures:
		if f.round_number == round_number and (f.home == club or f.away == club):
			return f
	return null


## A club's fixtures this season, in the order they are played.
static func club_fixtures(career: Career, club: ClubData) -> Array[FixtureData]:
	var out: Array[FixtureData] = []
	for f in career.fixtures:
		if f.home == club or f.away == club:
			out.append(f)
	out.sort_custom(func(a: FixtureData, b: FixtureData) -> bool:
		return a.round_number < b.round_number)
	return out


## The league's table, best team first. Finals do not count.
static func table(career: Career, number: int) -> Array[LeagueRow]:
	var rows: Array[LeagueRow] = []
	var by_club := {}
	for club in clubs_in(career, number):
		var row := LeagueRow.new()
		row.club = club
		rows.append(row)
		by_club[club] = row
	for f in career.fixtures:
		if f.division == number and f.played and not f.is_final:
			count_result(by_club[f.home], home_total(f), away_total(f))
			count_result(by_club[f.away], away_total(f), home_total(f))
	rows.sort_custom(ranks_above)
	return rows


## The table a club is in: its league's, or its group's in a club championship.
static func table_of(career: Career, club: ClubData) -> Array[LeagueRow]:
	return ClubChampionship.table_of(career, club) if club.county_id != 0 else table(career, club.division)


## "Division 1" or "Kerry Club Championship".
static func competition_name(career: Career, club: ClubData) -> String:
	if club.county_id == 0:
		return league_of(career, club).league_name
	var matches := club_fixtures(career, club)
	return matches[-1].cup if not matches.is_empty() else ClubChampionship.name_in(CountyClubs.county_of(career, club))


## Everyone a club competes with, and itself.
static func rivals_of(career: Career, club: ClubData) -> Array[ClubData]:
	return CountyClubs.of_county(career, CountyClubs.county_of(career, club)) if club.county_id != 0 \
			else clubs_in(career, club.division)


## 1-based position in the club's table.
static func position_of(career: Career, club: ClubData) -> int:
	var rows := table_of(career, club)
	for i in rows.size():
		if rows[i].club == club:
			return i + 1
	return 0


## The club that won, or null for a draw or an unplayed match. A level knockout match is decided on
## penalties or by a replay, if it had extra time. Otherwise it goes to the home team, who earned
## that by finishing higher.
static func winner(f: FixtureData) -> ClubData:
	if not f.played:
		return null
	var gap := home_total(f) - away_total(f)
	if gap == 0 and f.result.has("penalties"):
		gap = f.result["penalties"][0] - f.result["penalties"][1]
	elif gap == 0 and f.result.get("extra_time", false) and ChampionshipRules.can_be_replayed(f):
		return null
	if gap == 0:
		return f.home if f.is_final else null
	return f.home if gap > 0 else f.away


## 1 if a club won a match, -1 if it lost, or 0 if it ended level. Penalties count, but going through
## as the home side after a draw doesn't.
static func outcome(f: FixtureData, club: ClubData) -> int:
	if not f.played or (home_total(f) == away_total(f) and not f.result.has("penalties")):
		return 0
	return 1 if winner(f) == club else -1


## The league's champion, or null if that isn't settled yet.
static func champion(career: Career, number: int) -> ClubData:
	if career.current_round <= rounds_in(career, number):
		return null
	if not league(career, number).has_final:
		return table(career, number)[0].club
	for f in round_fixtures(career, rounds_in(career, number) + 1, number):
		return winner(f)
	return null


## League each club will play in next season, by club. Worked out from the final tables.
static func next_divisions(career: Career) -> Dictionary[ClubData, int]:
	var out: Dictionary[ClubData, int] = {}
	for number in range(1, career.leagues.size() + 1):
		var data := league(career, number)
		var rows := table(career, number)
		for i in rows.size():
			var next := number
			if i < data.movers and data.above != 0:
				next = data.above
			elif i >= rows.size() - data.movers and data.below != 0:
				next = data.below
			out[rows[i].club] = next
	return out


# ── Scores ─────────────────────────────────────────────────────────────────────

static func home_total(f: FixtureData) -> int:
	return _total(f.result.get("home_score", {}))


static func away_total(f: FixtureData) -> int:
	return _total(f.result.get("away_score", {}))


## "1-12 : 0-14", or "v" if it has not been played. MatchEnding.text() says how it ended.
static func score_text(f: FixtureData) -> String:
	if not f.played:
		return "v"
	return "%s : %s" % [_score(f.result["home_score"]), _score(f.result["away_score"])]


static func _score(score: Dictionary) -> String:
	return "%d-%02d" % [score["goals"], score["points"]]


static func _total(score: Dictionary) -> int:
	return int(score.get("goals", 0)) * 3 + int(score.get("points", 0))


static func count_result(row: LeagueRow, scored: int, conceded: int) -> void:
	row.played += 1
	row.scored += scored
	row.conceded += conceded
	if scored > conceded:
		row.won += 1
	elif scored == conceded:
		row.drawn += 1
	else:
		row.lost += 1


## Whether one table row belongs above another.
static func ranks_above(a: LeagueRow, b: LeagueRow) -> bool:
	if a.league_points() != b.league_points():
		return a.league_points() > b.league_points()
	if a.difference() != b.difference():
		return a.difference() > b.difference()
	if a.scored != b.scored:
		return a.scored > b.scored
	return a.club.club_name < b.club.club_name


## The circle method: one team stays put while the others rotate around it. When clubs meet
## more than once, each set of meetings has home and away the other way round.
static func _add_round_robin(career: Career, number: int, rng: RandomNumberGenerator) -> void:
	var teams := clubs_in(career, number)
	for i in range(teams.size() - 1, 0, -1):   # seeded shuffle, so seasons differ
		var j := rng.randi_range(0, i)
		var swapped := teams[i]
		teams[i] = teams[j]
		teams[j] = swapped
	var count := teams.size()
	var data := league(career, number)
	for meeting in data.meetings:
		for r in count - 1:
			for i in count / 2:
				var a := teams[i]
				var b := teams[count - 1 - i]
				var a_is_home := (r % 2 == 0) if i == 0 else (i % 2 == 1)
				if meeting % 2 == 1:
					a_is_home = not a_is_home
				var f := make_fixture(career, a if a_is_home else b, b if a_is_home else a,
						meeting * (count - 1) + r + 1, number, rng)
				f.competition = data.league_name
				career.fixtures.append(f)
			teams.insert(1, teams.pop_back())


## A new match, with a seed of its own, still to be added to the career.
static func make_fixture(career: Career, home: ClubData, away: ClubData, round_number: int, number: int,
		rng: RandomNumberGenerator) -> FixtureData:
	var f := FixtureData.new()
	f.home = home
	f.away = away
	f.round_number = round_number
	f.day = Calendar.day_of(career, round_number)
	f.division = number
	f.match_seed = rng.randi() & 0x7FFFFFFF
	return f
