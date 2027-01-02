extends Control
## Match setup — first choose Single Player or Multiplayer (and the difficulty), then
## (multiplayer only) seat each device on a team before a Quick Play match.
##
## Stage MODE: an ordinary menu, except that the device that picks Single Player becomes the
## lone human (on Home), so a controller player plays solo on their pad and a keyboard or
## mouse player on those. Multiplayer goes on to the press-to-join team lobby.
##
## Stage TEAMS (multiplayer): each device joins on its own — a controller presses A, the
## keyboard presses Space, or the mouse clicks a team — then moves between Home and Away with
## the D-pad or stick, A·D keys or a click. Start (controller) / Enter (keyboard) launches.
## The lobby holds up to MatchConfig.MAX_SEATS players; further joins are ignored.
##
## For a match between two managers in a career (GameManager.lobby_match) there is only the
## second stage, the teams are the two clubs, and going back returns to the career.
##
## Per-device detection mirrors PlayerInput: keyboard and mouse events are the keyboard
## seat; joypad events carry the device id, which becomes the seat's device. The
## screen owns no persistent state — it builds a MatchConfig and hands it to
## GameManager.start_match().

## How far the stick must go to change team.
const STICK_PUSH := 0.6
const TEAM_COLOURS: Array[Color] = [Color(0.40, 0.62, 1.0), Color(1.0, 0.42, 0.42)]

enum Stage { MODE, TEAMS }
var _stage := Stage.MODE

# Joined seats, in join order (slot 0 = the primary seat).
var _seats: Array[MatchPlayerSlot] = []

@onready var _title: Label = %Title
@onready var _mode_panel: VBoxContainer = %ModePanel
@onready var _teams_panel: VBoxContainer = %TeamsPanel
@onready var _home_list: VBoxContainer = %HomeList
@onready var _away_list: VBoxContainer = %AwayList
@onready var _hint: Label = %Hint


func _ready() -> void:
	%Difficulty.options  = PackedStringArray(Difficulty.NAMES)
	%Difficulty.selected = GameManager.settings.difficulty
	%HomeTitle.modulate = TEAM_COLOURS[0]
	%AwayTitle.modulate = TEAM_COLOURS[1]
	if GameManager.lobby_match != null:
		_show_teams_stage()
	else:
		_show_mode_stage()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_handle_pad_button(event.device, event.button_index)
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X \
			and _stage == Stage.TEAMS and absf(event.axis_value) > STICK_PUSH:
		_set_team(_find_seat(false, event.device), 1 if event.axis_value > 0.0 else 0)
		_refresh_teams()
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event.physical_keycode if event.physical_keycode != 0 else event.keycode)


# ── Stage: choose mode ──────────────────────────────────────────────────────--

func _show_mode_stage() -> void:
	_stage = Stage.MODE
	_seats.clear()
	_title.text = "QUICK PLAY"
	_mode_panel.visible = true
	_teams_panel.visible = false
	_hint.text = ""
	%SingleButton.grab_focus()


## Begin a single-player match driven by `slot`, on the home team, vs AI.
func _start_single(slot: MatchPlayerSlot) -> void:
	UiAudio.play(&"accept")
	slot.team = 0
	var cfg := MatchConfig.new()
	cfg.mode = MatchConfig.Mode.SINGLE
	cfg.slots = [slot]
	GameManager.start_match(cfg)


# ── Stage: team selection (multiplayer) ─────────────────────────────────────--

func _show_teams_stage() -> void:
	UiAudio.play(&"accept")
	_stage = Stage.TEAMS
	_title.text = "MULTIPLAYER"
	_mode_panel.visible = false
	_teams_panel.visible = true
	if GameManager.lobby_match != null:
		_title.text = "WHO IS PLAYING?"
		%HomeTitle.text = GameManager.lobby_match.home_club.club_name
		%AwayTitle.text = GameManager.lobby_match.away_club.club_name
	# From here A and Space seat a player, so no button may have the focus and take them.
	get_viewport().gui_release_focus()
	_refresh_teams()


## Out of the team stage.
func _go_back() -> void:
	if GameManager.lobby_match != null:
		GameManager.open_career_hub()
	else:
		_show_mode_stage()


# ── Controller input ────────────────────────────────────────────────────────--

func _handle_pad_button(device: int, button: int) -> void:
	if _stage == Stage.MODE:
		match button:
			JOY_BUTTON_A when %SingleButton.has_focus():
				# Not left to the button, which can't tell which controller pressed it.
				get_viewport().set_input_as_handled()
				_start_single(_make_slot(false, device))
			JOY_BUTTON_X:
				_show_teams_stage()
			JOY_BUTTON_B:
				GameManager.return_to_main_menu()
		return
	# Stage TEAMS
	match button:
		JOY_BUTTON_A:
			_join_seat(false, device)
		JOY_BUTTON_B:
			var idx := _find_seat(false, device)
			if idx != -1:
				_remove_seat(idx)
			else:
				UiAudio.play(&"back")
				_go_back()
		JOY_BUTTON_DPAD_LEFT:
			_set_team(_find_seat(false, device), 0)
		JOY_BUTTON_DPAD_RIGHT:
			_set_team(_find_seat(false, device), 1)
		JOY_BUTTON_START:
			_start_multi()
	_refresh_teams()


