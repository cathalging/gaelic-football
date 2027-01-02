extends Control
## The home screen of a championship played on its own (see QuickChampionship): the county's next match
## on the left, and on the right the brackets, the last round's results and the best players.
## CareerManager makes every change and saves after each match, so it can be left at any time.
##
## With friends, the left is about whoever's turn it is, and the Friends page has everybody. Nothing is
## hidden from anybody here, so those at one computer aren't asked for as they are in a career.

const FRIENDS := "Friends"
## Asks again before the main menu cuts friends off.
const LEAVE_TEXT := "Cut friends off?"

const RESULTS := "Results"
const STATS := "Stats"
const HELP_PROVINCE := "Lose here and your summer isn't over. The finalists go into the All-Ireland series, with the best of the rest by league place. Everyone else plays in the Tailteann Cup."
const HELP_SERIES := "Win your first two matches and you go straight to the quarter-finals. Win one and lose one, and you play in round 3. Lose two and you are out. From the quarter-finals on it is knockout."

const RUN_WIDTHS := {0: 64, 2: 212, 3: 80}

## The device that last pressed something, which is who will play the match.
var _seat := MatchPlayerSlot.new()
var _tabs: Dictionary[String, Button] = {}
var _page := ""   # the tab that is open


func _ready() -> void:
	_seat.is_keyboard = true
	%Difficulty.set_options(Difficulty.NAMES, true)
	%Difficulty.selected = GameManager.settings.difficulty
	_add_tabs()
	CareerManager.round_closing.connect(_show_working)
	CareerManager.round_completed.connect(_on_round_completed)
	CareerManager.saving_changed.connect(_refresh)
	CareerManager.team_changed.connect(_refresh)
	CareerManager.others_changed.connect(_refresh)
	CareerManager.turn_changed.connect(_on_turn_changed)
	CareerManager.invite_changed.connect(_show_invite)
	%InvitePanel.answered.connect(CareerManager.answer_invite)
	%Friends.added.connect(CareerManager.add_manager)
	%Friends.removed.connect(CareerManager.remove_manager)
	%Friends.name_changed.connect(CareerManager.rename_manager)
	%Friends.sharing_wanted.connect(_on_sharing_wanted)
	%Friends.person_picked.connect(CareerManager.show_person)
	%Friends.county_wanted.connect(CareerManager.change_county)
	CareerManager.resume_background()
	_refresh()
	_open(_first_page())
	if CareerManager.is_closing_round():
		_show_working()
	else:
		_focus_first()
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
		_on_menu_pressed()


# ── The brackets ───────────────────────────────────────────────────────────────

func _add_tabs() -> void:
	var group := ButtonGroup.new()
	var names: Array = CountyWorld.PROVINCES.keys()
	names.append_array([ChampionshipRules.ALL_IRELAND, ChampionshipRules.TAILTEANN, RESULTS, STATS, FRIENDS])
	for title: String in names:
		var button := Button.new()
		button.text = title
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_open.bind(title))
		if title == FRIENDS:   # the brackets need the room, so it goes beside the way out
			%Foot.add_child(button)
			%Foot.move_child(button, 0)
		else:
			button.theme_type_variation = &"SmallButton"
			%Tabs.add_child(button)
		_tabs[title] = button


func _open(title: String) -> void:
	_page = title
	_tabs[title].button_pressed = true
	%Friends.visible = title == FRIENDS
	%Results.visible = title == RESULTS
	%Stats.visible = title == STATS
	%Bracket.visible = title not in [RESULTS, STATS, FRIENDS]
	if %Bracket.visible:
		var career := CareerManager.active_career
		%BracketView.show_rounds(ChampionshipBracket.rounds(career, title), career.managed_club,
				career.managers.map(func(m: ManagerData) -> ClubData: return m.club))
		%BracketHelp.text = HELP_PROVINCE if CountyWorld.PROVINCES.has(title) else HELP_SERIES


## Who is playing comes first before the start, and then the competition they are in.
func _first_page() -> String:
	return FRIENDS if CareerManager.active_career.is_gathering else _own_cup()


## The competition the county plays in next, or was last in.
func _own_cup() -> String:
	var own := QuickChampionship.own_matches(CareerManager.active_career)
	return own[-1].cup if not own.is_empty() else CountyWorld.province_of(CareerManager.active_career.managed_club)


func _show_results(career: Career) -> void:
	var week := career.current_round - 1
	var is_first := week < QuickChampionship.first_week(career)
	%ResultsHeading.text = "No matches played yet" if is_first else LeagueRules.round_name(career, week)
	%ResultList.show_fixtures(LeagueRules.round_fixtures(career, week, 0), career.managed_club)


