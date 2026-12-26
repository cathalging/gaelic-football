class_name WorldNews
extends RefCounted
## WorldNews — tells the manager what goes on elsewhere: how the leagues stand a few times a
## season, and how it all ended. For professional careers. It only reads the career.

## Weeks after which there is a round-up of the leagues.
const _ROUND_UPS: Array[int] = [6, 12]
const _SCORERS := 5


## Call when a week's matches are in and the next cup round is drawn, before the career moves on.
static func after_week(career: Career) -> void:
	if career.current_round in _ROUND_UPS:
		Inbox.post(career, Inbox.NEWS, "Around the leagues after round %d" % career.current_round,
				"%s\n\n%s" % [_leaders(career), _scorers(career)])
	elif career.current_round == LeagueRules.last_round(career):
		Inbox.post(career, Inbox.NEWS, "How the %d season ended" % career.season, _ending(career))


## Champions, and who goes up and down.
static func _ending(career: Career) -> String:
	var lines: Array[String] = []
	for number in range(1, career.leagues.size() + 1):
		lines.append("%s: %s" % [LeagueRules.league(career, number).league_name,
				LeagueRules.champion(career, number).club_name])
	var out := "Champions\n" + "\n".join(lines)
	var winner := CupRules.winner(career)
	if winner != null:
		out = "%s won the World Club Cup.\n\n%s" % [winner.club_name, out]
	var next := LeagueRules.next_divisions(career)
	var up: Array[String] = []
	var down: Array[String] = []
	for club in career.clubs:
		var league := LeagueRules.league_of(career, club)
		if next[club] == club.division:
			continue
		(up if next[club] == league.above else down).append(club.club_name)
	if not up.is_empty():
		out += "\n\nPromoted: %s.\nRelegated: %s." % [", ".join(up), ", ".join(down)]
	return "%s\n\n%s" % [out, _scorers(career)]


static func _leaders(career: Career) -> String:
	var lines: Array[String] = []
	for number in range(1, career.leagues.size() + 1):
		var rows := LeagueRules.table(career, number)
		lines.append("%s: %s, %d points" % [LeagueRules.league(career, number).league_name,
				rows[0].club.club_name, rows[0].league_points()])
	return "\n".join(lines)


## The top scorers of the manager's league.
static func _scorers(career: Career) -> String:
	var number := career.managed_club.division
	var lines: Array[String] = ["Top scorers, %s" % LeagueRules.league(career, number).league_name]
	for row in SeasonStats.top_scorers(LeagueRules.clubs_in(career, number), career.season, _SCORERS):
		var total: PlayerSeasonStats = row[1]
		lines.append("%s, %s: %d-%02d" % [row[0].display_name, total.club.club_name, total.goals,
				total.points])
	return "\n".join(lines)
