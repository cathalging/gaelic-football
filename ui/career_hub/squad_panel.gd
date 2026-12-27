extends VBoxContainer
## The line-up, laid out as on the pitch with the forwards at the top, and the substitutes
## and the details of one player beside it. Press one player and then another to swap them.

signal swap_requested(a: int, b: int)
signal best_requested

## For somebody who doesn't pick the team, such as a player: it can be looked at, not changed.
@export var is_read_only := false

const PITCH_WIDTH := 830.0
const HINT := "Press a player to see what every swap would do."
const LINES: Array[String] = ["Goal", "Defence", "Midfield", "Attack"]
const GOOD := PlayerTable.GOOD
const BAD := PlayerTable.BAD
const MISPLACED := Color8(255, 196, 92)
const TIRED := 80   # energy below this is worth a warning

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
	var gain := SquadRules.best_change(club)
	%Best.text = "Pick best team (%+d)" % gain if gain > 0 else "Best team is picked"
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
	button.theme_type_variation = &"SmallButton"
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
	if _picked != -1 and _picked != place:
		return ("%d %s\n%s" if place < SquadRules.STARTERS else "%s%s %s") % [
				place + 1 if place < SquadRules.STARTERS else "", surname, _swap_text(place)]
	if place < SquadRules.STARTERS:
		return "%d %s\n%s %d  %d%%" % [place + 1, surname, p.position,
				SquadRules.rating(p, _roles[place]), p.condition]
	return "%s %s %d  %s" % [surname, p.position, SquadRules.natural_rating(p),
			"out" if p.injury_weeks > 0 else "%d%%" % p.condition]


## What swapping the picked player with this one would do to the team.
func _swap_text(place: int) -> String:
	if place >= SquadRules.STARTERS and _picked >= SquadRules.STARTERS:
		return ""
	return "%+d" % SquadRules.swap_change(_club, _picked, place)


func _color(place: int) -> Color:
	var p := _club.squad[place]
	if _picked != -1 and _picked != place:
		var text := _swap_text(place)
		return Color.TRANSPARENT if text in ["", "+0"] else GOOD if text.begins_with("+") else BAD
	if p == own_player:
		return GOOD
	if p.injury_weeks > 0 or p.condition < TIRED:
		return BAD
	return MISPLACED if place < SquadRules.STARTERS and p.position != _roles[place] else Color.TRANSPARENT


func _show_details(place: int) -> void:
	var p := _club.squad[place]
	var role := _roles[place] if place < SquadRules.STARTERS else p.position
	var lines: Array[String] = ["%s, %s   Energy %d%%, form %s, morale %s" % [p.display_name,
			PlayerWords.ROLE_NAMES[p.position].to_lower(), p.condition, PlayerWords.form(p).to_lower(),
			PlayerWords.morale(p).to_lower()]]
	if p.injury_weeks > 0:
		lines[0] += "   Out for %s with %s" % [SquadLife.weeks_text(p.injury_weeks), p.injury]
	lines.append(PlayerWords.in_role(p, role))
	%Details.text = "\n".join(lines)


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
		_buttons[i].text = _label(i)
		var color := _color(i)
		for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
			if color == Color.TRANSPARENT:
				_buttons[i].remove_theme_color_override(state)
			else:
				_buttons[i].add_theme_color_override(state, color)
	_show_lines()
	if is_read_only:
		%Hint.text = "The team for the next match, as the manager has it now. Team rating %d" \
				% SquadRules.team_rating(_club)
	elif _picked == -1:
		%Hint.text = HINT
	else:
		%Hint.text = "Swap %s with whom? The numbers are rating points the team would gain or lose." \
				% _club.squad[_picked].display_name


func _show_lines() -> void:
	var ratings := SquadRules.line_ratings(_club)
	var words: Array[String] = []
	for i in LINES.size():
		if ratings[i] > 0:
			words.append("%s %d" % [LINES[i], ratings[i]])
	%Lines.text = "This week:  %s" % "   ".join(words)


func _on_best_pressed() -> void:
	best_requested.emit()
