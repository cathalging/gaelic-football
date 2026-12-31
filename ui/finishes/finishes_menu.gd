extends Control
## The list of classic finishes, with the medals won at the difficulty chosen here. Pressing one plays it.

const MEDAL_HEIGHT := 39.0

var _records := FinishRecords.load_saved()
var _shown := 0
var _icons: Array[MedalIcon] = []


func _ready() -> void:
	%Difficulty.set_options(Difficulty.NAMES)
	%Difficulty.selected = GameManager.settings.difficulty
	for i in Finishes.all().size():
		_add_finish(i)
	for medal: Finish.Medal in [Finish.Medal.BRONZE, Finish.Medal.SILVER, Finish.Medal.GOLD]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 16)
		row.add_child(MedalIcon.make(medal, MEDAL_HEIGHT))
		row.add_child(Label.new())
		%Targets.add_child(row)
	_show_medals()
	var last := Finishes.all().find(Finishes.find(GameManager.last_finish))
	(%List.get_child(maxi(last, 0)) as Button).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _add_finish(index: int) -> void:
	var finish := Finishes.all()[index]
	var button := Button.new()
	button.text = finish.title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.theme_type_variation = &"SmallButton"
	button.focus_entered.connect(_show.bind(index))
	button.mouse_entered.connect(button.grab_focus)
	button.pressed.connect(func() -> void: GameManager.start_finish(finish.id))
	%List.add_child(button)
	var icon := MedalIcon.make(Finish.Medal.NONE, MEDAL_HEIGHT)
	button.add_child(icon)
	icon.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	var half := icon.custom_minimum_size * 0.5
	icon.offset_left = -20.0 - half.x * 2.0
	icon.offset_right = -20.0
	icon.offset_top = -half.y
	icon.offset_bottom = half.y
	_icons.append(icon)


func _show(index: int) -> void:
	_shown = index
	var finish := Finishes.all()[index]
	%Title.text = finish.title
	%Match.text = finish.match_name
	%Situation.text = finish.situation()
	%Score.text = finish.score_line()
	%Story.text = finish.story
	for i in 3:
		(%Targets.get_child(i).get_child(1) as Label).text = finish.target(i + 1 as Finish.Medal)


func _show_medals() -> void:
	var level := GameManager.settings.difficulty
	for i in _icons.size():
		_icons[i].medal = _records.best(Finishes.all()[i].id, level)
	%Won.text = "%d gold, %d silver, %d bronze" % [_records.count(Finish.Medal.GOLD, level),
			_records.count(Finish.Medal.SILVER, level), _records.count(Finish.Medal.BRONZE, level)]


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()
	_show_medals()


func _on_back_pressed() -> void:
	GameManager.return_to_main_menu()
