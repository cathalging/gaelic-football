extends Control
## Player hub — the home screen of a Player Career. The buttons on the left choose the panel on
## the right. Panels are handed the career to show and report presses as signals; CareerManager
## makes every change. In a shared career people take turns here, as managers do in the career hub.

## Asks again before the main menu cuts guests off.
const LEAVE_TEXT := "Cut friends off?"
const NOT_SAVED := "Couldn't save! Is the disk full?"

## The device that last pressed something, which is who will play the match.
var _seat := MatchPlayerSlot.new()
## They asked the manager something, and the answer hasn't come yet. It may be on another computer.
var _is_asking := false
var _is_answering := false   # several people are choosing seats for a match they were asked to

## Nav button → the panel it opens.
@onready var _panels: Dictionary[Button, Control] = {
	%HomeButton: %HomePanel,
	%InboxButton: %InboxPanel,
	%WeekButton: %WeekPanel,
	%MeButton: %MePanel,
	%LifeButton: %LifePanel,
	%HistoryButton: %HistoryPanel,
	%TeamButton: %TeamPanel,
	%TableButton: %TablePanel,
	%FixturesButton: %FixturesPanel,
	%StatsButton: %StatsPanel,
	%PeopleButton: %PeoplePanel,
}


func _ready() -> void:
	_seat.is_keyboard = true
	for button in _panels:
		button.pressed.connect(_open.bind(button))
	CareerManager.round_closing.connect(_show_working)
	CareerManager.round_completed.connect(_on_round_completed)
	CareerManager.team_changed.connect(_on_team_changed)
	CareerManager.saving_changed.connect(_refresh)
	CareerManager.turn_changed.connect(_on_turn_changed)
	CareerManager.others_changed.connect(_on_others_changed)
	%HomePanel.reopen_requested.connect(CareerManager.reopen_turn)
	%HomePanel.aim_chosen.connect(func(level: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.SET_AIM, [level]))
	%HomePanel.session_requested.connect(CareerManager.start_session)
	%HomePanel.job_picked.connect(_on_job_picked)
	%HomePanel.skip_requested.connect(CareerManager.skip_to_match)
	%PeoplePanel.sharing_wanted.connect(_on_sharing_wanted)
	%Handover.taken.connect(_on_turn_taken)
	%PeoplePanel.join_requested.connect(GameManager.open_player_join)
	%PeoplePanel.removed.connect(CareerManager.remove_manager)
	%MatchSeats.chosen.connect(_on_seats_chosen)
	%MatchSeats.cancelled.connect(_on_seats_cancelled)
	CareerManager.invite_changed.connect(_show_invite)
	%InvitePanel.answered.connect(_on_invite_answered)
	%HomePanel.page_picked.connect(func(button_name: String) -> void:
		(get_node("%" + button_name) as Button).pressed.emit())
	%InboxButton.pressed.connect(%InboxPanel.open_latest)
	%InboxPanel.answered.connect(CareerManager.answer_message)
	%InboxPanel.message_read.connect(_on_message_read)
	%WeekPanel.week_planned.connect(func(focus: int, effort: int, free_time: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.PLAN_WEEK, [focus, effort, free_time]))
	%WeekPanel.helper_chosen.connect(func(helper: int, level: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.SET_HELPER, [helper, level]))
	%LifePanel.wanted.connect(func(thing: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.BUY, [thing]))
	%MePanel.games_requested.connect(_ask.bind(PlayerDecisions.ASK_FOR_GAMES))
	%MePanel.loan_requested.connect(_ask.bind(PlayerDecisions.ASK_FOR_LOAN))
	%MePanel.leave_requested.connect(func(wants_to: bool) -> void:
		CareerManager.decide_as_player(PlayerDecisions.ASK_TO_LEAVE, [int(wants_to)]))
	%MePanel.mark_picked.connect(func(kind: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.PICK_TRADEMARK, [kind]))
	%MePanel.mark_dropped.connect(func(kind: int) -> void:
		CareerManager.decide_as_player(PlayerDecisions.DROP_TRADEMARK, [kind]))
	%MePanel.retire_requested.connect(_on_retire_requested)
	%HomePanel/%WeekGuide.turned_off.connect(_on_tips_turned_off)
	%PageTip.shown_changed.connect(_on_tip_shown)
	CareerManager.resume_background()
	_refresh()
	if CareerManager.is_closing_round():
		_show_working()
	else:
		_start_turn()
	_show_invite()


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
	if not %Margin.visible or %InvitePanel.visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if not %Working.visible and not %HomePanel.visible:
			_go_home()
		else:
			_on_menu_pressed()