# ── Keyboard input ──────────────────────────────────────────────────────────--

func _handle_key(keycode: int) -> void:
	if _stage == Stage.MODE:
		match keycode:
			KEY_M:
				_show_teams_stage()
			KEY_ESCAPE:
				GameManager.return_to_main_menu()
		return
	# Stage TEAMS
	match keycode:
		KEY_SPACE:
			_join_seat(true, 0)
		KEY_ESCAPE:
			var idx := _find_seat(true, 0)
			if idx != -1:
				_remove_seat(idx)
			else:
				UiAudio.play(&"back")
				_go_back()
		KEY_A, KEY_LEFT:
			_set_team(_find_seat(true, 0), 0)
		KEY_D, KEY_RIGHT:
			_set_team(_find_seat(true, 0), 1)
		KEY_ENTER, KEY_KP_ENTER:
			_start_multi()
	_refresh_teams()


# ── Buttons ─────────────────────────────────────────────────────────────────--

## Pressed with the mouse or keyboard. A controller is handled in _handle_pad_button().
func _on_single_pressed() -> void:
	_start_single(_make_slot(true, 0))


func _on_multi_pressed() -> void:
	_show_teams_stage()


func _on_live_pressed() -> void:
	GameManager.open_live_setup()


func _on_back_pressed() -> void:
	if _stage == Stage.TEAMS:
		_go_back()
	else:
		GameManager.return_to_main_menu()


func _on_start_pressed() -> void:
	_start_multi()


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()


## A click on a team seats the keyboard and mouse player there.
func _on_team_input(event: InputEvent, team: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_join_seat(true, 0)
		_set_team(_find_seat(true, 0), team)
		_refresh_teams()


# ── Seat management ─────────────────────────────────────────────────────────--

func _make_slot(is_keyboard: bool, device: int, team: int = 0) -> MatchPlayerSlot:
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = is_keyboard
	slot.device_id = device
	slot.team = team
	return slot


## Index of the seat for a device (or the keyboard), or -1 if not joined.
func _find_seat(is_keyboard: bool, device: int) -> int:
	for i in _seats.size():
		var s := _seats[i]
		if s.is_keyboard == is_keyboard and (is_keyboard or s.device_id == device):
			return i
	return -1


## Seat a device on Home, or with the one team that is a person's, unless it has already joined or the lobby is full.
func _join_seat(is_keyboard: bool, device: int) -> void:
	if _seats.size() >= MatchConfig.MAX_SEATS or _find_seat(is_keyboard, device) != -1:
		return
	UiAudio.play(&"accept")
	var config := GameManager.lobby_match
	_seats.append(_make_slot(is_keyboard, device,
			config.managed_team if config != null and not config.both_managed else 0))


func _remove_seat(index: int) -> void:
	if index >= 0 and index < _seats.size():
		UiAudio.play(&"back")
		_seats.remove_at(index)


func _set_team(index: int, team: int) -> void:
	if index >= 0 and index < _seats.size() and _seats[index].team != team:
		UiAudio.play(&"move")
		_seats[index].team = team


func _start_multi() -> void:
	if _seats.is_empty():
		return   # need at least one human to start
	UiAudio.play(&"accept")
	var cfg := GameManager.lobby_match if GameManager.lobby_match != null else MatchConfig.new()
	cfg.mode = MatchConfig.Mode.SINGLE if _seats.size() == 1 else MatchConfig.Mode.MULTI
	cfg.slots = _seats.duplicate()
	GameManager.start_match(cfg)


# ── Display ─────────────────────────────────────────────────────────────────--

func _refresh_teams() -> void:
	if _stage != Stage.TEAMS:
		return   # the last input backed out to the mode screen, which set its own hint
	for child in _home_list.get_children():
		child.queue_free()
	for child in _away_list.get_children():
		child.queue_free()
	for s in _seats:
		var row := PanelContainer.new()
		row.theme_type_variation = &"HighlightPanel"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.text = _seat_label(s)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(label)
		(_home_list if s.team == 0 else _away_list).add_child(row)
	%StartButton.disabled = _seats.is_empty()
	_hint.text = "Controller:  A to join,  left / right for team,  Start to play,  B to leave\n" \
		+ "Keyboard:  Space to join,  A / D for team,  Enter to play,  Esc to leave\n" \
		+ "Mouse:  click a team"
	if GameManager.lobby_match != null:
		_hint.text += "\nThe computer plays for a side that nobody joins."
	if _seats.size() >= MatchConfig.MAX_SEATS:
		_hint.text += "\nLobby full (%d players)" % MatchConfig.MAX_SEATS


func _seat_label(slot: MatchPlayerSlot) -> String:
	return "Keyboard + Mouse" if slot.is_keyboard else "Controller %d" % (slot.device_id + 1)
