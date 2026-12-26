extends Control
## Career start — carry on with the saved career, or pick a county and start a new one.
##
## The counties are laid out by division, a column each. There is one save, so starting a
## new career over an old one takes a second press.

const START_TEXT := "Start career"
const REPLACE_TEXT := "Press again to replace your saved career"

var _chosen := ""
var _replace_confirmed := false


func _ready() -> void:
	_build_counties()
	%Continue.visible = CareerManager.has_save()
	if %Continue.visible:
		%Hint.text = "Continue your saved career, or pick a county to start a new one"
		%Continue.grab_focus()
	else:
		(%Divisions.get_child(0).get_child(1) as Button).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		GameManager.return_to_main_menu()


func _build_counties() -> void:
	var group := ButtonGroup.new()
	for division in LeagueRules.DIVISIONS:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Divisions.add_child(column)
		var heading := Label.new()
		heading.theme_type_variation = &"HeadingLabel"
		heading.text = "Division %d" % (division + 1)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(heading)
		for i in LeagueRules.TEAMS_PER_DIVISION:
			var county := CareerFactory.COUNTIES[division * LeagueRules.TEAMS_PER_DIVISION + i]
			var button := Button.new()
			button.text = "%s  %d" % [county[0], county[2]]
			button.tooltip_text = "Team rating %d" % county[2]
			button.toggle_mode = true
			button.button_group = group
			button.size_flags_vertical = Control.SIZE_EXPAND_FILL
			button.pressed.connect(_on_county_pressed.bind(county[0]))
			column.add_child(button)


func _on_county_pressed(county: String) -> void:
	_chosen = county
	_replace_confirmed = false
	%Start.disabled = false
	%Start.text = "%s as %s" % [START_TEXT, county]
	%Start.grab_focus()


func _on_start_pressed() -> void:
	if CareerManager.has_save() and not _replace_confirmed:
		_replace_confirmed = true
		%Start.text = REPLACE_TEXT
		return
	CareerManager.new_career(_chosen, randi())
	GameManager.open_career_hub()


func _on_continue_pressed() -> void:
	if CareerManager.load_career():
		GameManager.open_career_hub()
	else:
		%Continue.visible = false
		%Hint.text = "Your saved career could not be read. Pick a county to start a new one"
		(%Divisions.get_child(0).get_child(1) as Button).grab_focus()


func _on_back_pressed() -> void:
	GameManager.return_to_main_menu()
