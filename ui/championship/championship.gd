extends Control
## The home screen of a championship played on its own (see QuickChampionship): the county's next match
## on the left, and on the right the brackets, the last round's results and the best players.
## CareerManager makes every change and saves after each match, so it can be left at any time.

const RESULTS := "Results"
const STATS := "Stats"
const HELP_PROVINCE := "Lose here and your summer isn't over. The finalists go into the All-Ireland series, with the best of the rest by league place. Everyone else plays in the Tailteann Cup."
const HELP_SERIES := "Win your first two matches and you go straight to the quarter-finals. Win one and lose one, and you play in round 3. Lose two and you are out. From the quarter-finals on it is knockout."

const RUN_WIDTHS := {0: 64, 2: 212, 3: 80}

## The device that last pressed something, which is who will play the match.
var _seat := MatchPlayerSlot.new()
var _tabs: Dictionary[String, Button] = {}


func _ready() -> void:
	_seat.is_keyboard = true
	%Difficulty.set_options(Difficulty.NAMES, true)
	%Difficulty.selected = GameManager.settings.difficulty
	_add_tabs()
	CareerManager.round_closing.connect(_show_working)
	CareerManager.round_completed.connect(_on_round_completed)
	CareerManager.saving_changed.connect(_refresh)
	CareerManager.resume_background()
	_refresh()
	_open(_own_cup())
	if CareerManager.is_closing_round():
		_show_working()
	else:
		_focus_first()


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
	names.append_array([ChampionshipRules.ALL_IRELAND, ChampionshipRules.TAILTEANN, RESULTS, STATS])
	for title: String in names:
		var button := Button.new()
		button.text = title
		button.theme_type_variation = &"SmallButton"
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_open.bind(title))
		%Tabs.add_child(button)
		_tabs[title] = button


func _open(title: String) -> void:
	_tabs[title].button_pressed = true
	%Results.visible = title == RESULTS
	%Stats.visible = title == STATS
	%Bracket.visible = title not in [RESULTS, STATS]
	if %Bracket.visible:
		var career := CareerManager.active_career
		%BracketView.show_rounds(ChampionshipBracket.rounds(career, title), career.managed_club)
		%BracketHelp.text = HELP_PROVINCE if CountyWorld.PROVINCES.has(title) else HELP_SERIES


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
	var fixture := CareerManager.managed_fixture()
	%County.text = career.managed_club.club_name
	%Season.text = "All-Ireland Championship %d" % career.season if CareerManager.can_save \
			else "Couldn't save! Is the disk full?"
	%Play.visible = fixture != null
	%Watch.visible = fixture != null
	%Simulate.visible = fixture != null
	var is_over := LeagueRules.is_season_over(career)
	%Onward.visible = fixture == null and not is_over
	%Again.visible = is_over
	%Another.visible = is_over
	%Again.text = "Play again with %s" % career.managed_club.club_name
	if fixture != null:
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


func _show_match(career: Career, f: FixtureData) -> void:
	%Heading.text = f.competition
	%Match.text = "%s (%d) v %s (%d)" % [f.home.club_name, SquadRules.team_rating(f.home),
			f.away.club_name, SquadRules.team_rating(f.away)]
	%Detail.text = "%s. %s\nIf it ends level: extra time, then %s." % [Calendar.date_text(career, f.day),
			Occasions.forecast(career, f), "a replay" if ChampionshipRules.can_be_replayed(f) else "penalties"]


## Rounds to go, but no match in this one.
func _show_wait(career: Career) -> void:
	var own := QuickChampionship.own_matches(career)
	var is_out := QuickChampionship.is_out(career)
	%Heading.text = "Your championship is over" if is_out else "No match this round"
	%Onward.text = "See who wins it" if is_out else "Go to your next match"
	%Match.text = _last_result(own)
	if is_out:
		%Detail.text = "Your summer: %s." % CountyBoard.reached_text(CountyBoard.reached(career, career.managed_club))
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
			else "Your summer: %s." % CountyBoard.reached_text(CountyBoard.reached(career, career.managed_club))
	var second := ChampionshipRules.winner(career, ChampionshipRules.TAILTEANN)
	%Detail.text = "" if second == career.managed_club else "%s won the Tailteann Cup." % second.club_name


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
	for button: Button in _tabs.values() + [%Play, %Watch, %Simulate, %Onward, %Again, %Another]:
		button.disabled = on
	if on:
		for page: Control in [%Results, %Stats, %Bracket]:
			page.visible = false


func _show_working() -> void:
	_set_working(true)


func _on_round_completed() -> void:
	_set_working(false)
	_refresh()
	_open(_own_cup())
	_focus_first()


func _on_play_pressed() -> void:
	CareerManager.play_match(_seat)


func _on_watch_pressed() -> void:
	CareerManager.watch_match()


func _on_simulate_pressed() -> void:
	CareerManager.simulate_round()


func _on_onward_pressed() -> void:
	CareerManager.go_to_next_match()


func _on_again_pressed() -> void:
	CareerManager.new_championship(CareerManager.active_career.managed_club.club_name, randi())
	_on_round_completed()


func _on_another_pressed() -> void:
	CareerManager.pause_background()
	GameManager.open_championship_start()


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()


func _on_menu_pressed() -> void:
	CareerManager.pause_background()
	GameManager.return_to_main_menu()
