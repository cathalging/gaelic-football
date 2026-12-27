class_name PauseListener
extends Node
## Hears the pause action while the match is stopped, when nothing in the match itself does. In a
## match between computers, somebody can open their own menu while another person has theirs open.

signal pressed


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pressed.emit()
