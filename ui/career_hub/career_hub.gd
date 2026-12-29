extends Control
## Career hub — the home screen of a Manager Career. The buttons on the left choose the
## panel on the right. Panels are handed the career to show and report presses as signals;
## CareerManager makes every change.
##
## The rest of the round is simulated in the background while this screen is open.

## Asks again before the main menu cuts guests off.
const LEAVE_TEXT := "Cut friends off?"
const NOT_SAVED := "Couldn't save! Is the disk full?"

## The device that last pressed something, which is who will play the match.
var _seat := MatchPlayerSlot.new()
## What is on show, to notice when the manager moves to another club, or a host sends the career
## again.
var _shown_club_id := 0
var _shown_career: Career = null

## Nav button → the panel it opens.
@onready var _panels: Dictionary[Button, Control] = {
	%OverviewButton: %OverviewPanel,
	%InboxButton: %InboxPanel,
	%PressButton: %PressPanel,
	%PlayersButton: %PlayersPanel,
	%SquadButton: %SquadPanel,
	%TacticsButton: %TacticsPanel,
	%TrainingButton: %TrainingPanel,
	%TransfersButton: %TransfersPanel,
	%TableButton: %TablePanel,
	%ClubButton: %ClubPanel,
	%FixturesButton: %FixturesPanel,
	%TeamTalkButton: %TeamTalkPanel,
	%DressingRoomButton: %DressingRoomPanel,
	%BackroomButton: %BackroomPanel,
	%BainisteoirButton: %BainisteoirPanel,
	%ManagersButton: %ManagersPanel,
	%StatsButton: %StatsPanel,
	%HistoryButton: %HistoryPanel,
	%OppositionButton: %OppositionPanel,
}


func _ready() -> void:
	_seat.is_keyboard = true
	if CareerManager.active_career.world == Career.COUNTY:
		_panels[%ClubButton as Button] = %BoardPanel
		_panels[%TransfersButton as Button] = %ClubsPanel
	for button in _panels:
		button.pressed.connect(_open.bind(button))
	CareerManager.round_closing.connect(_show_working)
	CareerManager.round_completed.connect(_on_round_completed)
	CareerManager.team_changed.connect(_on_team_changed)
	CareerManager.saving_changed.connect(func() -> void: _show_heading(CareerManager.active_career))
	CareerManager.turn_changed.connect(_on_turn_changed)
	CareerManager.others_changed.connect(_on_others_changed)
	CareerManager.invite_changed.connect(_show_invite)
	%InvitePanel.answered.connect(CareerManager.answer_invite)
	%OverviewPanel.reopen_requested.connect(CareerManager.reopen_turn)
	%ManagersPanel.sharing_wanted.connect(_on_sharing_wanted)
	%Handover.taken.connect(_on_turn_taken)
	%ManagersPanel.added.connect(CareerManager.add_manager)
	%ManagersPanel.removed.connect(CareerManager.remove_manager)
	%ManagersPanel.name_changed.connect(CareerManager.rename_manager)
	%BainisteoirPanel.profile_saved.connect(CareerManager.set_profile)
	%BainisteoirPanel.skill_chosen.connect(CareerManager.learn_skill)
	%PressPanel.answered.connect(CareerManager.answer_press)
	%PressPanel.skipped.connect(CareerManager.skip_press)
	for panel: Control in [%PressPanel, %TeamTalkPanel]:
		panel.closed.connect(func() -> void:
			_open(%OverviewButton)
			%OverviewPanel.focus_first())
	%OverviewPanel.job_picked.connect(_on_job_picked)
	%PressButton.pressed.connect(%PressPanel.focus_first)
	%SquadPanel.swap_requested.connect(CareerManager.swap_players)
	%SquadPanel.best_requested.connect(CareerManager.pick_best_team)
	%TacticsPanel.edited.connect(CareerManager.change_tactics)
	%TrainingPanel.training_chosen.connect(CareerManager.set_training)
	%TeamTalkPanel.talked.connect(CareerManager.talk_to_team)
	%TeamTalkButton.pressed.connect(%TeamTalkPanel.focus_first)
	%OppositionPanel.practice_wanted.connect(func() -> void: _open(%TacticsButton))
	%DressingRoomPanel.captain_picked.connect(CareerManager.set_captain)
	%DressingRoomPanel.teacher_picked.connect(CareerManager.set_teacher)
	%BackroomPanel.hire_requested.connect(CareerManager.hire)
	%BackroomPanel.left_to_assistant.connect(CareerManager.leave_to_assistant)
	%PlayersPanel.get_node("%Page").talked.connect(CareerManager.talk_to_player)
	%PlayersPanel.get_node("%Page").training_chosen.connect(CareerManager.set_own_training)
	%PlayersButton.pressed.connect(%PlayersPanel.show_list)
	for pane: Control in [%PlayersPanel.get_node("%Deal"), %TransfersPanel.get_node("%Deal")]:
		pane.bid_made.connect(CareerManager.make_bid)
		pane.contract_offered.connect(CareerManager.offer_contract)
		pane.listed.connect(CareerManager.list_player)
		pane.released.connect(CareerManager.release_player)
		pane.borrowed.connect(CareerManager.borrow_player)
		pane.lent.connect(CareerManager.lend_player)
		pane.scouted.connect(CareerManager.scout_player)
	%ClubsPanel.called_up.connect(CareerManager.call_up)
	%ClubsPanel.dropped.connect(CareerManager.drop_player)
	for panel: Control in [%ClubPanel, %BoardPanel]:
		panel.get_node("%Requests").work_wanted.connect(CareerManager.build)
		panel.get_node("%Requests").favour_wanted.connect(CareerManager.ask_board)
	%ClubPanel.sacking_chosen.connect(CareerManager.allow_sacking)
	%BoardPanel.sacking_chosen.connect(CareerManager.allow_sacking)
	%OverviewPanel.jobs_requested.connect(_on_jobs_requested)
	%OverviewPanel.skip_requested.connect(CareerManager.skip_autumn)
	var is_pro := CareerManager.active_career.world == Career.PRO
	if not is_pro:   # a county has a board but no money, and clubs in place of a market
		%TransfersButton.text = "Clubs"
		%ClubButton.text = "Board"
	%InboxPanel.answered.connect(CareerManager.answer_message)
	%InboxPanel.message_read.connect(_on_message_read)
	%InboxButton.pressed.connect(%InboxPanel.open_latest)
	%OverviewPanel/%WeekGuide.turned_off.connect(_on_tips_turned_off)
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
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_go_back()


