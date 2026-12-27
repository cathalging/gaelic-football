extends VBoxContainer
## The manager themselves: who they are, how they have done and what they are good at, with points to
## spend on getting better. Whoever hasn't said who they are yet is asked here.

signal profile_saved(form: ManagerForm)
signal skill_chosen(skill: int)

var _manager: ManagerData = null
var _is_editing := false


func show_career(career: Career) -> void:
	_manager = career.managers[career.seat]
	var profile := _manager.profile
	if _is_editing and profile != null:   # nothing they are in the middle of is lost
		return
	_show_editing(profile == null)
	if profile == null:
		return
	%Look.show_look(profile.look, Bainisteoir.kit(profile, _manager.club))
	%Name.text = Managers.name_of(career, career.seat)
	%About.text = "%s from %s, age %d\n%s" % [Bainisteoir.BACKGROUNDS[profile.background][0], profile.home,
			profile.age, Bainisteoir.BACKGROUNDS[profile.background][1]]
	var played := _manager.won + _manager.drawn + _manager.lost
	%Record.text = "No matches yet" if played == 0 else "Played %d   Won %d   Drawn %d   Lost %d" % [
			played, _manager.won, _manager.drawn, _manager.lost]
	%Honours.text = "Nothing won yet" if _manager.honours.is_empty() \
			else "\n".join(_manager.honours.slice(-6))
	%Points.text = "You learn from every season: a point for finishing it, for each of the board's targets you meet, and for winning something." \
			if profile.points == 0 else "You have %s to spend." % (
			"a point" if profile.points == 1 else "%d points" % profile.points)
	_fill_skills(profile)


func _fill_skills(profile: ManagerProfile) -> void:
	for child in %Skills.get_children():
		%Skills.remove_child(child)
		child.queue_free()
	for skill in Bainisteoir.SKILLS.size():
		var level := profile.skills[skill]
		var line := HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 16)
		var title := Label.new()
		title.text = Bainisteoir.SKILLS[skill][0]
		title.custom_minimum_size.x = 170
		line.add_child(title)
		var bar := ProgressBar.new()
		bar.max_value = Bainisteoir.MOST
		bar.value = level
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(220, 24)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(bar)
		var number := Label.new()
		number.text = "%d of %d" % [level, Bainisteoir.MOST]
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(number)
		if profile.points > 0 and level < Bainisteoir.MOST:
			var button := Button.new()
			button.theme_type_variation = &"SmallButton"
			button.text = "Improve"
			button.pressed.connect(skill_chosen.emit.bind(skill))
			line.add_child(button)
		%Skills.add_child(line)
		var help := Label.new()
		help.theme_type_variation = &"SmallLabel"
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.text = Bainisteoir.effect_text(skill, level)
		%Skills.add_child(help)


func _show_editing(on: bool) -> void:
	_is_editing = on
	%Profile.visible = not on
	%Creator.visible = on
	%Intro.visible = on and _manager.profile == null
	if on:
		%Creator.edit(_manager)


func _on_change_pressed() -> void:
	_show_editing(true)
	%Creator.focus_first()


func _on_creator_finished() -> void:
	_is_editing = false
	profile_saved.emit(%Creator.form())   # comes back through show_career()
