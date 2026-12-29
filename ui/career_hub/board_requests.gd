extends VBoxContainer
## What a manager can have built and what they can ask the board for, with what each costs.

signal work_wanted(work: int)
signal favour_wanted(favour: int)

const BUTTON_WIDTH := 280


func show_club(career: Career, club: ClubData) -> void:
	%Trust.text = "The board's confidence in you: %d of 100. %s" % [club.board_confidence,
			"Building and favours use some of it up." if club.is_county else "Favours use some of it up."]
	%Columns.vertical = club.is_county   # there is more to build at a professional club, and more room
	_clear(%Works)
	for work: int in Facilities.works_at(club):
		var row: Array = Facilities.WORKS[work]
		var why := Facilities.problem(club, work)
		if why == "Needs a happier board":
			why = "Needs %d confidence" % Facilities.COUNTY_NEEDS
		var price := "Costs %d confidence" % Facilities.COUNTY_COST if club.is_county \
				else "Build for %s" % PlayerMarket.money_text(Facilities.cost(club, work))
		_add_row(%Works, "%s: %d of %d" % [row[0], Facilities.level(club, work), Facilities.MOST],
				"%s Takes %d weeks." % [row[1], row[2]], price if why == "" else why, why == "", work_wanted.emit.bind(work))
	_clear(%Favours)
	for favour: int in BoardFavours.favours_at(club):
		var why := BoardFavours.problem(career, club, favour)
		if why == "Needs a happier board":
			why = "Needs %d confidence" % BoardFavours.FAVOURS[favour][2]
		_add_row(%Favours, BoardFavours.FAVOURS[favour][0], BoardFavours.about(club, favour),
				"Costs %d confidence" % BoardFavours.FAVOURS[favour][3] if why == "" else why, why == "",
				favour_wanted.emit.bind(favour))


func _clear(rows: Control) -> void:
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()


func _add_row(rows: Control, title: String, about: String, action: String, can: bool, pressed: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 0)
	for text: String in [title, about]:
		var label := Label.new()
		label.text = text
		if words.get_child_count() > 0:
			label.theme_type_variation = &"SmallLabel"
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(label)
	row.add_child(words)
	var button := Button.new()
	button.text = action
	button.disabled = not can
	button.theme_type_variation = &"SmallButton"
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, 52)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(pressed)
	row.add_child(button)
	rows.add_child(row)
