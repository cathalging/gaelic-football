extends HBoxContainer
## Everything about one of the manager's own players: what they are good at, how they would play today and
## why, a word with them, and what they work on by themselves.

signal talked(player_id: int, talk: int)
signal training_chosen(player_id: int, attribute: int)
signal closed

const BAR := Vector2(150, 24)

var _player: PlayerData = null
var _club: ClubData = null
var _career: Career = null
## What came of the last talk, and with whom.
var _reaction := ""
var _reaction_of := 0


func _ready() -> void:
	var names: Array[String] = ["With the team"]
	for attribute in PlayerFactory.ATTRIBUTES:
		names.append(attribute.capitalize())
	%Own.set_options(names, true)
	%Own.chosen.connect(func(i: int) -> void: training_chosen.emit(_player.id, i))
	for i in ManManagement.TALKS.size():
		var button := Button.new()
		button.text = ManManagement.TALKS[i][0]
		button.tooltip_text = ManManagement.TALKS[i][1]
		button.pressed.connect(_on_talk_pressed.bind(i))
		%Talks.add_child(button)
	%TalkHelp.text = "\n".join(ManManagement.TALKS.map(func(row: Array) -> String:
		return "%s: %s" % [row[0], row[1]]))


func show_player(career: Career, p: PlayerData) -> void:
	_player = p
	_career = career
	_club = career.managed_club
	var place := _club.squad.find(p)
	%Look.show_look(Appearance.look_of(p), Appearance.home_kit_of(_club), place + 1)
	%Name.text = p.display_name
	%About.text = "%s, age %d, %s\n%s\n%s" % [PlayerWords.ROLE_NAMES[p.position], p.age, p.nationality,
			PlayerWords.in_the_air(p), PlayerWords.promise(p)]
	%KnownFor.text = PlayerStyle.text(p)   # beside the numbers, as there is no room for it under the rest
	%KnownFor.visible = %KnownFor.text != ""
	%Nature.text = "%s. %s" % [Nature.name_of(p), " ".join([Nature.about(p), FallingOut.about(_club, p)]).strip_edges()]
	if not SquadLife.is_available(p):
		%About.text += "\n" + PlayerWords.out_text(p)
	%Season.text = _season_text(career, p)
	_fill_attributes(p)
	_fill_reasons(p)
	%Own.selected = p.own_training
	%OwnHelp.text = "Trains on what the team trains on." if p.own_training == 0 \
			else "%s improves about twice as fast, and the rest slower." % PlayerFactory.ATTRIBUTES[p.own_training - 1].capitalize()
	for button: Button in %Talks.get_children():
		button.disabled = p.talk_rest > 0
	%Reaction.visible = p.talk_rest > 0
	%TalkHelp.visible = p.talk_rest == 0
	%Reaction.text = "%sYou can talk again in %s." % [_reaction + "\n" if _reaction_of == p.id else "",
			SquadLife.weeks_text(p.talk_rest)]


func _season_text(career: Career, p: PlayerData) -> String:
	for s in p.seasons:
		if s.season == career.season and s.appearances > 0:
			return "This season: %d %s, scored %d-%02d%s, average rating %.1f" % [s.appearances,
					"match" if s.appearances == 1 else "matches", s.goals, s.points,
					" (%d from outside the arc)" % s.two_pointers if s.two_pointers > 0 else "", s.average_rating()]
	return "Hasn't played this season"


func _fill_attributes(p: PlayerData) -> void:
	_clear(%Attributes)
	_add_bar(%Attributes, "Rating", SquadRules.natural_rating(p), str(SquadRules.natural_rating(p)))
	for attribute in PlayerFactory.ATTRIBUTES:
		_add_bar(%Attributes, attribute.capitalize(), p.get(attribute), str(p.get(attribute)))


## How they would play now, and what makes it so.
func _fill_reasons(p: PlayerData) -> void:
	_clear(%Reasons)
	var reasons := SquadLife.match_reasons(p)
	_add_bar(%Reasons, "Energy", p.condition, "%d%%   %s" % [p.condition, _percent(reasons[0])])
	_add_bar(%Reasons, "Form", p.form, "%s   %s" % [PlayerWords.form(p), _percent(reasons[1])])
	_add_bar(%Reasons, "Morale", p.morale, "%s   %s" % [PlayerWords.morale(p), _percent(reasons[2])])
	var total := SquadLife.match_factor(p)
	%Total.text = "Would play at %.0f%% of their ability%s, so about %d today." % [total * 100.0,
			"" if p.lift == 0 else " (team talk %+d%%)" % p.lift, roundi(SquadRules.natural_rating(p) * total)]


func _percent(part: float) -> String:
	return "no effect" if absf(part) < 0.0005 else "%+.1f%%" % (part * 100.0)


func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _add_bar(list: Control, title: String, value: int, text: String) -> void:
	var name_label := Label.new()
	name_label.text = title
	list.add_child(name_label)
	var bar := ProgressBar.new()
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = BAR
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list.add_child(bar)
	var number := Label.new()
	number.text = text
	list.add_child(number)


func focus_first() -> void:
	%Back.grab_focus()


func _on_talk_pressed(talk: int) -> void:
	var result := ManManagement.reaction(_career, _player, talk)
	_reaction = "%s %s." % [result[1], Mail.effects_text(result[0], _player)]
	_reaction_of = _player.id
	talked.emit(_player.id, talk)   # comes back through show_player()
	%Back.grab_focus()


func _on_back_pressed() -> void:
	closed.emit()
