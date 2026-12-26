class_name LeagueRules
extends RefCounted
## LeagueRules — how a league season works, as pure functions over a Career: the fixture
## list, tables, finals, and promotion and relegation.
##
## Each division of eight plays seven rounds, everyone once. The top two then meet in the
## division final. The top two go up and the bottom two go down.

const DIVISIONS := 4
const TEAMS_PER_DIVISION := 8
const LEAGUE_ROUNDS := TEAMS_PER_DIVISION - 1
const FINAL_ROUND := LEAGUE_ROUNDS + 1
## Teams that go up from, and down to, each division.
const MOVERS := 2
const DAYS_PER_ROUND := 7


## Replace the career's fixtures with a new season's league rounds.
static func build_fixtures(career: Career, rng: RandomNumberGenerator) -> void:
	career.fixtures.clear()
	for division in range(1, DIVISIONS + 1):
		_add_round_robin(career, division, rng)


static func clubs_in(career: Career, division: int) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for club in career.clubs:
		if club.division == division:
			out.append(club)
	return out


static func round_fixtures(career: Career, round_number: int, division: int) -> Array[FixtureData]:
	var out: Array[FixtureData] = []
	for f in career.fixtures:
		if f.round_number == round_number and f.division == division:
			out.append(f)
	return out


## A club's fixtures this season, in the order they are played.
static func club_fixtures(career: Career, club: ClubData) -> Array[FixtureData]:
	var out: Array[FixtureData] = []
	for f in career.fixtures:
		if f.home == club or f.away == club:
			out.append(f)
	out.sort_custom(func(a: FixtureData, b: FixtureData) -> bool:
		return a.round_number < b.round_number)
	return out


## The division's table, best team first. Finals do not count.
static func table(career: Career, division: int) -> Array[LeagueRow]:
	var rows: Array[LeagueRow] = []
	var by_club := {}
	for club in clubs_in(career, division):
		var row := LeagueRow.new()
		row.club = club
		rows.append(row)
		by_club[club] = row
	for f in career.fixtures:
		if f.division == division and f.played and not f.is_final:
			_count_result(by_club[f.home], home_total(f), away_total(f))
			_count_result(by_club[f.away], away_total(f), home_total(f))
	rows.sort_custom(_ranks_above)
	return rows


## 1-based league position.
static func position_of(career: Career, club: ClubData) -> int:
	var rows := table(career, club.division)
	for i in rows.size():
		if rows[i].club == club:
			return i + 1
	return 0


## Add each division's final, once the league rounds are done. The team that finished
## first is at home.
static func add_finals(career: Career, rng: RandomNumberGenerator) -> void:
	for division in range(1, DIVISIONS + 1):
		var rows := table(career, division)
		var f := _fixture(rows[0].club, rows[1].club, FINAL_ROUND, division, rng)
		f.is_final = true
		f.competition = "Division %d Final" % division
		career.fixtures.append(f)


## The club that won, or null for a draw or an unplayed match. A level final goes to the
## home team, because they finished higher in the table.
static func winner(f: FixtureData) -> ClubData:
	if not f.played:
		return null
	var gap := home_total(f) - away_total(f)
	if gap == 0:
		return f.home if f.is_final else null
	return f.home if gap > 0 else f.away


## Winner of the division's final, or null if it has not been played.
static func champion(career: Career, division: int) -> ClubData:
	for f in round_fixtures(career, FINAL_ROUND, division):
		return winner(f)
	return null


static func is_season_over(career: Career) -> bool:
	return career.current_round > FINAL_ROUND


## Division each club will play in next season, by club. Worked out from the final tables.
static func next_divisions(career: Career) -> Dictionary[ClubData, int]:
	var out: Dictionary[ClubData, int] = {}
	for division in range(1, DIVISIONS + 1):
		var rows := table(career, division)
		for i in rows.size():
			var next := division
			if i < MOVERS and division > 1:
				next = division - 1
			elif i >= rows.size() - MOVERS and division < DIVISIONS:
				next = division + 1
			out[rows[i].club] = next
	return out


static func home_total(f: FixtureData) -> int:
	return _total(f.result.get("home_score", {}))


static func away_total(f: FixtureData) -> int:
	return _total(f.result.get("away_score", {}))


## "1-12 : 0-14", or "v" if it has not been played.
static func score_text(f: FixtureData) -> String:
	if not f.played:
		return "v"
	return "%s : %s" % [_score(f.result["home_score"]), _score(f.result["away_score"])]


static func _score(score: Dictionary) -> String:
	return "%d-%02d" % [score["goals"], score["points"]]


static func _total(score: Dictionary) -> int:
	return int(score.get("goals", 0)) * 3 + int(score.get("points", 0))


static func _count_result(row: LeagueRow, scored: int, conceded: int) -> void:
	row.played += 1
	row.scored += scored
	row.conceded += conceded
	if scored > conceded:
		row.won += 1
	elif scored == conceded:
		row.drawn += 1
	else:
		row.lost += 1


static func _ranks_above(a: LeagueRow, b: LeagueRow) -> bool:
	if a.league_points() != b.league_points():
		return a.league_points() > b.league_points()
	if a.difference() != b.difference():
		return a.difference() > b.difference()
	if a.scored != b.scored:
		return a.scored > b.scored
	return a.club.club_name < b.club.club_name


## The circle method: one team stays put while the others rotate around it.
static func _add_round_robin(career: Career, division: int, rng: RandomNumberGenerator) -> void:
	var teams := clubs_in(career, division)
	for i in range(teams.size() - 1, 0, -1):   # seeded shuffle, so seasons differ
		var j := rng.randi_range(0, i)
		var swapped := teams[i]
		teams[i] = teams[j]
		teams[j] = swapped
	var count := teams.size()
	for r in count - 1:
		for i in count / 2:
			var a := teams[i]
			var b := teams[count - 1 - i]
			var a_is_home := (r % 2 == 0) if i == 0 else (i % 2 == 1)
			var f := _fixture(a if a_is_home else b, b if a_is_home else a, r + 1, division, rng)
			f.competition = "League Division %d" % division
			career.fixtures.append(f)
		teams.insert(1, teams.pop_back())


static func _fixture(home: ClubData, away: ClubData, round_number: int, division: int,
		rng: RandomNumberGenerator) -> FixtureData:
	var f := FixtureData.new()
	f.home = home
	f.away = away
	f.round_number = round_number
	f.day = (round_number - 1) * DAYS_PER_ROUND
	f.division = division
	f.match_seed = rng.randi() & 0x7FFFFFFF
	return f
