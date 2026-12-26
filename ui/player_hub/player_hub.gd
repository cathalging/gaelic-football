extends Control
## Player hub — the home screen of a Player Career. The buttons on the left choose the panel on
## the right. Panels are handed the career to show and report presses as signals; CareerManager
## makes every change.

## The device that last pressed something, which is who will play the match.
var _seat := MatchPlayerSlot.new()

## Nav button → the panel it opens.
@onready var _panels: Dictionary[Button, Control] = {
	%HomeButton: %HomePanel,
	%InboxButton: %InboxPanel,
	%WeekButton: %WeekPanel,
	%MeButton: %MePanel,
	%HistoryButton: %HistoryPanel,
	%TeamButton: %TeamPanel,
	%TableButton: %TablePanel,
	%FixturesButton: %FixturesPanel,
	%StatsButton: %StatsPanel,
}


func _ready() -> void:
	_seat.is_keyboard = true
	for button in _panels:
		button.pressed.connect(_open.bind(button))
	CareerManager.round_closing.connect(_show_working)
	CareerManager.round_completed.connect(_on_round_completed)
	CareerManager.team_changed.connect(_refresh)
	%InboxButton.pressed.connect(%InboxPanel.open_latest)
	%InboxPanel.answered.connect(CareerManager.answer_message)
	%InboxPanel.message_read.connect(_on_message_read)
	%WeekPanel.week_planned.connect(func(focus: int, effort: int, free_time: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.PLAN_WEEK, [focus, effort, free_time]))
	%WeekPanel.helper_chosen.connect(func(helper: int, level: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.SET_HELPER, [helper, level]))
	%MePanel.games_requested.connect(_ask.bind(PlayerDecisions.ASK_FOR_GAMES))
	%MePanel.loan_requested.connect(_ask.bind(PlayerDecisions.ASK_FOR_LOAN))
	%MePanel.leave_requested.connect(func(wants_to: bool) -> void:
		CareerManager.decide_as_player(PlayerDecisions.ASK_TO_LEAVE, [int(wants_to)]))
	%MePanel.retire_requested.connect(_on_retire_requested)
	CareerManager.resume_background()
	_refresh()
	if CareerManager.is_closing_round():
		_show_working()
	else:
		_go_home()


func _process(_delta: float) -> void:
	if %Working.visible:
		%WorkingBar.value = CareerManager.round_progress()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_seat.is_keyboard = false
		_seat.device_id = event.device
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_seat.is_keyboard = true
		_seat.device_id = 0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_menu_pressed()


func _refresh() -> void:
	var career := CareerManager.active_career
	%PlayerName.text = career.controlled_player.display_name
	%Season.text = "%s   %s %d" % [career.managed_club.club_name,
			Calendar.date_text(career, career.current_day), career.season]
	%HomePanel.show_career(career, CareerManager.managed_fixture())
	%TeamPanel.show_club(career.managed_club, career.season)
	for panel: Control in [%InboxPanel, %WeekPanel, %MePanel, %HistoryPanel, %TablePanel,
			%FixturesPanel, %StatsPanel]:
		panel.show_career(career)
	_show_unread()


func _show_unread() -> void:
	var unread := Inbox.unread(CareerManager.active_career)
	%InboxButton.text = "Inbox (%d)" % unread if unread > 0 else "Inbox"


func _on_message_read(message_id: int) -> void:
	CareerManager.mark_read(message_id)
	_show_unread()


func _open(button: Button) -> void:
	for other in _panels:
		other.button_pressed = other == button
		_panels[other].visible = other == button


func _go_home() -> void:
	_open(%HomeButton)
	%HomePanel.focus_first()


## Cover the panels with a progress bar until the round is done.
func _show_working() -> void:
	for button in _panels:
		button.disabled = true
		_panels[button].visible = false
	%Working.visible = true


func _on_round_completed() -> void:
	%Working.visible = false
	for button in _panels:
		button.disabled = false
	_refresh()
	_go_home()


## Ask the manager for something. The answer is a message, so show it.
func _ask(kind: String) -> void:
	CareerManager.decide_as_player(kind)
	_open(%InboxButton)
	%InboxButton.grab_focus()
	%InboxPanel.open_latest()


func _on_retire_requested() -> void:
	CareerManager.decide_as_player(PlayerDecisions.RETIRE)
	_go_home()


func _on_play_requested() -> void:
	CareerManager.play_match(_seat)


func _on_simulate_requested() -> void:
	CareerManager.simulate_round()


func _on_next_season_requested() -> void:
	CareerManager.start_next_season()
	_on_round_completed()


func _on_offers_requested() -> void:
	_open(%InboxButton)
	for m in CareerManager.active_career.inbox:
		if m.kind == Inbox.OUT_OF_CONTRACT and Inbox.can_answer(m):
			%InboxPanel.open_message(m.id)
			return


func _on_menu_pressed() -> void:
	CareerManager.pause_background()
	GameManager.return_to_main_menu()
