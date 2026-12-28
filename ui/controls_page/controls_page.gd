class_name ControlsPage
extends ScrollContainer
## Every control, on the keyboard and a controller, and what it does (see ControlGuide). The How to Play
## screen and the match menu both show it.

const COLUMNS := 4


func _ready() -> void:
	for text: String in ["", "Keyboard", "Controller", ""]:
		_add(text)
	for part: Array in ControlGuide.ALL:
		if part[0] != "":
			_add(part[0], ControlNames.COLOUR)
			for i in COLUMNS - 1:
				_add("")
		for line: Array in part[1]:
			_add(line[0], Color.WHITE)
			_add(ControlGuide.press(line[1], line[2], true), ControlNames.COLOUR)
			_add(ControlGuide.press(line[1], line[2], false), ControlNames.COLOUR)
			_add(line[3])


func _add(text: String, colour := Color.TRANSPARENT) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	if colour != Color.TRANSPARENT:
		label.add_theme_color_override("font_color", colour)
	if %Grid.get_child_count() % COLUMNS == COLUMNS - 1:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Grid.add_child(label)