## From any other panel to the front page, and from there to the main menu.
func _go_back() -> void:
	if %Margin.visible and not %Working.visible and not %OverviewPanel.visible:
		_open(%OverviewButton)
		%OverviewPanel.focus_first()
	else:
		_on_menu_pressed()


func _refresh() -> void:
	var career := CareerManager.active_career
	_shown_club_id = career.managed_club.id
	_shown_career = career
	_show_heading(career)
	_show_overview(career)
	_show_team(career)
	%TablePanel.show_career(career)
	%FixturesPanel.show_career(career)
	%StatsPanel.show_career(career)
	%HistoryPanel.show_career(career)


func _show_heading(career: Career) -> void:
	%ClubName.text = career.managed_club.club_name
	var profile := career.managers[career.seat].profile
	%Portrait.visible = profile != null
	if profile != null:
		%Portrait.show_look(profile.look, Bainisteoir.kit(profile, career.managed_club))
	var points := profile.points if profile != null else 0   # a number would widen the whole menu
	%BainisteoirButton.text = "Bainisteoir !" if points > 0 else "Bainisteoir"
	var whose := "%s   " % Managers.name_of(career, career.seat) \
			if CareerManager.is_shared() or profile != null else ""
	%Season.text = "%s%s %d   %s" % [whose, Calendar.date_text(career, career.current_day),
			Calendar.year_of(career, career.current_day),
			LeagueRules.competition_name(career, career.managed_club)]
	if not CareerManager.can_save:
		%Season.text = NOT_SAVED


func _on_team_changed() -> void:
	var career := CareerManager.active_career
	if career != _shown_career:
		_refresh()
		return
	if career.managed_club.id != _shown_club_id:   # the manager has taken another job
		_refresh()
		_open(%OverviewButton)
		%OverviewPanel.focus_first()
		return
	_show_heading(career)
	_show_team(career)
	_show_overview(career)   # the team rating


## The guide comes first, as the rest of the front page makes way for it.
func _show_overview(career: Career) -> void:
	_show_guide(career)
	var fixture := CareerManager.managed_fixture()
	var opponent := Managers.opponent_in(career, fixture, career.managed_club)
	%OverviewPanel.show_career(career, fixture, CareerManager.can_kick_off(),
			opponent == null or CareerManager.is_here(opponent))


## The front page, or in a shared career first a page that asks for the right person.
func _start_turn() -> void:
	_open(%OverviewButton)
	if CareerManager.takes_turns():
		var career := CareerManager.active_career
		%Margin.visible = false
		%Handover.show_turn(Managers.name_of(career, career.seat), career.managed_club.club_name)
	else:
		_on_turn_taken()


func _on_turn_taken() -> void:
	%Margin.visible = true
	%OverviewPanel.focus_first()


