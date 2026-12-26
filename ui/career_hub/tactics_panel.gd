extends VBoxContainer
## The managed club's tactics: a row of three buttons for each of TacticsChoices.CHOICES.

signal option_chosen(choice: int, option: int)

var _buttons: Array[Array] = []   # [choice][option]


func _ready() -> void:
	for choice in TacticsChoices.CHOICES.size():
		_add_choice(choice)


func show_club(club: ClubData) -> void:
	for choice in _buttons.size():
		var current := TacticsChoices.current(club.tactics, choice)
		for option in _buttons[choice].size():
			(_buttons[choice][option] as Button).set_pressed_no_signal(option == current)


func _add_choice(choice: int) -> void:
	var data := TacticsChoices.CHOICES[choice]
	var block := VBoxContainer.new()
	add_child(block)
	var line := HBoxContainer.new()
	block.add_child(line)
	var heading := Label.new()
	heading.theme_type_variation = &"HeadingLabel"
	heading.text = data["name"]
	heading.custom_minimum_size.x = 300.0
	line.add_child(heading)
	var group := ButtonGroup.new()
	var row: Array[Button] = []
	for option in data["options"].size():
		var button := Button.new()
		button.text = data["options"][option]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: option_chosen.emit(choice, option))
		line.add_child(button)
		row.append(button)
	_buttons.append(row)
	var help := Label.new()
	help.theme_type_variation = &"SmallLabel"
	help.text = data["help"]
	block.add_child(help)
