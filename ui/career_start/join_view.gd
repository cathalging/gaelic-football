extends VBoxContainer
## Joining a career on a friend's computer: its address and code, and then a manager to carry on as
## or a club to take over. In a Player Career it is a player to carry on as, or a new one to create.
## CareerManager.joined fires once that is done.

## They want to join a Player Career with a new player, at one of the lobby's clubs.
signal new_player_wanted(lobby: SessionLobby)

## Join Player Careers, and not managers'.
@export var of_players := false
## Join championships on their own, and not careers.
@export var of_championship := false

var _lobby: SessionLobby = null
var _choices: Array[SessionLobby.Club] = []   # in the order of %Club


func _ready() -> void:
	CareerManager.lobby_opened.connect(_on_lobby_opened)
	CareerManager.joining_failed.connect(_on_failed)


func open() -> void:
	visible = true
	%Address.text = GameManager.settings.friend_address
	%Code.text = GameManager.settings.friend_code
	_show_connecting(false)
	%Lobby.visible = false
	%Status.text = "Your friend finds both on their %s screen, once they let others join." \
			% ("Friends" if of_players or of_championship else "Managers")
	if of_championship:
		%Heading.text = "Join a friend's championship"
		%Take.text = "Play with them"
	(%Address if %Address.text == "" else %Code if %Code.text == "" else %Connect).grab_focus()


func show_problem(text: String) -> void:
	%Status.text = text


func _show_connecting(on: bool) -> void:
	%Connect.disabled = on
	%Connect.text = "Connecting…" if on else "Connect"


func _on_connect_pressed() -> void:
	GameManager.settings.friend_address = %Address.text.strip_edges()
	GameManager.settings.friend_code = %Code.text.strip_edges()
	GameManager.settings.save()
	_show_connecting(true)
	%Status.text = ""
	CareerManager.join_career(%Address.text, %Code.text)


func _on_field_submitted(_text: String) -> void:
	if not %Connect.disabled:
		_on_connect_pressed()


func _on_failed(why: String) -> void:
	%Status.text = why
	if not CareerManager.is_guest():   # the connection is gone too
		_show_connecting(false)
		%Lobby.visible = false


## The host sends this again whenever what is left to choose from changes.
func _on_lobby_opened(lobby: SessionLobby) -> void:
	if lobby.is_championship != of_championship:
		CareerManager.stop_sharing()
		_on_failed("That is a championship. Join it from the Championship screen." if lobby.is_championship \
				else "That is a career. Join it from its screen on the main menu.")
		return
	if lobby.is_of_players != of_players:
		CareerManager.stop_sharing()
		_on_failed("That is a %s Career. Join it from the %s Career screen." % (["Player", "Player"] \
				if lobby.is_of_players else ["Manager", "Manager"]))
		return
	var is_first: bool = not %Lobby.visible
	%TakeRow.visible = not of_players
	%NewPlayer.visible = of_players
	%NewPlayer.disabled = lobby.clubs.is_empty()
	%NewPlayer.text = "Create a player" if not lobby.clubs.is_empty() else "Nobody new can join just now"
	_lobby = lobby
	%Lobby.visible = true
	%Connect.text = "Connected"
	%CareerName.text = lobby.career_name
	for child in %Seats.get_children():
		%Seats.remove_child(child)
		child.queue_free()
	for i in lobby.managers.size():
		var seat := lobby.managers[i]
		var button := Button.new()
		button.custom_minimum_size.y = 60
		button.disabled = seat.is_taken
		button.text = "%s, %s%s" % [seat.manager_name, seat.club_name, " (playing)" if seat.is_taken else ""]
		button.pressed.connect(CareerManager.take_seat.bind(i))
		%Seats.add_child(button)
	var league: int = maxi(%League.selected, 0)
	%League.clear()
	for title in lobby.leagues:
		%League.add_item(title)
	%League.select(mini(league, lobby.leagues.size() - 1))
	_fill_clubs()
	if is_first:
		%Name.text = GameManager.settings.manager_name
		%Status.text = ""
		(%NewPlayer if of_players else %Name).grab_focus()


func _fill_clubs() -> void:
	%Club.clear()
	_choices.clear()
	for club in _lobby.clubs:
		if club.league == %League.selected + 1:
			_choices.append(club)
			%Club.add_item("%s (%d)" % [club.club_name, club.rating])
	%Take.disabled = _choices.is_empty()


func _on_league_selected(_index: int) -> void:
	_fill_clubs()


func _on_new_player_pressed() -> void:
	new_player_wanted.emit(_lobby)


func _on_take_pressed() -> void:
	if %Club.selected == -1:
		return
	GameManager.settings.manager_name = %Name.text.strip_edges()
	GameManager.settings.save()
	CareerManager.take_club(_choices[%Club.selected].id, %Name.text)
