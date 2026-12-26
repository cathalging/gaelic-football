class_name WatchBar
extends PanelContainer
## The controls under a match being watched: how fast it runs, and the way into the match menu.

signal speed_chosen(speed: int)
signal menu_requested

const SPEEDS: Array[int] = [1, 2, 4]

var _speed_buttons: Array[Button] = []


func _ready() -> void:
	var group := ButtonGroup.new()
	for speed in SPEEDS:
		var button := Button.new()
		button.text = "x%d" % speed
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.x = 96.0
		button.pressed.connect(func() -> void: speed_chosen.emit(speed))
		%Speeds.add_child(button)
		_speed_buttons.append(button)
	_speed_buttons[0].button_pressed = true


## Show the speed in use, when something else changes it.
func show_speed(speed: int) -> void:
	_speed_buttons[SPEEDS.find(speed)].set_pressed_no_signal(true)


## Start a controller or the keyboard on the speed in use.
func focus_speed() -> void:
	for button in _speed_buttons:
		if button.button_pressed:
			button.grab_focus()


func _on_menu_pressed() -> void:
	menu_requested.emit()
