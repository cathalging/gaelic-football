extends SceneTree
## Checks what careers tell somebody new to them: tips on each page, the first weeks, and turning them off.
## Run: godot --headless --fixed-fps 60 --path . -s tests/career_guide_test_cli.gd
## Exits with code 1 if any check fails. The player's own settings are put back at the end.

const HOME_NEWS_HEIGHT := 130.0

var _failures := 0
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	seed(3)
	root.size = Vector2i(1920, 1080)
	var own_settings: GameSettings = _game.settings
	for kind: String in [Career.PRO, Career.COUNTY, "player"]:
		_game.settings = GameSettings.new()
		if kind == "player":
			_game.start_player_career()
			_careers.new_player_career(CareerFactory.clubs_of(Career.PRO)[13].club_name, 5, _form())
		else:
			_game.start_manager_career()
			_careers.new_career(CareerFactory.clubs_of(kind)[3].club_name, 5, kind)
			_check_aims(kind)
		var path: String = _careers.save_path
		_game.open_career_hub()
		await _frames(4)
		await _check_weeks(kind)
		await _check_pages(kind)
		await _check_turning_off(kind)
		_careers.pause_background()
		_careers.delete_save(path)
	own_settings.save()
	print("Career guide checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## What the club list says the board will ask for is what it does ask for.
func _check_aims(world: String) -> void:
	var picker: Node = load("res://ui/career_start/club_picker.tscn").instantiate()
	root.add_child(picker)
	picker.show_world(world)
	for club: ClubData in picker._clubs:
		var real: ClubData = _careers.active_career.clubs.filter(func(c: ClubData) -> bool:
			return c.club_name == club.club_name)[0]
		_check("%s: %s are asked to %s" % [world, club.club_name, picker._aim_text(club)],
				picker._aim_text(club) == Finance.aim_text(real).to_lower())
	picker.free()


## Each week's tip fits on the front page with everything else there, and its buttons work.
func _check_weeks(kind: String) -> void:
	var hub := current_scene
	var career: Career = _careers.active_career
	var front: Control = hub._panels.values()[0]
	var guide: WeekGuide = front.get_node("%WeekGuide")
	var tips := 0
	if kind == "player":
		career.player_life.last_week.assign(["Drew 3-11 to 2-14 against Port Eskin.", "You were rated 6.1 in 13 minutes.",
				"You were outplayed by Donal McLoughlin, who was rated 7.1."])
	for week in range(1, LeagueRules.league_rounds(career) + 3):
		career.current_round = week
		hub._refresh()
		await _frames(3)
		tips += int(guide.visible)
		var margin: Control = hub.get_node("%Margin")
		_check("%s, week %d fits (%s)" % [kind, week, margin.get_combined_minimum_size()],
				margin.get_combined_minimum_size().y <= root.size.y and margin.get_combined_minimum_size().x <= root.size.x)
		if not guide.visible:
			continue
		_check("%s, week %d fits on two lines" % [kind, week], guide.get_node("%Text").get_line_count() <= 2
				and guide.get_node("%Text").get_visible_line_count() == guide.get_node("%Text").get_line_count())
		for step: Array in guide.week.steps:
			_check("%s, week %d: %s is a page" % [kind, week, step[0]], hub._panels.has(hub.get_node("%" + step[0])))
	_check("%s has a tip in the first weeks and one later (%d)" % [kind, tips], tips >= 4)
	career.current_round = 1
	hub._refresh()
	await _frames(3)
	var step: Array = guide.week.steps[0]
	(guide.get_node("%Steps").get_child(0) as Button).pressed.emit()
	await _frames(2)
	_check("%s: the first button opens its page" % kind,
			(hub._panels[hub.get_node("%" + step[0])] as Control).is_visible_in_tree())
	_check("%s: and it is explained" % kind, hub.get_node("%PageTip/%Panel").visible)
	hub._panels.keys()[0].pressed.emit()
	_check("%s: a page already seen isn't suggested" % kind, not guide.visible or not guide.opens(step[0]))


## Every page has a tip that fits in the line above it, once by itself and then when asked.
func _check_pages(kind: String) -> void:
	var hub := current_scene
	var tip: PageTip = hub.get_node("%PageTip")
	var before := (hub.get_node("%Margin/Page/Body") as Control).position.y
	_game.settings.seen_pages.clear()
	for nav: Button in hub._panels:
		nav.pressed.emit()
		await _frames(2)
		var is_front: bool = nav == hub._panels.keys()[0]
		var help: Button = tip.get_node("%Help")
		_check("%s, %s is explained the first time" % [kind, nav.name], tip.get_node("%Panel").visible != is_front)
		if is_front:
			help.button_pressed = true
			await _frames(2)
		_check("%s, %s has words" % [kind, nav.name], tip.get_node("%Tip").text != "")
		_check("%s, %s fits on two lines" % [kind, nav.name], tip.get_node("%Tip").get_line_count() <= 2)
		_check("%s, %s can be read" % [kind, nav.name], tip.get_node("%Tip").get_visible_line_count() \
				== tip.get_node("%Tip").get_line_count())
		_check("%s, %s doesn't move the page" % [kind, nav.name],
				is_equal_approx((hub.get_node("%Margin/Page/Body") as Control).position.y, before))
		nav.pressed.emit()
		await _frames(1)
		_check("%s, %s isn't explained again" % [kind, nav.name], not tip.get_node("%Panel").visible)
		help.button_pressed = true
		_check("%s, %s is explained when asked" % [kind, nav.name], tip.get_node("%Panel").visible)


## A back, whose targets take the most words.
func _form() -> PlayerForm:
	var form := PlayerForm.new()
	form.position = 0
	return form


func _check_turning_off(kind: String) -> void:
	var hub := current_scene
	var settings: GameSettings = _game.settings
	settings.set_career_tips(true)
	hub._panels.keys()[0].pressed.emit()
	var guide: WeekGuide = hub._panels.values()[0].get_node("%WeekGuide")
	_check("%s: turned on again, tips start from the first" % kind, guide.visible and guide.week.steps.size() > 0)
	(guide.get_node("%Steps").get_child(-1) as Button).pressed.emit()
	await _frames(3)
	_check("%s: something still has the focus" % kind, root.gui_get_focus_owner() != null)
	hub._panels.keys()[1].pressed.emit()
	_check("%s: tips can be turned off" % kind, not guide.visible and not hub.get_node("%PageTip/%Panel").visible)
	_check("%s: and that is saved" % kind, not GameSettings.load_saved().career_tips)
	hub._panels.keys()[0].pressed.emit()
	if kind != "player":
		_check("%s: the results have their place back" % kind, hub._panels.values()[0].get_node("%ResultList").visible)
	else:
		_check("player: the news has its place back",
				hub._panels.values()[0].get_node("%NewsScroll").custom_minimum_size.y == HOME_NEWS_HEIGHT)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("FAILED: %s" % what)
