extends HBoxContainer
## The clubs of a kind of career, to pick one from: the leagues down the left, and the clubs
## of the league last pointed at beside them.

signal club_picked(club_name: String)

## The club pressed last, or "" if none has been.
var picked := ""
var picked_id := 0   ## the same club's ClubData.id, in a career

## In a Player Career, the rating of the player who is choosing. Clubs then say how much they
## would play, and those out of reach can't be picked. 0 for a manager.
var player_rating := 0

var _clubs: Array[ClubData] = []
var _ratings: Dictionary[ClubData, int] = {}   # clubs of a career under way: what they are now


func show_world(world: String) -> void:
	_ratings.clear()
	_show(CareerFactory.clubs_of(world), CareerFactory.leagues_of(world))


## The clubs of a Player Career that have room for somebody, as they stand now.
func show_career(career: Career) -> void:
	show_lobby(SessionLobby.of(career, func(_m: ManagerData) -> bool: return true))


## The clubs of a career at another computer that have room for a player.
func show_lobby(lobby: SessionLobby) -> void:
	_ratings.clear()
	var clubs: Array[ClubData] = []
	var leagues: Array[LeagueData] = []
	for row in lobby.clubs:
		var club := ClubData.new()
		club.id = row.id
		club.club_name = row.club_name
		club.division = row.league
		_ratings[club] = row.rating
		clubs.append(club)
	for title in lobby.leagues:
		var league := LeagueData.new()
		league.league_name = title
		leagues.append(league)
	_show(clubs, leagues)


func _show(clubs: Array[ClubData], leagues: Array[LeagueData]) -> void:
	picked = ""
	_clubs = clubs
	_empty(%Leagues)
	var group := ButtonGroup.new()
	for i in leagues.size():
		var button := Button.new()
		button.text = leagues[i].league_name
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.y = 72
		button.pressed.connect(_show_league.bind(i + 1))
		button.focus_entered.connect(func() -> void:
			button.button_pressed = true
			_show_league(i + 1))
		%Leagues.add_child(button)
	(%Leagues.get_child(_first_league(leagues.size())) as Button).grab_focus()


## The place of the league to start on: for a player, the one with the most clubs in reach.
func _first_league(count: int) -> int:
	if player_rating == 0:
		return 0
	var in_reach: Array[int] = []
	in_reach.resize(count)
	for club in _clubs:
		in_reach[club.division - 1] += int(_prospects(club) != "")
	return in_reach.find(in_reach.max())


func _show_league(number: int) -> void:
	_empty(%Clubs)
	for club in _clubs:
		if club.division != number:
			continue
		var button := Button.new()
		button.text = "%s, rated %d\nAsked to %s" % [club.club_name, _strength(club), _aim_text(club)]
		if player_rating > 0:
			var prospects := _prospects(club)
			button.disabled = prospects == ""
			button.text = "%s, rated %d\n%s" % [club.club_name, _strength(club),
					prospects if prospects != "" else "Out of your reach for now"]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_pressed.bind(club))
		%Clubs.add_child(button)


## What the board will ask of a new manager in the league: "win the league".
func _aim_text(club: ClubData) -> String:
	var rivals := _clubs.filter(func(other: ClubData) -> bool: return other.division == club.division)
	var place := rivals.find(club)
	var bigger := 0
	for i in rivals.size():
		var ahead := _strength(rivals[i]) - _strength(club)
		bigger += int(ahead > 0 or (ahead == 0 and i < place))
	var asked := ClubData.new()
	asked.aim_position = Finance.league_aim(bigger, rivals.size())
	return Finance.aim_text(asked).to_lower()


func _strength(club: ClubData) -> int:
	return _ratings.get(club, club.strength)


## What the club would offer the player who is choosing, or "" for nothing.
func _prospects(club: ClubData) -> String:
	return PlayerDeals.prospects(player_rating, _strength(club))


func _on_pressed(club: ClubData) -> void:
	picked = club.club_name
	picked_id = club.id
	club_picked.emit(picked)


func _empty(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
