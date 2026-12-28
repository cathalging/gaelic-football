class_name WeekGuide
extends PanelContainer
## WeekGuide — a few words on the front page of a career in its first season, with buttons that open the
## pages they are about. Nothing waits for it, and it can be turned off for good.

## Leave the title out, where there is little room.
@export var is_short := false

## The name of the hub button that opens the page.
signal page_picked(button_name: String)
signal turned_off

## What it is about now. null = nothing to say, and it is hidden.
var week: CareerGuide.Week = null


func show_week(now: CareerGuide.Week) -> void:
	week = now
	visible = week != null
	for child in %Steps.get_children():
		%Steps.remove_child(child)
		child.queue_free()
	if week == null:
		return
	%Title.text = week.title
	%Title.visible = not is_short
	%Text.text = week.text
	for step in week.steps:
		_add_button(step[1]).pressed.connect(page_picked.emit.bind(step[0]))
	_add_button("No more tips").pressed.connect(turned_off.emit)


## Whether one of its buttons opens this page.
func opens(button_name: String) -> bool:
	return week != null and week.steps.any(func(step: Array) -> bool: return step[0] == button_name)


func _add_button(text: String) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"SmallButton"
	button.text = text
	%Steps.add_child(button)
	return button