## Ask about a live match with somebody at another computer, over whatever is open.
func _show_invite() -> void:
	var was_open: bool = %InvitePanel.visible
	%InvitePanel.show_invite(CareerManager.invite)
	if was_open and not %InvitePanel.visible and %OverviewPanel.is_visible_in_tree():
		%OverviewPanel.focus_first()


func _on_turn_changed() -> void:
	_refresh()
	_start_turn()


## Somebody at another computer did something. Only what can show it is filled in again, so that
## nothing the manager is in the middle of is lost.
func _on_others_changed() -> void:
	var career := CareerManager.active_career
	if career == null:
		return
	_show_overview(career)
	_show_managers(career)
	%InboxPanel.show_career(career)
	_show_unread()


func _show_managers(career: Career) -> void:
	%ManagersPanel.show_career(career, career.managers.map(CareerManager.is_here),
			CareerManager.is_guest(), CareerManager.sharing_code())


func _on_sharing_wanted(on: bool) -> void:
	if not on:
		CareerManager.stop_sharing()
	elif not CareerManager.start_sharing():
		%ManagersPanel.show_problem("Could not open port %d. Is the game already sharing a career on this computer?" % CareerLink.PORT)


## Who the team plays next, for the practice match. What another person has planned is theirs.
func _show_opponent(career: Career) -> void:
	var f := CareerManager.managed_fixture()
	var opponent: ClubData = null
	if f != null:
		opponent = f.away if f.home == career.managed_club else f.home
	if opponent == null or opponent.tactics == null or Managers.is_run_by_a_person(career, opponent):
		%TacticsPanel.show_opponent("", null)
	else:
		%TacticsPanel.show_opponent(opponent.club_name, opponent.tactics)


## The panels that change with a decision.
func _show_team(career: Career) -> void:
	%SquadPanel.show_club(career.managed_club, career.season)
	var club := career.managed_club
	var home_kit := Appearance.home_kit_of(club)
	%TacticsPanel.show_team(club.tactics, club.squad.slice(0, SquadRules.STARTERS),
			[home_kit, KitRules.keeper_kit(home_kit)] as Array[KitData], club.saved_tactics)
	_show_opponent(career)
	%PlayersPanel.show_career(career)
	%TrainingPanel.show_career(career)
	%TeamTalkPanel.show_career(career)
	%DressingRoomPanel.show_career(career)
	%OppositionPanel.show_career(career)
	%BackroomPanel.show_career(career)
	%InboxPanel.show_career(career)
	%TransfersPanel.show_career(career)
	%ClubsPanel.show_career(career)
	%ClubPanel.show_career(career)
	_show_managers(career)
	%BainisteoirPanel.show_career(career)
	%PressPanel.show_career(career)
	%PressButton.text = "Press (1)" if career.managers[career.seat].interview != null else "Press"
	%BoardPanel.show_career(career)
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
	var is_front := button == %OverviewButton
	%PageTip.open_page(CareerManager.active_career, button.name, GameManager.settings, not is_front)
	if is_front:
		_show_overview(CareerManager.active_career)


## A tip about the page needs the whole line, but not over a warning.
func _on_tip_shown(is_shown: bool) -> void:
	%ClubName.visible = not is_shown
	%Season.visible = not is_shown or not CareerManager.can_save


## What is worth a look this week, for somebody new to careers.
func _show_guide(career: Career) -> void:
	var settings := GameManager.settings
	var is_over := career.managers[career.seat].is_ready
	%OverviewPanel.show_guide(CareerGuide.week(career, settings.seen_pages)
			if settings.career_tips and not is_over else null)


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


func _on_play_requested() -> void:
	CareerManager.play_match(_seat)


func _on_watch_requested() -> void:
	CareerManager.watch_match()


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


func _on_jobs_requested() -> void:
	_open(%InboxButton)
	for m in CareerManager.active_career.inbox:
		if m.kind == Inbox.SACKED and Inbox.can_answer(m):
			%InboxPanel.open_message(m.id)
			return


## Something on the front page's list of things to do, by the name of the button that opens it.
func _on_job_picked(button_name: String) -> void:
	(get_node("%" + button_name) as Button).pressed.emit()
	if button_name == "InboxButton":
		%InboxPanel.open_question()


func _on_tips_turned_off() -> void:
	GameManager.settings.set_career_tips(false)
	_show_overview(CareerManager.active_career)
	%OverviewPanel.focus_first()


func _on_menu_pressed() -> void:
	if CareerManager.guest_count() > 0 and %MenuButton.text != LEAVE_TEXT:
		%MenuButton.text = LEAVE_TEXT
		%MenuButton.grab_focus()
		return
	CareerManager.pause_background()
	CareerManager.stop_sharing()
	GameManager.return_to_main_menu()
