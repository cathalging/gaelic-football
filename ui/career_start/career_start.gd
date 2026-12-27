extends Control
## Career start — carry on with a saved career, or pick a club and start a new one.
##
## There are four views: the saved careers beside the kinds of career to start, the bainisteoir to
## create, the clubs to choose from, and a friend's career to join.

var _world := Career.PRO


func _ready() -> void:
	CareerManager.joined.connect(_on_joined)
	_show_saves()
	var why := CareerManager.parting_words()
	if why != "":
		_on_join_friend_pressed()
		%JoinView.show_problem(why)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _show_only(view: Control) -> void:
	for other: Control in [%SavesView, %ManagerView, %ClubsView, %JoinView]:
		other.visible = other == view


func _show_saves() -> void:
	_show_only(%SavesView)
	if not %SaveList.show_saves(false):
		%NewPro.grab_focus()


func _on_save_opened() -> void:
	GameManager.open_career_hub()


func _create_manager(world: String) -> void:
	_world = world
	%ManagerView.start_new(GameManager.settings.manager_name)
	_show_manager()


func _show_manager() -> void:
	_show_only(%ManagerView)
	%ManagerView.focus_first()


func _on_manager_made() -> void:
	GameManager.settings.manager_name = %ManagerView.form().manager_name
	GameManager.settings.save()
	_show_clubs()


func _show_clubs() -> void:
	_show_only(%ClubsView)
	%Start.disabled = true
	%Start.text = "Start career"
	%ClubPicker.show_world(_world)


func _on_new_pro_pressed() -> void:
	_create_manager(Career.PRO)


func _on_new_county_pressed() -> void:
	_create_manager(Career.COUNTY)


func _on_joined() -> void:
	GameManager.open_career_hub()


func _on_join_friend_pressed() -> void:
	_show_only(%JoinView)
	%JoinView.open()


func _on_club_picked(club_name: String) -> void:
	%Start.disabled = false
	%Start.text = "Start career as %s" % club_name
	%Start.grab_focus()


func _on_start_pressed() -> void:
	CareerManager.new_career(%ClubPicker.picked, randi(), _world, %ManagerView.form())
	GameManager.open_career_hub()


func _on_back_pressed() -> void:
	if %JoinView.visible:
		CareerManager.stop_sharing()
	if %ClubsView.visible:
		_show_manager()
	elif %ManagerView.visible or %JoinView.visible:
		_show_saves()
	else:
		GameManager.return_to_main_menu()
