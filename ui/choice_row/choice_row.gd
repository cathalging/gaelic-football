class_name ChoiceRow
extends HBoxContainer
## A row of buttons to pick one of, such as how hard to train.

## Picked by the person, not from code.
signal chosen(index: int)

## The place of the button that is down. Setting it from code does not emit `chosen`.
var selected := 0:
	set(value):
		selected = value
		for i in get_child_count():
			(get_child(i) as Button).set_pressed_no_signal(i == value)


## In place of any there are. `small` is for crowded screens.
func set_options(names: Array[String], small: bool = false) -> void:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var group := ButtonGroup.new()
	for i in names.size():
		var button := Button.new()
		button.text = names[i]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if small:
			button.theme_type_variation = &"SmallButton"
		button.pressed.connect(func() -> void:
			selected = i
			chosen.emit(i))
		add_child(button)


func set_disabled(index: int, off: bool) -> void:
	(get_child(index) as Button).disabled = off
