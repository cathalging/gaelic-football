class_name WorldNews
extends RefCounted
## WorldNews — tells the manager what goes on elsewhere: how the leagues stand a few times a
## season, and how it all ended. It only reads the career.

## Weeks after which there is a round-up of the leagues.
const _ROUND_UPS: Array[int] = [6, 12]
const _SCORERS := 5


## Call when a week's matches are in and the next cup round is drawn, before the career moves on.
static func after_week(career: Career) -> void:
	if career.world == Career.COUNTY \
			and career.current_round + 1 == ChampionshipRules.week_of(career, ChampionshipRules.PROVINCIAL_FINAL + 1):
		_tell_of_provinces(career)
	elif career.world == Career.PRO and career.current_round in _ROUND_UPS:
		Inbox.post(career, Inbox.NEWS, "Around the leagues after round %d" % career.current_round,
				"\n\n".join([_leaders(career), _scorers(career), ClubBuilders.going_up(career)]).strip_edges(), People.GAMES)
	elif career.current_round == LeagueRules.main_season_end(career):
		Inbox.post(career, Inbox.NEWS, "How the %d season ended" % career.season, _ending(career), People.GAMES)


## Who won the provinces, and which championship the manager's county plays in next.
static func _tell_of_provinces(career: Career) -> void:
	var club := career.managed_club
	var next := LeagueRules.club_fixture(career, club, career.current_round + 1)
	var text := "%s\n\nYour first match is %s v %s.\n\n" % [_provinces(career), next.home.club_name,
			next.away.club_name]
	if next.cup == ChampionshipRules.ALL_IRELAND:
		text += "The All-Ireland series is for the eight provincial finalists, last year's Tailteann Cup winners and the best of the rest in the league."
	else:
		text += "The Tailteann Cup is for the sixteen counties outside the All-Ireland series. Its winners play in next year's All-Ireland series."
	Inbox.post(career, Inbox.NEWS, "You are in the %s" % (next.cup if next.cup != ChampionshipRules.ALL_IRELAND \
			else "All-Ireland series"), text + " You can lose once and still win it, but not twice.", People.GAMES)


static func _provinces(career: Career) -> String:
	var lines: Array[String] = ["Provincial champions"]
	for province: String in CountyWorld.PROVINCES:
		lines.append("%s: %s" % [province, ChampionshipRules.winner(career, province).club_name])
	return "\n".join(lines)


## Champions, and who goes up and down.
static func _ending(career: Career) -> String:
	var lines: Array[String] = []
	for number in range(1, career.leagues.size() + 1):
		lines.append("%s: %s" % [LeagueRules.league(career, number).league_name,
				LeagueRules.champion(career, number).club_name])
	var out := "League champions\n" + "\n".join(lines)
	if career.world == Career.COUNTY:
		out = "%s are All-Ireland champions, and %s won the Tailteann Cup.\n\n%s\n\n%s" % [
				ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND).club_name,
				ChampionshipRules.winner(career, ChampionshipRules.TAILTEANN).club_name,
				_provinces(career), out]
	var winner := CupRules.winner(career) if career.world == Career.PRO else null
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
