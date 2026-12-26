class_name MatchMenu
extends CanvasLayer
## The menu over a paused match. The match scene opens it, which stops the game, and every
## button is reported as a signal. It keeps working while the game is paused.

signal resumed
signal leave_requested

## Leaving takes a second press when it would lose the match.
var _warn := ""


func _ready() -> void:
	visible = false


## Show the menu with the match `summary` under the title. `leave_warning` is shown on the
## first press of Leave; empty leaves at once.
func open(summary: String, leave_warning: String) -> void:
	%Summary.text = summary
	_warn = leave_warning
	%Note.text = ""
	visible = true
	%ResumeButton.grab_focus()


func close() -> void:
	if visible:
		visible = false
		resumed.emit()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func _on_leave_pressed() -> void:
	if _warn.is_empty():
		leave_requested.emit()
	else:
		%Note.text = _warn
		_warn = ""
