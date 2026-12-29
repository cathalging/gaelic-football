class_name AwardRules
extends RefCounted
## AwardRules — the awards at the end of a season, worked out from the players' season totals.
## Everyone in the world is up for them.

const _YOUNG := 21
## Marks out of ten that a league this much stronger than another is worth, for the world award.
const _PER_REPUTATION := 0.035
const _TEAM_OF := {"GK": 1, "DEF": 6, "MID": 2, "FWD": 6}
const _WORLD_LIST := 5


## Announce the season's awards, and return the person's own player's honours. Call when every
## match of the season has been played.
static func give(career: Career) -> Array[String]:
	var me := career.controlled_player
	var club := career.managed_club
	var honours: Array[String] = []
	var lines: Array[String] = []
	var league := LeagueRules.league_of(career, club)
	if LeagueRules.champion(career, club.division) == club:
		honours.append("%s champion" % league.league_name)
	if CupRules.winner(career) == club:
		honours.append("World Club Cup winner")
	var series_winner := SeriesRules.winner(career)
	if series_winner != null and (me in series_winner.squad \
			or SeasonStats.of(me, career.season, series_winner) != null):   # hurt on the way
		honours.append("%s winner with %s" % [SeriesRules.NAME, series_winner.club_name])
	var best_of_series := SeasonStats.top_rated(career.series_teams, career.season, 1)
	if not best_of_series.is_empty() and best_of_series[0][0] == me:
		honours.append("%s player of the series" % SeriesRules.NAME)

	var clubs := LeagueRules.clubs_in(career, club.division)
	var rated := SeasonStats.top_rated(clubs, career.season, 1000)
	var scorers := SeasonStats.top_scorers(clubs, career.season, 1)
	if not rated.is_empty():
		_award("%s player of the season" % league.league_name, rated[0][0], me, lines, honours)
	if not scorers.is_empty():
		_award("%s top scorer" % league.league_name, scorers[0][0], me, lines, honours)
	var gloves := SeasonStats.most_clean_sheets(clubs, career.season, 1)
	if not gloves.is_empty():
		_award("%s golden gloves" % league.league_name, gloves[0][0], me, lines, honours)
	var young := rated.filter(func(row: Array) -> bool: return row[0].age <= _YOUNG)
	if not young.is_empty():
		_award("%s young player of the season" % league.league_name, young[0][0], me, lines, honours)
	if _is_in_team(rated, me):
		honours.append("%s team of the season" % league.league_name)

	SeasonAwards.file_awards(career, club.division)

	var world := world_ranking(career, _WORLD_LIST)
	if not world.is_empty():
		_award("World player of the year", world[0], me, lines, honours)
	lines.append("\nBest in the world:")
	for i in world.size():
		lines.append("%d. %s, %s" % [i + 1, world[i].display_name,
				TransferRules.club_of(career, world[i].id).club_name])
	var title := "The %d awards" % career.season
	var opening := "" if honours.is_empty() else "Your honours: %s.\n\n" % ", ".join(honours)
	Inbox.post(career, Inbox.NEWS, title, opening + "\n".join(lines))
	return honours


## The best players in the world this season: match ratings, weighed by how strong their club's
## league is.
static func world_ranking(career: Career, count: int) -> Array[PlayerData]:
	var rows: Array[Array] = []
	for number in range(1, career.leagues.size() + 1):
		var clubs := LeagueRules.clubs_in(career, number)
		var standard := 0.0
		for club in clubs:
			standard += float(club.reputation) / clubs.size()
		for row in SeasonStats.top_rated(clubs, career.season, count):
			rows.append([row[1].average_rating() + standard * _PER_REPUTATION, row[0]])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	var out: Array[PlayerData] = []
	for row in rows.slice(0, count):
		out.append(row[1])
	return out


static func _award(name: String, winner: PlayerData, me: PlayerData, lines: Array[String],
		honours: Array[String]) -> void:
	lines.append("%s: %s" % [name, winner.display_name])
	if winner == me:
		honours.append(name)


## Whether they are among the best rated of their position in the league.
static func _is_in_team(rated: Array[Array], me: PlayerData) -> bool:
	var places: int = _TEAM_OF[me.position]
	for row in rated:
		if row[0].position == me.position:
			if row[0] == me:
				return true
			places -= 1
			if places == 0:
				return false
	return false
