extends SceneTree
## Checks that a player who has retired can go into management in the same world, from the front page, and
## play a season there. Run: godot --headless --fixed-fps 60 --path . -s tests/second_career_test_cli.gd
## Exits with code 1 if any check fails. The person's own careers are left alone.

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var careers := root.get_node("CareerManager")
	var game := root.get_node("GameManager")
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0, LookData.new(), "Ulster")
	var me := career.controlled_player
	me.age = 31
	me.trust = 80
	career.player_life.fame = 70
	career.managed_club.captain = me.id
	while not LeagueRules.is_season_over(career):
		for m: InboxMessage in career.inbox.duplicate():
			if Inbox.can_answer(m):
				Inbox.answer(career, m.id, m.choices.size() - 1)
		WeekRules.finish_week(career)
	career.player_life.known_as = Persona.Kind.HEART
	_check("nobody asks while they still play", SecondCareer.clubs(career).is_empty())
	var path: String = careers._free_path()
	careers.save_path = path
	careers._set_career(career)
	game.career_mode = game.CareerMode.PLAYER
	game.open_career_hub()
	await _frames(4)
	current_scene._on_retire_requested()
	await _frames(2)
	var offers := SecondCareer.clubs(career)
	var home: Node = current_scene.get_node("%HomePanel")
	_check("then clubs do, on the front page", offers.size() == 3 and home.get_node("%Clubs").get_child_count() == 3
			and home.get_node("%Jobs").visible)
	_check("which fits", current_scene.get_node("Margin").size.y <= current_scene.size.y)
	_check("a controller starts there", root.gui_get_focus_owner() == home.get_node("%Clubs").get_child(0))
	var names := career.clubs.map(func(c: ClubData) -> String: return c.club_name)
	(home.get_node("%Clubs").get_child(0) as Button).pressed.emit()
	await _frames(4)
	var now: Career = careers.active_career
	var manager := now.managers[0]
	_check("the manager's hub opens", current_scene.name == "CareerHub" and not now.is_player_career())
	_check("at that club, a season on", now.managed_club.club_name == offers[0].club_name and now.season == career.season + 1
			and now.current_round == 1 and now.clubs.map(func(c: ClubData) -> String: return c.club_name) == names)
	_check("as themselves (%s, %s, %s)" % [manager.manager_name, manager.profile.home, manager.profile.skills],
			manager.manager_name == "Test Person" and manager.profile.home in CountyWorld.PROVINCES["Ulster"]
			and manager.profile.skills[Bainisteoir.Skill.MOTIVATION] > 3)
	_check("who doesn't play any more", now.clubs.all(func(c: ClubData) -> bool:
		return c.squad.all(func(p: PlayerData) -> bool: return p.id != me.id)) and now.managed_club.captain == 0)
	_check("in a save of its own", careers.save_path != path and FileAccess.file_exists(path)
			and CareerStore.summary(path).player == "Test Person" and CareerStore.summary(careers.save_path).player == "")
	await _look()
	while not LeagueRules.is_season_over(now):
		for m: InboxMessage in now.inbox.duplicate():
			if Inbox.can_answer(m):
				Inbox.answer(now, m.id, 0)
		if now.is_sacked:
			break
		WeekRules.finish_week(now)
	CareerFactory.start_next_season(now)
	var text := CareerStore.to_text(now)
	_check("a season can be played, and saved", now.season == career.season + 2 and CareerStore.to_text(CareerStore.from_text(text)) == text)
	for file: String in [path, careers.save_path]:
		careers.delete_save(file)
	print("Second career checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Every page of the hub opens.
func _look() -> void:
	for button: Button in current_scene._panels:
		if button.visible:
			button.pressed.emit()
			await _frames(2)
	_check("every page opens", current_scene.get_node("Margin").size.y <= current_scene.size.y)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