func _refresh() -> void:
	var career := CareerManager.active_career
	%PlayerName.text = career.controlled_player.display_name
	%Season.text = "%s   %s %d" % [career.managed_club.club_name,
			Calendar.date_text(career, career.current_day), career.season]
	if not CareerManager.can_save:
		%Season.text = NOT_SAVED
	_show_home(career)
	%TeamPanel.own_player = career.controlled_player
	%TeamPanel.show_club(SeriesRules.team_of(career), career.season)
	for panel: Control in [%InboxPanel, %WeekPanel, %MePanel, %LifePanel, %HistoryPanel, %TablePanel,
			%FixturesPanel, %StatsPanel]:
		panel.show_career(career)
	_show_people(career)
	_show_unread()


## The guide comes first, as the rest of the front page makes way for it.
func _show_home(career: Career) -> void:
	_show_guide(career)
	%HomePanel.show_career(career, CareerManager.managed_fixture(), CareerManager.can_kick_off(),
			CareerManager.managers_here().any(func(m: ManagerData) -> bool:
				return not m.is_ready and m != career.managers[career.seat]))


func _show_people(career: Career) -> void:
	%PeoplePanel.show_career(career, career.managers.map(CareerManager.is_here),
			CareerManager.is_guest(), CareerManager.sharing_code())


func _on_team_changed() -> void:
	_refresh()
	if _is_asking:
		_is_asking = false
		%InboxPanel.open_latest()


## Somebody at another computer did something, which may be to join this player's club.
func _on_others_changed() -> void:
	if CareerManager.active_career != null:
		_refresh()


func _on_sharing_wanted(on: bool) -> void:
	if not on:
		CareerManager.stop_sharing()
	elif not CareerManager.start_sharing():
		%PeoplePanel.show_problem("Could not open port %d. Is the game already sharing a career on this computer?" % CareerLink.PORT)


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
	var is_front := button == %HomeButton
	%PageTip.open_page(CareerManager.active_career, button.name, GameManager.settings, not is_front)
	if is_front:
		_show_home(CareerManager.active_career)


## A tip about the page needs the whole line, but not over a warning.
func _on_tip_shown(is_shown: bool) -> void:
	%PlayerName.visible = not is_shown
	%Season.visible = not is_shown or not CareerManager.can_save


## What is worth a look this week, for somebody new to careers.
func _show_guide(career: Career) -> void:
	var settings := GameManager.settings
	var is_over := career.managers[career.seat].is_ready or PlayerLife.is_over(career)
	%HomePanel.show_guide(CareerGuide.week(career, settings.seen_pages)
			if settings.career_tips and not is_over else null)


func _go_home() -> void:
	_open(%HomeButton)
	%HomePanel.focus_first()


## The front page, or in a shared career first a page that asks for the right person.
func _start_turn() -> void:
	_open(%HomeButton)
	if CareerManager.takes_turns():
		var career := CareerManager.active_career
		%Margin.visible = false
		%Handover.show_turn(Managers.name_of(career, career.seat), career.managed_club.club_name)
	else:
		_on_turn_taken()


func _on_turn_taken() -> void:
	%Margin.visible = true
	%HomePanel.focus_first()


func _on_turn_changed() -> void:
	_refresh()
	_start_turn()


