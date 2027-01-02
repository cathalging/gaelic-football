extends Control
## The start of a championship outside the careers: carry on with the saved one, or pick a county and a
## difficulty for a new one. There is only one at a time, so replacing an unfinished one is asked twice.

## Counties under each other in a column.
const ROWS := 6
const START_TEXT := "Pick a county"
const FRIENDS_TEXT := "With friends"
const GIVE_UP := "Give it up?"
const HELP := "Win your province, then the All-Ireland. Every county starts with its own strength."

var _picked := ""
var _saved: SaveSummary = null
var _all: Array[ClubData] = CountyWorld.clubs()


func _ready() -> void:
	%Difficulty.set_options(Difficulty.NAMES, true)
	%Difficulty.selected = GameManager.settings.difficulty
	%Start.text = START_TEXT
	%Help.text = HELP
	_add_counties()
	_saved = CareerManager.saved_championship()
	%Continue.visible = _saved != null
	if _saved != null:
		%Continue.text = "Carry on with %s\n%s" % [_saved.club, _saved.progress]
		if not _saved.is_readable:
			%Continue.text = "The saved championship can't be read by this version of the game"
			%Continue.disabled = true
		elif _saved.is_over:
			%Continue.text = "Look back at %s\n%s" % [_saved.club, _saved.progress]
	if _saved != null and _saved.is_readable:
		%Continue.grab_focus()
	else:
		(%Counties.find_children("*", "Button", true, false)[0] as Button).grab_focus()
	CareerManager.joined.connect(_on_joined)
	var why := CareerManager.parting_words()
	if why != "":
		_on_join_pressed()
		%JoinView.show_problem(why)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


## The provinces beside each other, in columns of the same length, the strongest counties first.
func _add_counties() -> void:
	var group := ButtonGroup.new()
	for province: String in CountyWorld.PROVINCES:
		var counties := _all.filter(func(c: ClubData) -> bool: return CountyWorld.province_of(c) == province)
		counties.sort_custom(func(a: ClubData, b: ClubData) -> bool: return a.strength > b.strength)
		var part := VBoxContainer.new()
		var columns := ceili(counties.size() / float(ROWS))
		part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part.size_flags_stretch_ratio = columns
		var heading := Label.new()
		heading.text = province
		heading.theme_type_variation = &"HeadingLabel"
		part.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = columns
		grid.add_theme_constant_override(&"h_separation", 12)
		grid.add_theme_constant_override(&"v_separation", 12)
		part.add_child(grid)
		for county: ClubData in counties:
			grid.add_child(_button(county, group))
		%Counties.add_child(part)


func _button(county: ClubData, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.text = "%s  %d" % [county.club_name, county.strength]
	button.theme_type_variation = &"SmallButton"
	button.toggle_mode = true
	button.button_group = group
	button.custom_minimum_size.y = 64
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_entered.connect(_describe.bind(county))
	button.mouse_entered.connect(_describe.bind(county))
	button.pressed.connect(_on_county_pressed.bind(county))
	return button


func _describe(county: ClubData) -> void:
	%Help.text = "%s, rated %d. %s" % [county.club_name, county.strength,
			QuickChampionship.prospects(county, _all)]


func _on_county_pressed(county: ClubData) -> void:
	_picked = county.club_name
	_describe(county)
	%Start.disabled = false
	%WithFriends.disabled = false
	%Start.text = "Start with %s" % _picked
	%Start.grab_focus()


func _on_start_pressed() -> void:
	if _may_replace(%Start):
		CareerManager.new_championship(_picked, randi())
		GameManager.open_career_hub()


func _on_with_friends_pressed() -> void:
	if _may_replace(%WithFriends):
		CareerManager.gather_championship(_picked, randi(), GameManager.settings.manager_name)
		GameManager.open_career_hub()


## Whether a new championship can take the place of the saved one. The button asks first.
func _may_replace(button: Button) -> bool:
	if _saved == null or not _saved.is_readable or _saved.is_over or button.text == GIVE_UP:
		return true
	button.text = GIVE_UP
	%Help.text = "%s would be lost. Press again if you are sure." % _saved.club
	return false


func _on_start_focus_exited() -> void:
	if _picked != "":
		%Start.text = "Start with %s" % _picked


func _on_with_friends_focus_exited() -> void:
	%WithFriends.text = FRIENDS_TEXT


func _on_joined() -> void:
	GameManager.open_career_hub()


func _on_join_pressed() -> void:
	%Counties.visible = false
	%Continue.visible = false
	%Help.visible = false
	%Choices.visible = false
	%Back.text = "Back"
	%JoinView.open()


func _on_continue_pressed() -> void:
	if CareerManager.load_career(CareerManager.CHAMPIONSHIP_PATH):
		GameManager.open_career_hub()
	else:
		%Continue.text = "The saved championship could not be read"
		%Continue.disabled = true
		_saved = null
		(%Counties.find_children("*", "Button", true, false)[0] as Button).grab_focus()


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()


func _on_back_pressed() -> void:
	if %JoinView.visible:
		CareerManager.stop_sharing()
		GameManager.open_championship_start()
		return
	GameManager.return_to_main_menu()
