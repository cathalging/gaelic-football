extends SceneTree
## Goes through every screen of the menus and careers, and checks that it fits, that something has
## the focus, and that the arrow keys can reach everything on it.
## Run: godot --headless --fixed-fps 60 --path . -s tests/screens_test_cli.gd
## Exits with code 1 if any check fails.

const SIDES: Array[Side] = [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]

var _failures := 0
var _screens := 0
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	seed(3)
	var own_settings: GameSettings = _game.settings
	_game.settings = GameSettings.new()   # so that every tip comes up
	root.size = Vector2i(1920, 1080)   # without a window it is a square, and everything fits
	var saves: Array[String] = []
	_game.return_to_main_menu()
	await _check_screen("main menu")
	_game.open_settings()
	await _check_screen("settings")
	_game.open_tutorial()
	await _check_screen("how to play")
	_game.start_quick_play()
	await _check_screen("quick play")
	_game.open_finishes()
	await _check_screen("classic finishes")
	await _check_championship()
	_game.open_live_setup()
	await _check_screen("live match")
	current_scene.get_node("%Host").pressed.emit()
	await _check_screen("live match lobby")
	_game.close_live_session()
	for world: String in [Career.PRO, Career.COUNTY]:
		_game.start_manager_career()
		await _check_screen("career start")
		current_scene._create_manager(world)
		await _check_screen("create a manager")
		current_scene._on_manager_made()
		await _check_screen("clubs")
		_careers.new_career(CareerFactory.clubs_of(world)[3].club_name, 5, world)
		saves.append(_careers.save_path)
		_game.open_career_hub()
		await _frames(4)
		_careers.simulate_round()
		while _careers.is_closing_round():
			await process_frame
		# As it is later in a season, with every list on the Training screen full.
		var squad: Array[PlayerData] = _careers.active_career.managed_club.squad
		for i in 10:
			squad[i].season_start_rating = SquadRules.natural_rating(squad[i]) + (3 if i < 5 else -3)
		var form := ManagerForm.new()
		form.manager_name = "Aoife Fitzmaurice"
		form.home = Bainisteoir.homes()[0]
		form.background = Bainisteoir.BACKGROUNDS.keys()[0]
		_careers.set_profile(form)
		_careers.active_career.managers[0].profile.points = 12
		squad[0].grievance = 80   # two rows and one brewing, for the most the Dressing room has to say
		squad[0].grievance_over = FallingOut.Cause.REFUSED + 1
		squad[0].is_at_odds = true
		squad[0].feud = squad[1].id
		squad[1].feud = squad[0].id
		squad[2].grievance = 40
		squad[2].grievance_over = 1
		_careers.team_changed.emit()
		await _check_hub(world)
		current_scene.get_node("%OverviewPanel/%Aim").text = "The board's target: " \
				+ CountyBoard._AIMS[CountyBoard.Reached.TAILTEANN_LAST_EIGHT]
		await _check_screen("%s, a long target" % world)
		await _check_every_role(world)
		await _check_every_player(world)
		await _check_every_rival(world)
	await _check_match()
	_game.start_player_career()
	await _check_screen("player start")
	var start := current_scene
	start.get_node("%NewPlayer").pressed.emit()
	await _check_screen("new player")
	start.get_node("%Continue").pressed.emit()
	await _check_screen("player clubs")
	for button: Button in start.get_node("%ClubPicker/%Clubs").get_children():
		if not button.disabled:
			button.pressed.emit()
			break
	start.get_node("%Start").pressed.emit()
	saves.append(_careers.save_path)
	await _frames(4)
	await _check_hub("player")
	for path in saves:
		_careers.delete_save(path)
	own_settings.save()
	print("Screen checks, %d screens: %s" % [_screens,
			"all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(1 if _failures > 0 else 0)


## The championship on its own, at its start, half way and at the end.
func _check_championship() -> void:
	var path: String = _careers.CHAMPIONSHIP_PATH
	var kept := FileAccess.get_file_as_bytes(path)
	_careers.new_championship("Fermanagh", 5)   # a long name
	_game.open_championship_start()
	await _check_screen("championship start")
	_game.open_career_hub()
	await _frames(4)
	for stage: String in ["start", "half way", "end"]:
		for title: String in current_scene._tabs:
			current_scene._tabs[title].pressed.emit()
			await _check_screen("championship %s, %s" % [stage, title])
		for i in {"start": 5, "half way": 20, "end": 0}[stage]:
			if not LeagueRules.is_season_over(_careers.active_career):
				WeekRules.finish_week(_careers.active_career)
		current_scene._on_round_completed()
	_careers.gather_championship("Fermanagh", 5, "Aoife Fitzmaurice")
	_careers.add_manager("Ben", _careers.active_career.clubs[3].id)
	_game.open_career_hub()
	await _check_screen("championship with friends")
	_careers.start_sharing(24711)
	await _check_screen("championship shared")
	_careers.begin_championship()
	for title: String in ["Ulster", "Friends"]:
		current_scene._tabs[title].pressed.emit()
		await _check_screen("championship with friends under way, %s" % title)
	_careers.stop_sharing()
	_game.open_championship_start()
	await _frames(2)
	current_scene.get_node("%Join").pressed.emit()
	await _check_screen("join a championship")
	_careers.delete_save(path)
	if not kept.is_empty():
		FileAccess.open(path, FileAccess.WRITE).store_buffer(kept)


## Every panel of a career hub, with the tabs inside them, and the way back to the front page.
func _check_hub(label: String) -> void:
	var hub := current_scene
	for nav: Button in hub._panels:
		if not nav.visible:
			continue
		var panel: Control = hub._panels[nav]
		nav.grab_focus()
		nav.pressed.emit()
		await _check_screen("%s, %s" % [label, nav.text])
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.text in ["Instructions", "Kickouts", "Frees", "Saved", "Best in the league", "Match reports",
					"Talk to this player, or set their training", "Change name or look", "Relations", "Championship",
					"Your seasons", "Build and ask", "Awards", "Records", "Champions"]:
				button.pressed.emit()
				await _check_screen("%s, %s" % [label, button.text])
	await _press(KEY_ESCAPE)
	_check("%s: Esc goes to the front page first" % label, current_scene == hub
			and (hub._panels.values()[0] as Control).visible and root.gui_get_focus_owner() != null)


## A player's place and what a role does are written beside the pitch, and mustn't push it off the screen.
func _check_every_role(label: String) -> void:
	var editor: Node = current_scene.get_node("%TacticsPanel")
	current_scene.get_node("%TacticsButton").pressed.emit()
	editor._open(0)
	var widest := 0.0
	for preset: Button in editor.get_node("%Presets").get_children():
		preset.pressed.emit()
		for i in range(1, 15):
			editor._on_board_picked(i)
			editor._on_duty_changed(0 if i % 2 == 0 else 2)
			await _frames(2)
			widest = maxf(widest, (current_scene.get_node("%Margin") as Control).get_combined_minimum_size().x)
	_check("%s, every role fits beside the pitch (%d)" % [label, widest], widest <= root.size.x)


## What there is to say of a player differs, and most of all is said of one who is hurt and has played.
func _check_every_player(label: String) -> void:
	var career: Career = _careers.active_career
	var panel: Node = current_scene.get_node("%PlayersPanel")
	current_scene.get_node("%PlayersButton").pressed.emit()
	var margin := current_scene.get_node("%Margin") as Control
	var most := Vector2.ZERO
	for p in career.managed_club.squad:
		var numbers := PlayerSeasonStats.new()
		numbers.season = career.season
		numbers.appearances = 12
		numbers.goals = 3
		numbers.points = 30
		numbers.two_pointers = 4
		p.seasons.append(numbers)
		p.injury_weeks = 3
		p.injury = "a torn hamstring"
		panel.show_list()
		panel._on_player_selected(p.id)
		await _frames(2)
		most = most.max(margin.get_combined_minimum_size())
		panel._on_open_pressed()
		await _frames(2)
		most = most.max(margin.get_combined_minimum_size())
	_check("%s, every player fits on their page (%s)" % [label, most], most.x <= root.size.x and most.y <= root.size.y)


## What there is to say of the next team differs too.
func _check_every_rival(label: String) -> void:
	var career: Career = _careers.active_career
	var panel: Node = current_scene.get_node("%OppositionPanel")
	current_scene.get_node("%OppositionButton").pressed.emit()
	var margin := current_scene.get_node("%Margin") as Control
	var most := Vector2.ZERO
	var now := career.current_round
	for week in range(1, LeagueRules.league_rounds(career) + 1):
		career.current_round = week
		var rival := ManManagement.rival_of(career)
		if rival == null:
			continue
		for p in rival.squad.slice(20, 23):   # three who are missed
			p.injury_weeks = 2
			p.shooting = 95
			p.passing = 95
			p.tackling = 95
		panel.show_career(career)
		await _frames(2)
		most = most.max(margin.get_combined_minimum_size())
	career.current_round = now
	_check("%s, every rival fits on the page (%s)" % [label, most], most.x <= root.size.x and most.y <= root.size.y)


## The menu over a watched match.
func _check_match() -> void:
	_careers.watch_match()
	await _frames(30)
	var scene := current_scene
	await _check_screen("watching")
	scene._open_menu()
	var menu: Node = scene.get_node("%MatchMenu")
	for nav: Button in menu._panels:
		nav.pressed.emit()
		await _check_screen("match menu, %s" % nav.text, menu)
	menu.get_node("%BenchButton").pressed.emit()
	var bench: Node = menu.get_node("%Bench")
	(bench.get_node("%Pitch").get_child(0).get_child(0) as Button).grab_focus()
	bench.show_squad(bench._squad, 1)
	await _frames(3)
	var focus := root.gui_get_focus_owner()
	_check("the focus stays on the page when it is filled in again", focus != null
			and bench.is_ancestor_of(focus))
	paused = false


## `within` is what is on show, if that isn't the whole scene.
func _check_screen(label: String, within: Node = null) -> void:
	await _frames(4)
	_screens += 1
	if within == null:
		within = current_scene
	var focus := root.gui_get_focus_owner()
	_check("%s: something has the focus" % label, focus != null)
	if focus == null:
		return
	var reached: Dictionary[Control, bool] = {focus: true}
	var queue: Array[Control] = [focus]
	while not queue.is_empty():
		var from: Control = queue.pop_back()
		for side in SIDES:
			var next := from.find_valid_focus_neighbor(side)
			if next != null and not reached.has(next):
				reached[next] = true
				queue.append(next)
	var screen := root.get_visible_rect().grow(1.0)
	for control: Control in within.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree():
			continue
		if control.focus_mode == Control.FOCUS_ALL and not reached.has(control) \
				and not (control is BaseButton and (control as BaseButton).disabled):
			_check("%s: the arrows reach %s" % [label, within.get_path_to(control)], false)
		if (control is Button or control is Label) and not _is_scrolled(control, within) \
				and not screen.encloses(control.get_global_rect()):
			_check("%s: %s is on the screen" % [label, within.get_path_to(control)], false)


func _is_scrolled(control: Control, within: Node) -> bool:
	var parent := control.get_parent()
	while parent != null and parent != within:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("FAILED: %s" % what)
