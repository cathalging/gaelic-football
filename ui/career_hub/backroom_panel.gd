extends VBoxContainer
## The backroom team: who does each job, how good they are, what that does, and what it costs.

signal hire_requested(job: int, level: int)
signal left_to_assistant(task: int, on: bool)

var _career: Career = null


func _ready() -> void:
	for task in Delegation.TASKS.size():
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override(&"separation", 0)
		var box := CheckBox.new()
		box.text = Delegation.TASKS[task][0]
		box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.toggled.connect(func(on: bool) -> void: left_to_assistant.emit(task, on))
		cell.add_child(box)
		var help := Label.new()
		help.text = Delegation.TASKS[task][1]
		help.theme_type_variation = &"SmallLabel"
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(help)
		%Tasks.add_child(cell)


func show_career(career: Career) -> void:
	_career = career
	var club := career.managed_club
	for task in %Tasks.get_child_count():
		(%Tasks.get_child(task).get_child(0) as CheckBox).set_pressed_no_signal(
				Delegation.is_left(career.managers[career.seat], task))
	if club.county_id != 0:
		%Cost.text = "Your helpers are with the county. They will be there when you go back."
	elif club.is_county:
		var left := Backroom.levels_allowed(club) - Backroom.levels_used(club)
		%Cost.text = "Your board pays for %d levels of help, wherever you want it. %s A bigger county gets more, and so does one with a delighted board." % [
				Backroom.levels_allowed(club), "You have %d left." % left if left > 0 else "All of it is in use."]
	else:
		%Cost.text = "Each level costs %s a week, out of the club's balance. You pay %s a week now, beside %s for the players." % [
				PlayerMarket.money_text(Backroom.pay(club)), PlayerMarket.money_text(Backroom.weekly_cost(club)),
				PlayerMarket.money_text(Finance.wages(club))]
	# Filling the page again takes the focus from the button that was pressed.
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var pressed: String = focus.get_meta("key", "") if focus != null and is_ancestor_of(focus) else ""
	for child in %Jobs.get_children():
		%Jobs.remove_child(child)
		child.queue_free()
	for job: int in Backroom.jobs_at(club):
		%Jobs.add_child(_line(club, job, pressed))


func _line(club: ClubData, job: int, focused: String) -> Control:
	var row: Array = Backroom.JOBS[job]
	var level := Backroom.level(club, job)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 20)

	var frame := PanelContainer.new()
	frame.theme_type_variation = &"WellPanel"
	var portrait := PlayerLook.new()
	portrait.close_up = true
	portrait.custom_minimum_size = Vector2(84, 84)
	frame.add_child(portrait)
	line.add_child(frame)
	var full_name := People.name_of(_career, row[0], club)
	portrait.show_look(People.look_of(full_name), People.clothes_of(full_name, club))

	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override(&"separation", 0)
	line.add_child(words)
	var title := Label.new()
	title.text = "%s, %s" % [full_name, row[0].to_lower()]
	words.add_child(title)
	var now := Label.new()
	now.theme_type_variation = &"SmallLabel"
	now.text = "%s %s" % [row[1], Backroom.effect_text(job, level)]
	words.add_child(now)
	if level < Backroom.MOST:
		var next := Label.new()
		next.theme_type_variation = &"SmallLabel"
		next.text = "Next level: %s" % Backroom.effect_text(job, level + 1)
		words.add_child(next)

	line.add_child(_button("-", job, level - 1, level > 0, "", focused))
	var bar := ProgressBar.new()
	bar.max_value = Backroom.MOST
	bar.value = level
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(130, 28)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	var problem := Backroom.problem(club, job)
	line.add_child(_button("+", job, level + 1, problem == "", problem, focused))
	return line


func _button(text: String, job: int, level: int, can: bool, why: String, focused: String) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not can
	button.tooltip_text = why
	button.custom_minimum_size = Vector2(64, 60)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.set_meta("key", "%d%s" % [job, text])
	button.pressed.connect(func() -> void: hire_requested.emit(job, level))
	if button.get_meta("key") == focused and can:
		button.ready.connect(button.grab_focus)
	return button
