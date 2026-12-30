class_name BenchPage
extends VBoxContainer
## The team during a match: who is on, how they are doing and how much energy they have left,
## and the substitutes. Press a player and then a substitute to bring them on, or two players to
## have them switch places. Both are reported as MatchSquad orders.

signal ordered(kind: String, numbers: Array[int])

const PITCH_WIDTH := 800.0
const HINT := "Press a player, then a substitute to bring on or another player to switch with."

var _squad: MatchSquad = null
var _minute := 0
var _buttons: Dictionary[int, Button] = {}   # by player id
var _texts: Dictionary[int, String] = {}     # what each button says while nobody is picked
var _picked := 0   # a player id, or 0


func show_squad(squad: MatchSquad, minute: int) -> void:
	_squad = squad
	_minute = minute
	_picked = 0
	_buttons.clear()
	_texts.clear()
	for list: Node in [%Pitch, %Bench, %Waiting]:
		for child in list.get_children():
			child.queue_free()
	for row in Formation.rows_of(squad.tactics):
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		%Pitch.add_child(line)
		for place: int in row:
			_add_on_pitch(place, line, minf(270.0, PITCH_WIDTH / row.size()))
	for p in squad.bench:
		_add_button(p, "%d %s\n%s %d  %d%%" % [squad.shirt_of(p), _surname(p), p.position,
				SquadRules.natural_rating(p), p.condition], %Bench)
	for i in squad.waiting.size():
		_add_waiting(i)
	%WaitingHeading.visible = not squad.waiting.is_empty()
	%BenchHeading.text = "Substitutes, %d left" % squad.subs_left
	%Assistant.selected = int(squad.has_assistant)
	_refresh_picked()


func _add_on_pitch(place: int, line: Control, width: float) -> void:
	var p := _squad.players[place]
	var how := "%.1f  %d%%" % [_squad.stats[place].rating, _squad.energy(place, _minute)]
	if p in _squad.hurt:
		how = "Hurt"
	elif not _squad.is_on(place):
		how = "Sent off" if _squad.away[p] == MatchSquad.NEVER else "Sin bin, back %d'" % _squad.away[p]
	var button := _add_button(p, "%d %s\n%s" % [_squad.shirt_of(p), _surname(p), how], line)
	button.custom_minimum_size.x = width
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _add_button(p: PlayerData, text: String, parent: Control) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"SmallButton"
	button.toggle_mode = true
	button.clip_text = true
	button.text = text
	button.size_flags_horizontal = Control.SIZE_FILL if parent is HBoxContainer \
			else Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_player_pressed.bind(p.id))
	parent.add_child(button)
	_buttons[p.id] = button
	_texts[p.id] = text
	return button


func _add_waiting(i: int) -> void:
	var d := _squad.waiting[i]
	var names := d.numbers.map(func(id: int) -> String: return _surname(_squad.player_by_id(id)))
	for id in d.numbers:
		_buttons[id].disabled = true
	var button := Button.new()
	button.theme_type_variation = &"SmallButton"
	button.text = ("%s off, %s on" if d.kind == MatchSquad.SUBSTITUTE else "%s and %s switch") % names
	button.tooltip_text = "Press to call it off"
	button.pressed.connect(_order.bind(MatchSquad.CANCEL_CHANGE, [i]))
	%Waiting.add_child(button)


func _on_player_pressed(id: int) -> void:
	if _picked == 0 or _picked == id:
		_picked = id if _picked == 0 else 0
		_refresh_picked()
		return
	var first_on := _is_on(_picked)
	var second_on := _is_on(id)
	if first_on != second_on and _squad.away.has(_squad.player_by_id(_picked if first_on else id)):
		_picked = id   # nobody can come on for them
		_refresh_picked()
	elif first_on and second_on:
		_order(MatchSquad.SWITCH_PLACES, [_picked, id])
	elif first_on:
		_order(MatchSquad.SUBSTITUTE, [_picked, id])
	elif second_on:
		_order(MatchSquad.SUBSTITUTE, [id, _picked])
	else:   # two substitutes: take the second instead
		_picked = id
		_refresh_picked()


func _refresh_picked() -> void:
	for id in _buttons:
		_buttons[id].set_pressed_no_signal(id == _picked)
		_show_worth(id)
	if _picked == 0:
		%Hint.text = HINT + " Changes are made when the ball is next dead."
	else:
		%Hint.text = "%s for whom?" % _squad.player_by_id(_picked).display_name \
				if not _is_on(_picked) else "%s off, or to switch with whom?" \
				% _squad.player_by_id(_picked).display_name
		%Hint.text += " The numbers are rating points the team would gain or lose, tiredness included."


## While somebody is picked, say on everyone they could be changed with what it would do.
func _show_worth(id: int) -> void:
	var button := _buttons[id]
	var color := Color.TRANSPARENT
	button.text = _texts[id]
	if _picked != 0 and id != _picked and (_is_on(id) or _is_on(_picked)):
		var worth := _squad.change_worth(_picked, id, _minute)
		button.text = "%s\n%+d" % [_texts[id].get_slice("\n", 0), worth]
		color = PlayerTable.GOOD if worth > 0 else PlayerTable.BAD if worth < 0 else color
	for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
		if color == Color.TRANSPARENT:
			button.remove_theme_color_override(state)
		else:
			button.add_theme_color_override(state, color)


func _is_on(id: int) -> bool:
	return _squad.players.any(func(p: PlayerData) -> bool: return p.id == id)


func _order(kind: String, numbers: Array) -> void:
	var typed: Array[int] = []
	typed.assign(numbers)
	%Assistant.grab_focus()   # the pressed button is about to be replaced
	ordered.emit(kind, typed)


func _on_assistant_changed(index: int) -> void:
	_order(MatchSquad.SET_ASSISTANT, [index])


func _surname(p: PlayerData) -> String:
	return p.display_name.get_slice(" ", 1)
