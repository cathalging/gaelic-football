extends Control
## Main menu — routes to the two career modes and settings.
##
## Buttons are focus-navigable, so the menu works on controller out of the box
## (D-pad / left stick move focus, A button = ui_accept). The first button
## grabs focus on load so there is always a controller cursor.

var _sfx: AudioStreamPlayer = null


func _ready() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.stream = load("res://assets/audio/menu_click.wav")
	_sfx.volume_db = -6.0
	add_child(_sfx)
	%ManagerCareerButton.grab_focus()


## DEV: F9 runs the headless-sim smoke test and prints the report to the Output panel.
## There is no CLI Godot here, so this is how MatchEngine.simulate() is sanity-checked
## (scorelines, determinism, average scoring). It runs a handful of full matches
## synchronously, so the window will freeze for a few seconds while it works — that is
## expected, and (unlike a background thread mid scene-change) it cannot leave the game
## in a broken state. Remove once the sim has UI coverage.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_F9:
		print("Running headless-sim smoke test (window will freeze a few seconds)…")
		print(SimSmokeTest.run())


func _play_click() -> void:
	if _sfx:
		_sfx.play()


func _on_manager_career_pressed() -> void:
	_play_click()
	GameManager.start_manager_career()


func _on_player_career_pressed() -> void:
	_play_click()
	GameManager.start_player_career()


func _on_quick_play_pressed() -> void:
	_play_click()
	GameManager.start_quick_play()


func _on_tutorial_pressed() -> void:
	_play_click()
	GameManager.open_tutorial()


func _on_settings_pressed() -> void:
	_play_click()
	GameManager.open_settings()


func _on_quit_pressed() -> void:
	_play_click()
	get_tree().quit()
