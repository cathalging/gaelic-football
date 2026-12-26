extends VBoxContainer
## The managed club's training: how hard, and what on. Below it, who has come on or slipped
## most this season.

signal training_chosen(intensity: int, focus: int)

const MOVERS := 5

var _intensity: Array[Button] = []
var _focus: Array[Button] = []
var _club: ClubData = null


func _ready() -> void:
	_intensity = _buttons(%Intensity, SquadLife.INTENSITY_NAMES, func(i: int) -> void:
		training_chosen.emit(i, _club.training_focus))
	_focus = _buttons(%Focus, SquadLife.FOCUS_NAMES, func(i: int) -> void:
		training_chosen.emit(_club.training_intensity, i))


func show_club(club: ClubData) -> void:
	_club = club
	_intensity[club.training_intensity].set_pressed_no_signal(true)
	_focus[club.training_focus].set_pressed_no_signal(true)
	%IntensityHelp.text = SquadLife.INTENSITY_HELP[club.training_intensity]
	var attributes: Array = SquadLife.FOCUS_ATTRIBUTES[club.training_focus]
	%FocusHelp.text = "Everything improves at the same rate." if attributes.is_empty() \
			else "%s improve faster, and the rest slower." % " and ".join(attributes).capitalize()
	var movers := club.squad.filter(func(p: PlayerData) -> bool: return _change(p) != 0)
	movers.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return _change(a) > _change(b))
	%Improved.text = _list(movers.filter(func(p: PlayerData) -> bool: return _change(p) > 0))
	movers.reverse()
	%Slipped.text = _list(movers.filter(func(p: PlayerData) -> bool: return _change(p) < 0))


func _list(players: Array) -> String:
	if players.is_empty():
		return "Nobody yet"
	return "\n".join(players.slice(0, MOVERS).map(func(p: PlayerData) -> String:
		return "%+d  %s, %d, now %d" % [_change(p), p.display_name, p.age,
				SquadRules.natural_rating(p)]))


func _change(p: PlayerData) -> int:
	return SquadRules.natural_rating(p) - p.season_start_rating if p.season_start_rating > 0 else 0


func _buttons(row: Control, names: Array[String], on_press: Callable) -> Array[Button]:
	var out: Array[Button] = []
	var group := ButtonGroup.new()
	for i in names.size():
		var button := Button.new()
		button.text = names[i]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(on_press.bind(i))
		row.add_child(button)
		out.append(button)
	return out
