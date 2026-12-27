extends VBoxContainer
## The line-up, laid out as on the pitch with the forwards at the top, and the substitutes
## and the details of one player beside it. Press one player and then another to swap them.

signal swap_requested(a: int, b: int)
signal best_requested

## For somebody who doesn't pick the team, such as a player: it can be looked at, not changed.
@export var is_read_only := false

const PITCH_WIDTH := 830.0
const HINT := "Press a player, then another to swap them. The percentage is energy."

## The person's own player in a Player Career, who stands out, or null.
var own_player: PlayerData = null

var _club: ClubData = null
var _season := 0
var _buttons: Array[Button] = []   # by place in the squad
var _picked := -1
var _roles: Array[String] = []
## Places in ClubData.squad on each row, from the forwards back to the goalkeeper.
var _rows: Array[Array] = []


func _ready() -> void:
	%Best.visible = not is_read_only


func show_club(club: ClubData, season: int) -> void:
	_club = club
	_season = season
	_roles = SquadRules.line_up(club)
	_picked = -1
	var rows := Formation.rows_of(club.tactics)
	if _buttons.size() != club.squad.size() or rows != _rows:
		_rows = rows
		_build(club.squad.size())
	for i in _buttons.size():
		_buttons[i].text = _label(i)
		if club.squad[i] == own_player:
			_buttons[i].add_theme_color_override("font_color", MatchReportView.GOOD)
		else:
			_buttons[i].remove_theme_color_override("font_color")
	_show_details(maxi(club.squad.find(own_player), 0))
	_refresh_picked()


func _build(squad_size: int) -> void:
	for child in %Pitch.get_children() + %Bench.get_children():
		child.queue_free()
	_buttons.clear()
	_buttons.resize(squad_size)
	for row in _rows:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		%Pitch.add_child(line)
		for place: int in row:
			_add_button(place, line)
			_buttons[place].custom_minimum_size.x = minf(270.0, PITCH_WIDTH / row.size())
	for place in range(SquadRules.STARTERS, squad_size):
		_add_button(place, %Bench)


func _add_button(place: int, parent: Control) -> void:
	var button := Button.new()
	button.toggle_mode = true
	button.clip_text = true
	if is_read_only or _rows.size() > 6:   # or a formation with many lines would not fit
		button.theme_type_variation = &"SmallButton"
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
		return "%d %s\n%s %d  %d%%" % [place + 1, surname, p.position,
				SquadRules.rating(p, _roles[place]), p.condition]
	return "%s %s %d  %s" % [surname, p.position, SquadRules.natural_rating(p),
			"injured" if p.injury_weeks > 0 else "%d%%" % p.condition]


func _show_details(place: int) -> void:
	var p := _club.squad[place]
	%Details.text = "%s   %s   Form %s, morale %s" % [p.display_name,
			PlayerWords.summary(p, _season).replace("\n", "   "), PlayerWords.form(p).to_lower(),
			PlayerWords.morale(p).to_lower()]


func _on_player_pressed(place: int) -> void:
	if is_read_only:
		_refresh_picked()
		return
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
	if is_read_only:
		%Hint.text = "The team for the next match, as the manager has it now. Team rating %d" \
				% SquadRules.team_rating(_club)
	elif _picked == -1:
		%Hint.text = "%s  Team rating %d" % [HINT, SquadRules.team_rating(_club)]
	else:
		%Hint.text = "Swap %s with?" % _club.squad[_picked].display_name


func _on_best_pressed() -> void:
	best_requested.emit()