# ── The county ─────────────────────────────────────────────────────────────────

func _refresh() -> void:
	var career := CareerManager.active_career
	if career == null:
		return   # the host has gone, and this screen goes next
	var fixture := CareerManager.managed_fixture()
	var me := career.managers[career.seat]
	var is_shared := CareerManager.is_shared()
	var is_guest := CareerManager.is_guest()
	%County.text = career.managed_club.club_name
	%Season.text = "%sAll-Ireland Championship %d" % ["%s   " % Managers.name_of(career, career.seat) if is_shared else "",
			career.season] if CareerManager.can_save else "Couldn't save! Is the disk full?"
	var is_waiting := me.is_ready and not career.is_gathering
	var can_play := fixture != null and not fixture.played and not is_waiting and not career.is_gathering
	%Play.visible = can_play
	%Together.visible = can_play and CareerManager.can_ask_for_help()
	%Watch.visible = can_play
	%Simulate.visible = can_play
	var is_over := LeagueRules.is_season_over(career)
	%Onward.visible = not can_play and not is_over and not (career.is_gathering and is_guest) \
			and not (is_waiting and (fixture == null or fixture.played))
	%Again.visible = is_over and not is_guest
	%Another.visible = %Again.visible
	%Again.text = "Play again with %s" % career.managed_club.club_name if not is_shared else "Play another together"
	if career.is_gathering:
		_show_gathering(career, is_guest)
	elif is_waiting:
		_show_waiting(career, fixture)
	elif fixture != null:
		_show_match(career, fixture)
	elif is_over:
		_show_end(career)
	else:
		_show_wait(career)
	var run := QuickChampionship.own_matches(career)
	run.reverse()   # the latest first, in sight without scrolling
	%Run.show_season(run, career.managed_club)
	for column: int in RUN_WIDTHS:   # in small type, so that the names have room
		%Run.set_column_custom_minimum_width(column, RUN_WIDTHS[column])
	_show_results(career)
	%Stats.show_career(career)
	%Friends.show_career(career, career.managers.map(CareerManager.is_here), is_guest, CareerManager.sharing_code())
	if _page not in ["", RESULTS, STATS, FRIENDS] and %Bracket.visible:
		_open(_page)   # somebody's county may have changed


## Before the start, while friends join.
func _show_gathering(career: Career, is_guest: bool) -> void:
	%Heading.text = "Who is playing?"
	%Match.text = "\n".join(range(career.managers.size()).map(func(seat: int) -> String:
		return "%s: %s" % [Managers.name_of(career, seat), career.managers[seat].club.club_name]))
	%Detail.text = "Waiting for %s to start." % Managers.name_of(career, 0) if is_guest \
			else "Add friends on the Friends page, here or from their own computers. You can meet each other on the way to the final."
	%Onward.text = "Start the championship"


## The round goes on without this person, who has nothing left to do in it.
func _show_waiting(career: Career, fixture: FixtureData) -> void:
	%Heading.text = "Waiting for %s" % Managers.waiting_for(career)
	%Onward.text = "Go back to your match"
	if fixture != null and not fixture.played:
		%Match.text = "%s v %s" % [fixture.home.club_name, fixture.away.club_name]
		%Detail.text = "Your match will be simulated when the others are done."
		return
	%Match.text = _last_result(QuickChampionship.own_matches(career).filter(
			func(f: FixtureData) -> bool: return f.played))
	if fixture != null:
		%Detail.text = "The other matches are played when everybody is done."
	elif QuickChampionship.is_out(career):
		%Detail.text = _summer_text(career)
	else:
		%Detail.text = "You have no match this round."


func _show_match(career: Career, f: FixtureData) -> void:
	%Heading.text = f.competition
	%Match.text = "%s (%d) v %s (%d)" % [f.home.club_name, SquadRules.team_rating(f.home),
			f.away.club_name, SquadRules.team_rating(f.away)]
	%Detail.text = "%s. %s\nIf it ends level: extra time, then %s." % [Calendar.date_text(career, f.day),
			Occasions.forecast(career, f), "a replay" if ChampionshipRules.can_be_replayed(f) else "penalties"]
	var opponent := Managers.opponent_in(career, f, career.managed_club)
	if opponent != null:
		%Detail.text = "You meet %s!%s\n%s" % [Managers.called(opponent), "" if CareerManager.is_here(opponent)
				else " They will be asked to play it live.", %Detail.text]