## Cover the panels with a progress bar until the round is done.
func _show_working() -> void:
	for button in _panels:
		button.disabled = true
		_panels[button].visible = false
	%PageTip.close()
	%Working.visible = true


func _on_round_completed() -> void:
	%Working.visible = false
	for button in _panels:
		button.disabled = false
	_refresh()
	_start_turn()


## Ask the manager for something. The answer is a message, so show it.
func _ask(kind: String) -> void:
	_is_asking = true
	_open(%InboxButton)
	%InboxButton.grab_focus()
	CareerManager.decide_as_player(kind)


func _on_job_picked(club_id: int) -> void:
	CareerManager.go_into_management(club_id)
	GameManager.open_manager_hub()


func _on_retire_requested() -> void:
	CareerManager.decide_as_player(PlayerDecisions.RETIRE)
	_go_home()


## If anyone else's player is in the match too, first find out who plays with what.
func _on_play_requested() -> void:
	var career := CareerManager.active_career
	var seats := Managers.playing_in(career, CareerManager.managed_fixture()).filter(func(seat: int) -> bool:
		return CareerManager.is_here(career.managers[seat]))
	if seats.is_empty() or seats == [career.seat]:
		CareerManager.play_match(_seat)
		return
	var players: Array[PlayerData] = []
	for seat in seats:
		players.append(career.managers[seat].player)
	%Margin.visible = false
	%MatchSeats.ask(players)


func _on_seats_chosen(slots: Array[MatchPlayerSlot]) -> void:
	_on_turn_taken()
	if _is_answering:
		_is_answering = false
		CareerManager.answer_invite(Meetings.PLAY, slots)
	else:
		CareerManager.play_match_together(slots)


func _on_seats_cancelled() -> void:
	if _is_answering:
		_show_invite()
	else:
		_on_turn_taken()


## Ask about a live match with somebody at another computer, over whatever is open.
func _show_invite() -> void:
	if _is_answering:   # it isn't as it was when they answered
		_is_answering = false
		%MatchSeats.visible = false
		%Margin.visible = not %Handover.visible
	var was_open: bool = %InvitePanel.visible
	%InvitePanel.show_invite(CareerManager.invite)
	if was_open and not %InvitePanel.visible and %HomePanel.is_visible_in_tree():
		%HomePanel.focus_first()


## When several people here are asked, find out who plays with what.
func _on_invite_answered(how: String) -> void:
	if CareerManager.invite == null:
		return   # it was called off as they pressed
	var asked := CareerManager.invite.everyone()
	if how != Meetings.PLAY or asked.size() < 2:
		CareerManager.answer_invite(how)
		return
	var players: Array[PlayerData] = []
	for person: ManagerData in asked:
		players.append(person.player)
	_is_answering = true
	%InvitePanel.visible = false
	%Margin.visible = false
	%MatchSeats.ask(players)


func _on_simulate_requested() -> void:
	if CareerManager.is_shared():
		CareerManager.finish_turn()
	else:
		CareerManager.simulate_round()


func _on_next_season_requested() -> void:
	if CareerManager.is_shared():
		CareerManager.finish_turn()
	else:
		CareerManager.start_next_season()


func _on_offers_requested() -> void:
	_open(%InboxButton)
	for m in CareerManager.active_career.inbox:
		if m.kind == Inbox.OUT_OF_CONTRACT and Inbox.can_answer(m):
			%InboxPanel.open_message(m.id)
			return


func _on_tips_turned_off() -> void:
	GameManager.settings.set_career_tips(false)
	_show_home(CareerManager.active_career)
	%HomePanel.focus_first()


func _on_menu_pressed() -> void:
	if CareerManager.guest_count() > 0 and %MenuButton.text != LEAVE_TEXT:
		%MenuButton.text = LEAVE_TEXT
		%MenuButton.grab_focus()
		return
	CareerManager.pause_background()
	CareerManager.stop_sharing()
	GameManager.return_to_main_menu()
