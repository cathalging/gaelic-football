class_name SessionLobby
extends RefCounted
## What someone who joins a career over a network can choose from: the people already in it, and
## the clubs that nobody runs, or in a Player Career those with room for a new player.

var career_name := ""
var is_of_players := false
var is_championship := false   ## the championship on its own
var managers: Array[Seat] = []
var leagues: Array[String] = []
var clubs: Array[Club] = []


class Seat:
	var manager_name := ""
	var club_name := ""
	var is_taken := false


class Club:
	var id := 0
	var club_name := ""
	var league := 0      ## its place in `leagues`, from 1
	var rating := 0


## `is_taken` is told a ManagerData, and says whether somebody else is playing them.
static func of(career: Career, is_taken: Callable) -> SessionLobby:
	var lobby := SessionLobby.new()
	lobby.is_of_players = career.is_player_career()
	lobby.is_championship = career.is_championship_only
	lobby.career_name = "All-Ireland Championship, %d" % career.season if lobby.is_championship \
			else "%s, %d" % ["Pro World" if career.world == Career.PRO else "County", career.season]
	for i in career.managers.size():
		var seat := Seat.new()
		seat.manager_name = Managers.name_of(career, i)
		seat.club_name = career.managers[i].club.club_name
		seat.is_taken = is_taken.call(career.managers[i])
		lobby.managers.append(seat)
	for league in career.leagues:
		lobby.leagues.append(league.league_name)
	if PlayerCareerFactory.problem(career) == "" if lobby.is_of_players \
			else career.managers.size() < Managers.MOST:
		for club in career.clubs:
			if PlayerCareerFactory.has_room(club) if lobby.is_of_players \
					else Managers.problem(career, club) == "":
				var row := Club.new()
				row.id = club.id
				row.club_name = club.club_name
				row.league = club.division
				row.rating = SquadRules.team_rating(club)
				lobby.clubs.append(row)
	return lobby


func to_data() -> Dictionary:
	return {"name": career_name, "players": is_of_players, "championship": is_championship,
			"leagues": leagues,
			"managers": managers.map(func(s: Seat) -> Array:
				return [s.manager_name, s.club_name, s.is_taken]),
			"clubs": clubs.map(func(c: Club) -> Array:
				return [c.id, c.club_name, c.league, c.rating])}


static func from_data(data: Dictionary) -> SessionLobby:
	var lobby := SessionLobby.new()
	lobby.career_name = str(data.get("name", ""))
	lobby.is_of_players = data.get("players") == true
	lobby.is_championship = data.get("championship") == true
	for league: Variant in _rows(data, "leagues"):
		lobby.leagues.append(str(league))
	for row: Variant in _rows(data, "managers"):
		if row is Array and row.size() == 3:
			var seat := Seat.new()
			seat.manager_name = str(row[0])
			seat.club_name = str(row[1])
			seat.is_taken = row[2] == true
			lobby.managers.append(seat)
	for row: Variant in _rows(data, "clubs"):
		if row is Array and row.size() == 4:
			var club := Club.new()
			club.id = int(row[0])
			club.club_name = str(row[1])
			club.league = int(row[2])
			club.rating = int(row[3])
			lobby.clubs.append(club)
	return lobby


static func _rows(data: Dictionary, key: String) -> Array:
	return data[key] if data.get(key) is Array else []