## Rounds to go, but no match in this one.
func _show_wait(career: Career) -> void:
	var own := QuickChampionship.own_matches(career)
	var is_out := QuickChampionship.is_out(career)
	%Heading.text = "Your championship is over" if is_out else "No match this round"
	%Onward.text = "See who wins it" if is_out else "Go to your next match"
	%Match.text = _last_result(own)
	if is_out:
		%Detail.text = _summer_text(career)
	elif own.is_empty() or LeagueRules.winner(own[-1]) == career.managed_club:
		%Detail.text = "You are straight into a later round."
	else:
		%Detail.text = "Out of the province, but not out of the summer. The All-Ireland series and the Tailteann Cup come next."


func _show_end(career: Career) -> void:
	var champions := ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND)
	var titles := QuickChampionship.titles(career)
	%Heading.text = "%s are All-Ireland champions%s" % [champions.club_name,
			"!" if champions == career.managed_club else ""]
	%Match.text = "You won %s!" % " and ".join(titles) if not titles.is_empty() \
			else _summer_text(career)
	var second := ChampionshipRules.winner(career, ChampionshipRules.TAILTEANN)
	%Detail.text = "" if second == career.managed_club else "%s won the Tailteann Cup." % second.club_name


func _summer_text(career: Career) -> String:
	return "Your summer: %s." % CountyBoard.reached_text(CountyBoard.reached(career, career.managed_club))


func _last_result(own: Array[FixtureData]) -> String:
	if own.is_empty():
		return ""
	var f := own[-1]
	return "%s %s %s%s" % [f.home.club_name, LeagueRules.score_text(f), f.away.club_name,
			MatchEnding.text(f.result)]


func _focus_first() -> void:
	for button: Button in [%Play, %Onward, %Again]:
		if button.visible:
			button.grab_focus()
			return


# ── Pressed ────────────────────────────────────────────────────────────────────

func _set_working(on: bool) -> void:
	%Working.visible = on
	for button: Button in _tabs.values() + [%Play, %Together, %Watch, %Simulate, %Onward, %Again, %Another]:
		button.disabled = on
	if on:
		for page: Control in [%Results, %Stats, %Bracket, %Friends]:
			page.visible = false


func _show_working() -> void:
	_set_working(true)


func _on_round_completed() -> void:
	_set_working(false)
	_refresh()
	_open(_first_page())
	_focus_first()


## Somebody else at this computer takes over.
func _on_turn_changed() -> void:
	_refresh()
	if _page != FRIENDS:
		_open(_first_page())
	_focus_first()


func _show_invite() -> void:
	var was_open: bool = %InvitePanel.visible
	%InvitePanel.show_invite(CareerManager.invite, true)
	if was_open and not %InvitePanel.visible:
		_focus_first()


func _on_sharing_wanted(on: bool) -> void:
	if not on:
		CareerManager.stop_sharing()
	elif not CareerManager.start_sharing():
		%Friends.show_problem("Could not open port %d. Is the game already open on this computer?" % CareerLink.PORT)


func _on_play_pressed() -> void:
	CareerManager.play_match(_seat)


func _on_together_pressed() -> void:
	CareerManager.play_with_help()


func _on_watch_pressed() -> void:
	CareerManager.watch_match()


func _on_simulate_pressed() -> void:
	if CareerManager.is_shared():
		CareerManager.finish_turn()
	else:
		CareerManager.simulate_round()


func _on_onward_pressed() -> void:
	var career := CareerManager.active_career
	if career.is_gathering:
		CareerManager.begin_championship()
	elif career.managers[career.seat].is_ready:
		CareerManager.reopen_turn()
	elif CareerManager.is_shared():
		CareerManager.go_on()
	else:
		CareerManager.go_to_next_match()


func _on_again_pressed() -> void:
	if CareerManager.is_shared():
		CareerManager.gather_again(randi())
		return
	CareerManager.new_championship(CareerManager.active_career.managed_club.club_name, randi())
	_on_round_completed()


func _on_another_pressed() -> void:
	CareerManager.pause_background()
	CareerManager.stop_sharing()
	GameManager.open_championship_start()


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()


func _on_menu_pressed() -> void:
	if CareerManager.guest_count() > 0 and %Menu.text != LEAVE_TEXT:
		%Menu.text = LEAVE_TEXT
		%Menu.grab_focus()
		return
	CareerManager.pause_background()
	CareerManager.stop_sharing()
	GameManager.return_to_main_menu()
