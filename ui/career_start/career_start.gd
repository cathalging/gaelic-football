extends Control
## Career start — carry on with a saved career, or pick a club and start a new one.
##
## There are two views: the saved careers beside the kinds of career to start, and then the
## clubs to choose from. Deleting a career takes a second press.

const WORLD_NAMES := {Career.PRO: "Pro World", Career.COUNTY: "County"}
const DELETE_TEXT := "Delete"
const CONFIRM_TEXT := "Really delete?"

var _world := Career.PRO


func _ready() -> void:
	_show_saves()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _show_saves() -> void:
	%SavesView.visible = true
	%ClubsView.visible = false
	for row in %SaveList.get_children():
		%SaveList.remove_child(row)
		row.queue_free()
	var saves := CareerManager.saves()
	for save in saves:
		%SaveList.add_child(_save_row(save))
	%SavedHeading.text = "Saved careers" if not saves.is_empty() else "No saved careers yet"
	for row in %SaveList.get_children():
		var button: Button = row.get_child(0)
		if not button.disabled:
			button.grab_focus()
			return
	%NewPro.grab_focus()


func _save_row(save: SaveSummary) -> Control:
	var row := HBoxContainer.new()
	var open := Button.new()
	open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open.custom_minimum_size.y = 88
	open.clip_text = true
	open.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if save.is_readable:
		open.text = "%s\n%s, %s" % [save.club, WORLD_NAMES.get(save.world, ""), save.progress]
	else:
		open.text = "%s\nThis save can't be read by this version of the game" % save.path.get_file()
		open.disabled = true
	open.pressed.connect(_on_save_pressed.bind(save.path, open))
	row.add_child(open)
	var delete := Button.new()
	delete.text = DELETE_TEXT
	delete.custom_minimum_size.x = 220
	delete.pressed.connect(_on_delete_pressed.bind(save.path, delete))
	delete.focus_exited.connect(func() -> void: delete.text = DELETE_TEXT)
	row.add_child(delete)
	return row


func _on_save_pressed(path: String, button: Button) -> void:
	if CareerManager.load_career(path):
		GameManager.open_career_hub()
	else:
		button.text = "This save could not be read"


func _on_delete_pressed(path: String, button: Button) -> void:
	if button.text == DELETE_TEXT:
		button.text = CONFIRM_TEXT
		return
	CareerManager.delete_save(path)
	_show_saves()


func _show_clubs(world: String) -> void:
	_world = world
	%SavesView.visible = false
	%ClubsView.visible = true
	%Start.disabled = true
	%Start.text = "Start career"
	%ClubPicker.show_world(world)


func _on_new_pro_pressed() -> void:
	_show_clubs(Career.PRO)


func _on_new_county_pressed() -> void:
	_show_clubs(Career.COUNTY)


func _on_club_picked(club_name: String) -> void:
	%Start.disabled = false
	%Start.text = "Start career as %s" % club_name
	%Start.grab_focus()


func _on_start_pressed() -> void:
	CareerManager.new_career(%ClubPicker.picked, randi(), _world)
	GameManager.open_career_hub()


func _on_back_pressed() -> void:
	if %ClubsView.visible:
		_show_saves()
	else:
		GameManager.return_to_main_menu()
