extends Control
## Main menu — routes to the two career modes and settings.
##
## Buttons are focus-navigable, so the menu works on controller out of the box
## (D-pad / left stick move focus, A button = ui_accept). The first button
## grabs focus on load so there is always a controller cursor.

## Milliseconds of each frame given to the F9 smoke test; leaves room to hold 60 fps.
const SMOKE_TEST_BUDGET_MS := 10.0

var _sfx: AudioStreamPlayer = null
var _smoke_test: SimSmokeTest = null
var _smoke_label: Label = null


func _ready() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.stream = load("res://assets/audio/menu_click.wav")
	_sfx.volume_db = -6.0
	add_child(_sfx)
	%ManagerCareerButton.grab_focus()


## DEV: F9 runs the headless-sim smoke test, showing progress and then the report on
## screen (also printed to the Output panel). F9 again cancels or dismisses it. The work is
## spread over frames in _process, so the menu stays responsive, and leaving the menu simply
## abandons the run. Remove once the sim has UI coverage.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_F9:
		_toggle_smoke_test()


func _process(_delta: float) -> void:
	if _smoke_test == null:
		return
	if _smoke_test.advance(SMOKE_TEST_BUDGET_MS):
		var report := _smoke_test.report()
		_smoke_test = null
		print(report)
		_smoke_label.text = report + "\n(F9 to close)"
	else:
		_smoke_label.text = "Simulating matches… %d%%  (F9 to cancel)" % int(_smoke_test.progress() * 100.0)


func _toggle_smoke_test() -> void:
	if _smoke_label != null:
		_smoke_label.queue_free()
		_smoke_label = null
		_smoke_test = null
		return
	_smoke_label = Label.new()
	_smoke_label.position = Vector2(24.0, 24.0)
	add_child(_smoke_label)
	_smoke_test = SimSmokeTest.new()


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
