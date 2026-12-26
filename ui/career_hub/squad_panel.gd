extends VBoxContainer
## The line-up, laid out as on the pitch with the forwards at the top, and the substitutes
## and the details of one player beside it. Press one player and then another to swap them.

signal swap_requested(a: int, b: int)
signal best_requested

## Places in ClubData.squad on each row, from the forwards back to the goalkeeper.
const ROWS: Array[Array] = [[12, 13, 14], [9, 10, 11], [7, 8], [4, 5, 6], [1, 2, 3], [0]]
const ROLE_NAMES := {"GK": "Goalkeeper", "DEF": "Back", "MID": "Midfielder", "FWD": "Forward"}
const HINT := "Press a player, then another to swap them."

var _club: ClubData = null
var _season := 0
var _buttons: Array[Button] = []   # by place in the squad
var _picked := -1


func show_club(club: ClubData, season: int) -> void:
	_club = club
	_season = season
	_picked = -1
	if _buttons.size() != club.squad.size():
		_build(club.squad.size())
	for i in _buttons.size():
		_buttons[i].text = _label(i)
	_refresh_picked()


func _build(squad_size: int) -> void:
	for child in %Pitch.get_children() + %Bench.get_children():
		child.queue_free()
	_buttons.clear()
	_buttons.resize(squad_size)
	for row in ROWS:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		%Pitch.add_child(line)
		for place: int in row:
			_add_button(place, line)
	for place in range(SquadRules.STARTERS, squad_size):
		_add_button(place, %Bench)


func _add_button(place: int, parent: Control) -> void:
	var button := Button.new()
	button.toggle_mode = true
	button.clip_text = true
	button.custom_minimum_size = Vector2(270, 0)
	button.size_flags_horizontal = Control.SIZE_FILL if place < SquadRules.STARTERS \
			else Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_player_pressed.bind(place))
	button.focus_entered.connect(_show_details.bind(place))
	button.mouse_entered.connect(_show_details.bind(place))
	parent.add_child(button)
	_buttons[place] = button


func _label(place: int) -> String:
	var p := _club.squad[place]
	var surname := p.display_name.get_slice(" ", 1)
	if place < SquadRules.STARTERS:
		return "%d %s\n%s %d" % [place + 1, surname, p.position,
				SquadRules.rating(p, SquadRules.LINE_UP[place])]
	return "%s %s %d" % [surname, p.position, SquadRules.natural_rating(p)]


func _show_details(place: int) -> void:
	var p := _club.squad[place]
	var contract := "" if p.wage == 0 else "\nWorth %s, paid %s a week until %d" % [
		PlayerMarket.money_text(PlayerMarket.value(p, _season)),
		PlayerMarket.money_text(p.wage), p.contract_until,
	]
	%Details.text = "%s\n%s, age %d, %s\nPace %d  Passing %d\nShooting %d  Tackling %d\nStamina %d" % [
		p.display_name, ROLE_NAMES[p.position], p.age, p.nationality,
		p.pace, p.passing, p.shooting, p.tackling, p.stamina,
	] + contract


func _on_player_pressed(place: int) -> void:
	if _picked == -1:
		_picked = place
	elif _picked == place:
		_picked = -1
	else:
		swap_requested.emit(_picked, place)   # comes back through show_club()
		_show_details(place)
		return
	_refresh_picked()


func _refresh_picked() -> void:
	for i in _buttons.size():
		_buttons[i].set_pressed_no_signal(i == _picked)
	if _picked == -1:
		%Hint.text = "%s  Team rating %d" % [HINT, SquadRules.team_rating(_club)]
	else:
		%Hint.text = "Swap %s with?" % _club.squad[_picked].display_name


func _on_best_pressed() -> void:
	best_requested.emit()
