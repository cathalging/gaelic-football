extends Control
## Career start — carry on with a saved career, or pick a club and start a new one.
##
## There are two views: the saved careers beside the kinds of career to start, and then the
## clubs to choose from.

var _world := Career.PRO


func _ready() -> void:
	_show_saves()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _show_saves() -> void:
	%SavesView.visible = true
	%ClubsView.visible = false
	if not %SaveList.show_saves(false):
		%NewPro.grab_focus()


func _on_save_opened() -> void:
	GameManager.open_career_hub()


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
