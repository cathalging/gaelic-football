extends HBoxContainer
## The clubs of a kind of career, to pick one from: the leagues down the left, and the clubs
## of the league last pointed at beside them.

signal club_picked(club_name: String)

## The club pressed last, or "" if none has been.
var picked := ""

## In a Player Career, the rating of the player who is choosing. Clubs then say how much they
## would play, and those out of reach can't be picked. 0 for a manager.
var player_rating := 0

var _clubs: Array[ClubData] = []


func show_world(world: String) -> void:
	picked = ""
	_clubs = CareerFactory.clubs_of(world)
	_empty(%Leagues)
	var group := ButtonGroup.new()
	var leagues := CareerFactory.leagues_of(world)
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
		in_reach[club.division - 1] += int(PlayerDeals.prospects(player_rating, club.strength) != "")
	return in_reach.find(in_reach.max())


func _show_league(number: int) -> void:
	_empty(%Clubs)
	for club in _clubs:
		if club.division != number:
			continue
		var button := Button.new()
		button.text = "%s\nTeam rating %d" % [club.club_name, club.strength]
		if player_rating > 0:
			var prospects := PlayerDeals.prospects(player_rating, club.strength)
			button.disabled = prospects == ""
			button.text = "%s, rated %d\n%s" % [club.club_name, club.strength,
					prospects if prospects != "" else "Out of your reach for now"]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_pressed.bind(club.club_name))
		%Clubs.add_child(button)


func _on_pressed(club_name: String) -> void:
	picked = club_name
	club_picked.emit(club_name)


func _empty(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
