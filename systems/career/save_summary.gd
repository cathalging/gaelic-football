class_name SaveSummary
extends RefCounted
## What a list of saved careers shows about one. It is the first line of the save file, so a
## list can be drawn without reading whole careers.

var path := ""
var club := ""
## The person's own player, or "" for a manager's career.
var player := ""
## Who manages it, or "" if they never said.
var manager := ""
var world := Career.COUNTY
## The year, the league and how far the season has got, e.g. "2027, Division 1, round 4".
var progress := ""
## Nothing is left to play in a championship on its own (see QuickChampionship).
var is_over := false
## False if the file is damaged, or was saved by a newer version of the game.
var is_readable := true
## When it was last saved, in Unix time.
var saved_at := 0


static func of(career: Career) -> SaveSummary:
	var s := SaveSummary.new()
	s.club = career.managed_club.club_name
	if career.is_player_career():
		s.player = Managers.names_text(career.managers.map(func(m: ManagerData) -> String:
			return m.player.display_name))
	else:
		s.manager = Managers.names_text(career.managers.map(func(m: ManagerData) -> String:
			return m.manager_name))
	s.world = career.world
	s.progress = "%d, %s, %s" % [career.season,
			LeagueRules.competition_name(career, career.managed_club),
			"season over" if LeagueRules.is_season_over(career) \
			else LeagueRules.round_name_in_text(career, career.current_round)]
	if career.is_championship_only:
		s.club = Managers.names_text(career.managers.map(func(m: ManagerData) -> String: return m.club.club_name))
		s.progress = QuickChampionship.progress_text(career)
		s.is_over = LeagueRules.is_season_over(career)
	return s


func to_data() -> Dictionary:
	return {"club": club, "player": player, "manager": manager, "world": world, "progress": progress,
			"is_over": is_over}


static func from_data(data: Dictionary) -> SaveSummary:
	var s := SaveSummary.new()
	s.club = str(data.get("club", ""))
	s.player = str(data.get("player", ""))
	s.manager = str(data.get("manager", ""))
	s.world = str(data.get("world", Career.COUNTY))
	s.progress = str(data.get("progress", ""))
	s.is_over = data.get("is_over", false) == true
	return s
