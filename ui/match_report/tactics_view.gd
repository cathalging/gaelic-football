class_name TacticsView
extends VBoxContainer
## How both teams' tactics worked in a match: what each was told to do, and the numbers that
## show it. `team` is whose side the reader is on, or -1 for nobody's.

const COLUMNS := [1.0, 0.7, 1.7, 0.7, 1.0]   # their widths, against each other


func show_report(report: MatchReport, team: int) -> void:
	for child in %Rows.get_children() + %Notes.get_children():
		child.queue_free()
	var teams := report.teams
	_add_row([teams[0].formation, "", "Formation", "", teams[1].formation], true)
	var last := -1
	for row in TacticsReview.rows(report):
		var is_new := row.choice != last
		last = row.choice
		var name_of := TacticsChoices.CHOICES[row.choice]["name"] as String if row.choice != -1 else ""
		if is_new and name_of != "":
			_add_row([TacticsReview.option_of(report, 0, row.choice), "", name_of, "",
					TacticsReview.option_of(report, 1, row.choice)], true)
		_add_row(["", row.values[0], row.title, row.values[1], ""], false)
	if team == -1:
		return
	for note in TacticsReview.notes(report, team):
		var label := Label.new()
		label.text = note.text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override(&"font_color", PlayerTable.GOOD if note.good > 0 else PlayerTable.BAD)
		%Notes.add_child(label)
	if %Notes.get_child_count() == 0:
		var label := Label.new()
		label.text = "Nothing stands out yet."
		%Notes.add_child(label)


func _add_row(texts: Array, is_setting: bool) -> void:
	for i in texts.size():
		var label := Label.new()
		label.text = texts[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_stretch_ratio = COLUMNS[i]
		if not is_setting or i != 2:
			label.theme_type_variation = &"SmallLabel"
		if is_setting:
			label.add_theme_color_override(&"font_color", get_theme_color(&"font_color", &"HeadingLabel"))
		%Rows.add_child(label)
