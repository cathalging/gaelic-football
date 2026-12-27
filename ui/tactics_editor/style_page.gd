extends HBoxContainer
## Team instructions: three buttons for each of TacticsChoices.CHOICES, what the one being looked
## at does and has done in test matches, and a practice match played with the choices made.

signal option_chosen(choice: int, option: int)

var _buttons: Array[Array] = []   # [choice][option]
var _tactics: TacticsData = null
var _opponent_name := ""
var _opponent: TacticsData = null


func _ready() -> void:
	%Against.chosen.connect(_play_against)
	for group in TacticsChoices.GROUPS.size():
		var heading := Label.new()
		heading.text = TacticsChoices.GROUPS[group]
		heading.theme_type_variation = &"SmallLabel"
		%Choices.add_child(heading)
		for choice in TacticsChoices.IN_ORDER:
			if TacticsChoices.CHOICES[choice]["group"] == group:
				_add_choice(choice)


func show_tactics(tactics: TacticsData, color: Color) -> void:
	_tactics = tactics
	%Practice.show_tactics(tactics, color)
	for choice: int in _buttons.size():
		var current := TacticsChoices.current(tactics, choice)
		for option in _buttons[choice].size():
			(_buttons[choice][option] as Button).set_pressed_no_signal(option == current)
	if %About.text == "":
		_look_at(TacticsChoices.IN_ORDER[0], TacticsChoices.current(tactics, TacticsChoices.IN_ORDER[0]))


## Let the practice match be against a team to come, too. Null leaves only the balanced one.
func show_opponent(opponent_name: String, tactics: TacticsData) -> void:
	%Against.visible = tactics != null
	if opponent_name == _opponent_name:
		return   # the practice match goes on
	_opponent_name = opponent_name
	_opponent = tactics
	for child in %Against.get_children():
		%Against.remove_child(child)
		child.queue_free()
	%Against.set_options(["A balanced team", opponent_name] as Array[String], true)
	%Against.selected = 0
	_play_against(0)


func _play_against(which: int) -> void:
	if which == 0:
		%Practice.play_against("Balanced team", TacticsData.new())
	else:
		%Practice.play_against(_opponent_name, _opponent)
	%Style.text = TacticsChoices.describe(_opponent) if which == 1 else ""
	%Style.visible = which == 1


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		%Score.text = "Practice match:  %s" % %Practice.score_text()


func _add_choice(choice: int) -> void:
	var data := TacticsChoices.CHOICES[choice]
	var line := HBoxContainer.new()
	%Choices.add_child(line)
	var title := Label.new()
	title.text = data["name"]
	title.custom_minimum_size.x = 215.0
	line.add_child(title)
	var group := ButtonGroup.new()
	var row: Array[Button] = []
	for option in data["options"].size():
		var button := Button.new()
		button.theme_type_variation = &"SmallButton"
		button.text = data["options"][option]
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.x = 140.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: option_chosen.emit(choice, option))
		button.focus_entered.connect(_look_at.bind(choice, option))
		button.mouse_entered.connect(_look_at.bind(choice, option))
		line.add_child(button)
		row.append(button)
	_buttons.resize(maxi(_buttons.size(), choice + 1))
	_buttons[choice] = row


## Say what an option does, whether or not it is the one in use.
func _look_at(choice: int, option: int) -> void:
	var data := TacticsChoices.CHOICES[choice]
	%About.text = "%s: %s" % [data["name"], data["options"][option]]
	%Does.text = data["does"][option]
	%Effects.show_effects(TacticsEffects.of_choice(choice, option),
			"" if option == TacticsChoices.MIDDLE else TacticsEffects.NO_DIFFERENCE)
