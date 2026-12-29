extends SceneTree
## Checks the menus and the saved settings with real key, mouse and controller events.
## Run: godot --headless --fixed-fps 60 --path . -s tests/menu_test_cli.gd
## Exits with code 1 if any check fails. The player's own settings are put back at the end.

const SCRATCH := "user://settings_test.cfg"

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
# By node, because a script run with -s is compiled before the autoloads have names. For the
# same reason, don't name a class here that uses one, such as SettingRow.
var _game: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	var own_file := FileAccess.get_file_as_bytes(GameSettings.PATH)
	var had_file := FileAccess.file_exists(GameSettings.PATH)
	_game.settings = GameSettings.new()

	_check_saving()
	_check_difficulty()
	await _check_settings_screen()
	await _check_main_menu()
	await _check_lobby()

	_check("every part ran to the end", _finished == 5)
	if had_file:
		FileAccess.open(GameSettings.PATH, FileAccess.WRITE).store_buffer(own_file)
	else:
		DirAccess.remove_absolute(GameSettings.PATH)
	print("Menu checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_saving() -> void:
	var s := GameSettings.new()
	s.difficulty  = Difficulty.Level.HARD
	s.fullscreen  = true
	s.window_size = Vector2i(1600, 900)
	s.volumes[&"Crowd"] = 0.3
	s.save(SCRATCH)
	var back := GameSettings.load_saved(SCRATCH)
	_check("settings come back after a save", back.difficulty == s.difficulty and back.fullscreen
			and back.window_size == s.window_size and is_equal_approx(back.volumes[&"Crowd"], 0.3))
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string("[match]\ndifficulty=\"Silly\"\n[display]\nwindow_size=5\n[volume]\nMaster=\"loud\"\n")
	file.close()
	var odd := GameSettings.load_saved(SCRATCH)
	_check("bad values fall back to the defaults", odd.difficulty == Difficulty.Level.NORMAL
			and odd.window_size == GameSettings.DEFAULT_WINDOW and odd.volumes[&"Master"] == 1.0)
	for old: Array in [["false", GameSettings.Reminders.OFF], ["true", GameSettings.Reminders.UNTIL_LEARNT]]:
		file = FileAccess.open(SCRATCH, FileAccess.WRITE)
		file.store_string("[match]\ncontrol_bar=%s\n" % old[0])
		file.close()
		_check("reminders saved as %s before are understood" % old[0], GameSettings.load_saved(SCRATCH).reminders == old[1])
	DirAccess.remove_absolute(SCRATCH)
	_check("no file gives Normal", GameSettings.load_saved(SCRATCH).difficulty == Difficulty.Level.NORMAL)
	_finished += 1


func _check_difficulty() -> void:
	var base := TacticsData.new()
	var before := var_to_str(base)
	var normal := Difficulty.of(Difficulty.Level.NORMAL)
	_check("Normal changes nothing", var_to_str(normal.adjusted(base)) == before
			and normal.tackle_time == 1.0 and normal.tackle_warning == 1.0 and normal.keeper_reaction == 1.0)
	var harder := true
	for level in range(1, Difficulty.NAMES.size()):
		var a := Difficulty.of(level - 1)
		var b := Difficulty.of(level)
		# Easy defenders stand no further off than Normal ones: that only put them in the way.
		harder = harder and b.patience <= a.patience and b.space <= a.space and b.composure <= a.composure \
				and b.pass_reading < a.pass_reading and b.block_rate > a.block_rate and b.tackle_time < a.tackle_time and b.tackle_warning < a.tackle_warning \
				and b.keeper_reaction < a.keeper_reaction
	_check("each level is harder than the last", harder)
	_check("a club's own tactics are left alone", var_to_str(base) == before)
	_finished += 1


func _check_settings_screen() -> void:
	_game.open_settings()
	await _frames(3)
	var row: Control = current_scene.get_node("%Difficulty")
	_check("the difficulty has the focus", row.has_focus())
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check("D-pad changes it", row.selected == Difficulty.Level.HARD)
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check("keys change it, and it is saved", row.selected == Difficulty.Level.EASY
			and GameSettings.load_saved().difficulty == Difficulty.Level.EASY)
	await _stick(1.0)
	_check("a push of the stick moves it once", row.selected == Difficulty.Level.NORMAL)
	await _click(row.get_node("%Next"))
	_check("a click changes it", row.selected == Difficulty.Level.HARD)

	var volume: Control = current_scene.get_node("%MasterVolume")
	volume.grab_focus()
	await _key(KEY_LEFT)
	_check("the volume turns the sound down", volume.selected == 9 and AudioServer.get_bus_volume_db(0) < -1.0)
	await _click(volume.get_node("%Slider"))
	_check("the slider follows the mouse", volume.selected in [4, 5, 6])
	await _pad(JOY_BUTTON_B)
	_check("B goes back to the main menu", current_scene.name == "MainMenu")
	var dead := current_scene.get_node("%PlayerCareerButton").get_parent().get_children().filter(
			func(n: Node) -> bool: return n is Button and (n.disabled or n.focus_mode == Control.FOCUS_NONE))
	_check("every main menu button works", dead.is_empty())
	_finished += 1


## Every way to press a button, on the one that opens Player Career.
func _check_main_menu() -> void:
	for way: String in ["a click", "the keyboard", "a controller"]:
		_game.return_to_main_menu()
		await _frames(3)
		var button: Button = current_scene.get_node("%PlayerCareerButton")
		if way == "a click":
			await _click(button)
		else:
			for i in 10:
				if button.has_focus():
					break
				if way == "the keyboard":
					await _key(KEY_DOWN)
				else:
					await _pad(JOY_BUTTON_DPAD_DOWN)
			if way == "the keyboard":
				await _key(KEY_ENTER)
			else:
				await _pad(JOY_BUTTON_A)
		await _frames(3)
		_check("%s opens Player Career" % way, current_scene.name == "PlayerStart")
	_finished += 1


func _check_lobby() -> void:
	_game.start_quick_play()
	await _frames(3)
	_check("the lobby shows the difficulty", current_scene.get_node("%Difficulty").selected == Difficulty.Level.HARD)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	_check("a controller opens multiplayer", current_scene.get_node("%TeamsPanel").visible)
	_check("nobody is seated yet", current_scene._seats.is_empty())
	await _pad(JOY_BUTTON_A, 1)
	await _stick(1.0, 1)
	await _click(current_scene.get_node("%HomeList").get_parent().get_parent())
	var seats: Array[MatchPlayerSlot] = current_scene._seats
	_check("a controller joins and moves to Away", seats.size() == 2 and seats[0].device_id == 1 and seats[0].team == 1)
	_check("a click seats the keyboard and mouse", seats.size() == 2 and seats[1].is_keyboard and seats[1].team == 0)
	await _click(current_scene.get_node("%StartButton"))
	await _frames(3)
	_check("a click starts the match", current_scene.name == "MatchScene")
	_check("both teams play at the chosen difficulty with a person on each",
			current_scene._team_a[3].difficulty.level == Difficulty.Level.HARD
			and current_scene._team_b[3].difficulty.level == Difficulty.Level.HARD
			and current_scene._tactics_a.press_patience == current_scene._tactics_b.press_patience)

	_game.start_quick_play()
	await _frames(3)
	await _pad(JOY_BUTTON_A, 2)
	await _frames(3)
	_check("Single Player seats the controller that chose it", current_scene.name == "MatchScene"
			and not current_scene._slots[0].is_keyboard and current_scene._slots[0].device == 2)
	_check("the difficulty is the other side's, and a person's team-mates play at Normal",
			current_scene._team_a[3].difficulty.level == Difficulty.Level.NORMAL
			and current_scene._team_b[3].difficulty.level == Difficulty.Level.HARD)
	_game.start_quick_play()
	await _frames(3)
	await _key(KEY_ENTER)
	await _frames(3)
	_check("Single Player seats the keyboard", current_scene.name == "MatchScene" and current_scene._slots[0].is_keyboard)
	_finished += 1


# ── Input ─────────────────────────────────────────────────────────────────────

func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = keycode
		e.keycode = keycode
		e.pressed = pressed
		await _send(e)


func _pad(button: JoyButton, device: int = 0) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = pressed
		await _send(e)


## Push the left stick across in several small movements, as a real one does, and let go.
func _stick(to: float, device: int = 0) -> void:
	for amount: float in [0.3, 0.6, 0.8, 0.95, 1.0, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.device = device
		e.axis = JOY_AXIS_LEFT_X
		e.axis_value = to * amount
		await _send(e)


func _click(on: Control) -> void:
	var at := root.get_final_transform() * on.get_global_transform_with_canvas() * (on.size * 0.5)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	await _send(move)
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = pressed
		await _send(e)


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
