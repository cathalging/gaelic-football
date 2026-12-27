extends VBoxContainer
## The careers saved on this computer, to carry on with or delete. Deleting takes a second press.

## A career was loaded, and is ready to open.
signal opened
## The last one that could be opened was deleted, so something else needs the focus.
signal emptied

const WORLD_NAMES := {Career.PRO: "Pro World", Career.COUNTY: "County"}
const DELETE_TEXT := "Delete"
const CONFIRM_TEXT := "Really delete?"

var _of_players := false


## List the Player Careers, or the managers'. Points at the latest, and returns false if there
## are none to open.
func show_saves(of_players: bool) -> bool:
	_of_players = of_players
	for row in %Rows.get_children():
		%Rows.remove_child(row)
		row.queue_free()
	var saves := CareerManager.saves(of_players)
	for save in saves:
		%Rows.add_child(_row(save))
	%Heading.text = "Saved careers" if not saves.is_empty() else "No saved careers yet"
	for row in %Rows.get_children():
		var button: Button = row.get_child(0)
		if not button.disabled:
			button.grab_focus()
			return true
	return false


func _row(save: SaveSummary) -> Control:
	var row := HBoxContainer.new()
	var open := Button.new()
	open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open.custom_minimum_size.y = 88
	open.clip_text = true
	open.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not save.is_readable:
		open.text = "%s\nThis save can't be read by this version of the game" % save.path.get_file()
		open.disabled = true
	elif save.player != "":
		open.text = "%s\n%s, %s" % [save.player, save.club, save.progress]
	else:
		open.text = "%s\n%s, %s" % [save.club if save.manager == "" else "%s, %s" % [save.manager, save.club],
				WORLD_NAMES.get(save.world, ""), save.progress]
	open.pressed.connect(_on_open_pressed.bind(save.path, open))
	row.add_child(open)
	var delete := Button.new()
	delete.text = DELETE_TEXT
	delete.custom_minimum_size.x = 220
	delete.pressed.connect(_on_delete_pressed.bind(save.path, delete))
	delete.focus_exited.connect(func() -> void: delete.text = DELETE_TEXT)
	row.add_child(delete)
	return row


func _on_open_pressed(path: String, button: Button) -> void:
	if CareerManager.load_career(path):
		opened.emit()
	else:
		button.text = "This save could not be read"


func _on_delete_pressed(path: String, button: Button) -> void:
	if button.text == DELETE_TEXT:
		button.text = CONFIRM_TEXT
		return
	CareerManager.delete_save(path)
	if not show_saves(_of_players):
		emptied.emit()
