extends VBoxContainer
## The managed club's training: how hard, and what on. Below it, who has come on or slipped
## most this season.

signal training_chosen(intensity: int, focus: int)

const MOVERS := 3

var _club: ClubData = null


func _ready() -> void:
	%Intensity.set_options(SquadLife.INTENSITY_NAMES)
	%Focus.set_options(SquadLife.FOCUS_NAMES)
	%Intensity.chosen.connect(func(i: int) -> void: training_chosen.emit(i, _club.training_focus))
	%Focus.chosen.connect(func(i: int) -> void: training_chosen.emit(_club.training_intensity, i))


func show_career(career: Career) -> void:
	var club := career.managed_club
	_club = club
	%Intensity.selected = club.training_intensity
	%Focus.selected = club.training_focus
	%IntensityHelp.text = SquadLife.INTENSITY_HELP[club.training_intensity]
	_show_effects(career.managers[career.seat])
	var attributes: Array = SquadLife.FOCUS_ATTRIBUTES[club.training_focus]
	%FocusHelp.text = "Everything improves at the same rate." if attributes.is_empty() \
			else "%s improve faster, and the rest slower." % " and ".join(attributes).capitalize()
	var movers := club.squad.filter(func(p: PlayerData) -> bool: return _change(p) != 0)
	movers.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return _change(a) > _change(b))
	%Improved.text = _list(movers.filter(func(p: PlayerData) -> bool: return _change(p) > 0))
	movers.reverse()
	%Slipped.text = _list(movers.filter(func(p: PlayerData) -> bool: return _change(p) < 0))


## What each intensity comes to in numbers, with the manager's skills and the backroom team counted.
func _show_effects(manager: ManagerData) -> void:
	for child in %Effects.get_children():
		%Effects.remove_child(child)
		child.queue_free()
	for heading in ["", "Players improve", "Injuries", "Starters' energy for the next match"]:
		_add_cell(heading, true, false)
	for i in SquadLife.INTENSITY_NAMES.size():
		var effects := SquadLife.training_effects(_club, manager, i)
		var energy := 0
		for p in _club.squad.slice(0, SquadRules.STARTERS):
			energy += SquadLife.energy_after_week(_club, manager, p, i)
		energy = roundi(float(energy) / SquadRules.STARTERS)
		var cost := maxi(SquadLife.FRESH - energy, 0) * 0.2
		var is_now := i == _club.training_intensity
		_add_cell(SquadLife.INTENSITY_NAMES[i], false, is_now)
		_add_cell(_compared(effects.x, "faster", "slower"), false, is_now)
		_add_cell(_compared(effects.y, "more", "fewer"), false, is_now)
		_add_cell("%d%%, %s" % [energy, "fresh" if cost == 0.0 else "so they play %.0f%% worse" % ceilf(cost)], false, is_now)
	var own := _club.squad.filter(func(p: PlayerData) -> bool: return p.own_training > 0)
	%Own.text = "Nobody is working on something of their own. Open a player on the Squad screen to set it." if own.is_empty() \
			else "Working on something of their own: %s." % ", ".join(own.map(func(p: PlayerData) -> String:
				return "%s (%s)" % [p.display_name, PlayerFactory.ATTRIBUTES[p.own_training - 1]]))


func _compared(percent: int, more: String, less: String) -> String:
	return "as usual" if percent == 0 else "%d%% %s" % [absi(percent), more if percent > 0 else less]


func _add_cell(text: String, is_heading: bool, is_now: bool) -> void:
	var label := Label.new()
	label.text = text
	if is_heading:
		label.theme_type_variation = &"SmallLabel"
	elif is_now:
		label.add_theme_color_override(&"font_color", get_theme_color(&"font_color", &"HeadingLabel"))
	%Effects.add_child(label)


func _list(players: Array) -> String:
	if players.is_empty():
		return "Nobody yet"
	return "\n".join(players.slice(0, MOVERS).map(func(p: PlayerData) -> String:
		return "%+d  %s, %d, now %d" % [_change(p), p.display_name, p.age,
				SquadRules.natural_rating(p)]))


func _change(p: PlayerData) -> int:
	return SquadRules.natural_rating(p) - p.season_start_rating if p.season_start_rating > 0 else 0
