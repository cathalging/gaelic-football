extends CenterContainer
## Asks for the next manager in a shared career, so that nobody sees another's business.

## They are here.
signal taken


func show_turn(manager_name: String, club_name: String) -> void:
	%Whose.text = "%s's turn" % manager_name
	%Club.text = club_name
	visible = true
	%Take.grab_focus()


func _on_take_pressed() -> void:
	visible = false
	taken.emit()
