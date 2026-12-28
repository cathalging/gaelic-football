class_name SeasonStats
extends RefCounted
## SeasonStats — adds match reports to the players' season totals, and picks out the best.

## Appearances needed to be ranked by average rating: this share of what the club has played.
const RANKED_SHARE := 0.5


## Add a finished match to the season of everyone who played in it.
static func add_match(season: int, home: ClubData, away: ClubData, report: MatchReport) -> void:
	var best := report.player_of_the_match()
	var by_id := {}
	for club: ClubData in [home, away]:
		for p in club.squad:
			by_id[p.id] = [p, club]
	for s in report.players:
		if not by_id.has(s.player_id):
			continue
		var total := _total(by_id[s.player_id][0], season, by_id[s.player_id][1])
		total.appearances += 1
		total.minutes += s.minutes
		total.goals += s.goals
		total.points += s.points
		total.two_pointers += s.two_pointers
		total.assists += s.assists
		total.saves += s.saves
		total.clean_sheets += int(s.role == "GK" and s.conceded == 0 and s.minutes >= MatchRatings.FULL_MATCH)
		total.rating_total = roundf((total.rating_total + s.rating) * 10.0) / 10.0
		total.best_on_pitch += int(s == best)


## The player's totals for a season at a club, or null if they haven't played.
static func of(p: PlayerData, season: int, club: ClubData) -> PlayerSeasonStats:
	for total in p.seasons:
		if total.season == season and total.club == club:
			return total
	return null


## The most scored by players of `clubs` this season, best first: arrays of [player, totals].
static func top_scorers(clubs: Array[ClubData], season: int, count: int) -> Array[Array]:
	return _best(clubs, season, count, func(t: PlayerSeasonStats) -> float:
		return t.scored() + t.goals * 0.01)


## The best average ratings of those who play regularly, as top_scorers().
static func top_rated(clubs: Array[ClubData], season: int, count: int) -> Array[Array]:
	var most := 0
	for row in _all(clubs, season):
		most = maxi(most, row[1].appearances)
	return _best(clubs, season, count, func(t: PlayerSeasonStats) -> float:
		return t.average_rating() if t.appearances >= most * RANKED_SHARE else 0.0)


## The goalkeepers with the most clean sheets, as top_scorers().
static func most_clean_sheets(clubs: Array[ClubData], season: int, count: int) -> Array[Array]:
	return _best(clubs, season, count, func(t: PlayerSeasonStats) -> float:
		return t.clean_sheets + t.average_rating() * 0.01 if t.clean_sheets > 0 else 0.0)


static func _best(clubs: Array[ClubData], season: int, count: int, worth: Callable) -> Array[Array]:
	var rows: Array[Array] = []
	for row in _all(clubs, season):
		if worth.call(row[1]) > 0.0:
			rows.append(row)
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var gap: float = worth.call(a[1]) - worth.call(b[1])
		return gap > 0.0 if gap != 0.0 else a[0].id < b[0].id)
	rows.resize(mini(rows.size(), count))
	return rows


static func _all(clubs: Array[ClubData], season: int) -> Array[Array]:
	var rows: Array[Array] = []
	for club in clubs:
		for p in club.squad:
			var total := of(p, season, club)
			if total != null:
				rows.append([p, total])
	return rows


static func _total(p: PlayerData, season: int, club: ClubData) -> PlayerSeasonStats:
	var total := of(p, season, club)
	if total == null:
		total = PlayerSeasonStats.new()
		total.season = season
		total.club = club
		p.seasons.append(total)
	return total
