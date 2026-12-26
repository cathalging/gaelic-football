extends "res://tests/own_player_test_cli.gd"
## Checks a Player Career with several people in it: turns, matches with more than one person's
## player, joining, leaving and retiring.
## Run: godot --headless --fixed-fps 60 --path . -s tests/shared_player_career_test_cli.gd
## Exits with code 1 if any check fails. The player's own careers are left alone.

const SHARED_PARTS := 5


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	_check_seasons()
	await _check_joining()
	await _check_turns()
	await _check_together(true)
	await _check_together(false)
	_check("every part ran to the end", _finished == SHARED_PARTS)
	DirAccess.remove_absolute(SAVE)
	print("Shared player career checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _new_player(first_name: String) -> PlayerData:
	return PlayerCareerFactory.new_player(first_name, "Murphy", "Australia", "DEF", 0, LookData.new())


## Ann and Ben at the same club, and Cara at another.
func _career() -> Career:
	var career := PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster")
	PlayerCareerFactory.join(career, career.managed_club, _new_player("Ben"))
	PlayerCareerFactory.join(career, career.clubs[40], _new_player("Cara"))
	return career


## Four seasons with instant results. Ben is old, and retires while the others go on.
func _check_seasons() -> void:
	var career := _career()
	career.managers[1].player.age = 34
	var alone := PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster")
	_check("the first of them starts as they would alone",
			alone.controlled_player.pace == career.controlled_player.pace)
	var at_home := true
	var all_decide := true
	for season in 4:
		while not LeagueRules.is_season_over(career):
			for seat in career.managers.size():
				career.seat = seat
				all_decide = _answer_all(career) and all_decide
				var plan := ManagerDecision.make(PlayerDecisions.PLAN_WEEK, career.managed_club, [seat, 1, seat])
				var retired := career.player_life.has_retired
				all_decide = DecisionRules.apply(career, plan) == not retired and all_decide
				all_decide = DecisionRules.apply(career, ManagerDecision.make(DecisionRules.READY,
						career.managed_club, [1])) and all_decide
			career.seat = 0
			all_decide = all_decide and Managers.everyone_is_ready(career)
			WeekRules.finish_week(career)
			for m in career.managers:
				var clubs := career.clubs.filter(func(c: ClubData) -> bool: return m.player in c.squad)
				at_home = at_home and (clubs.is_empty() if m.life.has_retired \
						else clubs.size() == 1 and clubs[0] == m.club)
		CareerFactory.start_next_season(career)
	_check("everyone decides for their own player", all_decide)
	_check("and is always at one club, until they retire", at_home)
	var records := career.managers.map(func(m: ManagerData) -> int: return m.life.records.size())
	_check("each has a record of their own %s" % [records], records == [4, 2, 4])
	_check("Ben has retired, and has nothing left to do", career.managers[1].life.has_retired
			and career.managers[1].is_ready and not career.managers[0].is_ready)
	var trained := career.managers[0].inbox.map(func(m: InboxMessage) -> String: return m.title)
	_check("they hear different things", trained != career.managers[2].inbox.map(
			func(m: InboxMessage) -> String: return m.title))
	var text := CareerStore.to_text(career)
	_check("the career saves", CareerStore.to_text(CareerStore.from_text(text)) == text)
	_check("somebody can leave", Managers.leave(career, 2) and career.managers.size() == 2)
	_finished += 1


func _answer_all(career: Career) -> bool:
	for m: InboxMessage in career.inbox.duplicate():
		if Inbox.can_answer(m) and not career.player_life.has_retired and not DecisionRules.apply(career,
				ManagerDecision.make(DecisionRules.ANSWER, career.managed_club, [m.id, 0])):
			return false
	return true


## A friend joins from the Friends screen, and leaves again.
func _check_joining() -> void:
	await _open_hub(PlayerCareerFactory.create("Tobernash", 11, "Ann", "Kelly", "Ireland", "FWD", 0,
			LookData.new(), "Munster"))
	var career: Career = _careers.active_career
	current_scene.get_node("%PeopleButton").pressed.emit()
	_check("nobody can leave a career on their own", not current_scene.get_node("%PeoplePanel/%Remove").visible)
	current_scene.get_node("%PeoplePanel/%Join").pressed.emit()
	await _frames(4)
	var start := current_scene
	_check("a friend goes straight to making a player", start.get_node("%CreateView").visible)
	start.get_node("%Continue").pressed.emit()
	for button: Button in start.get_node("%ClubPicker/%Clubs").get_children():
		if not button.disabled:
			button.pressed.emit()
	start.get_node("%Start").pressed.emit()
	await _frames(4)
	_check("and is in the career", current_scene.name == "PlayerHub" and career.managers.size() == 2
			and career.managers[1].player in career.managers[1].club.squad and career.seat == 0)
	var people: Tree = current_scene.get_node("%PeoplePanel/%People")
	people.get_root().get_child(1).select(0)
	current_scene.get_node("%PeoplePanel")._show_picked()
	for i in 2:
		current_scene.get_node("%PeoplePanel/%Remove").pressed.emit()
	_check("they can leave again", career.managers.size() == 1)
	_finished += 1


## A week goes round everyone, and is played once all of them have finished it.
func _check_turns() -> void:
	await _open_hub(_career())
	var career: Career = _careers.active_career
	var hub := current_scene
	for person in 3:
		_check("%s is asked for" % career.controlled_player.display_name, career.seat == person
				and hub.get_node("%Handover").visible and not hub.get_node("%Margin").visible)
		hub.get_node("%Handover/%Take").pressed.emit()
		_check("and sees their own week", hub.get_node("%PlayerName").text == career.controlled_player.display_name)
		var too_big: Array[String] = []
		for button: Button in hub._panels:
			button.pressed.emit()
			await _frames(1)
			if hub.get_node("%Margin").size.y > hub.size.y or hub.get_node("%Margin").size.x > hub.size.x:
				too_big.append(button.text)
		_check("which fits the screen %s" % [too_big], too_big.is_empty())
		hub.get_node("%HomePanel/%Simulate").pressed.emit()
		await _frames(2)
	while _careers.is_closing_round():
		await process_frame
	_check("then the next week starts with the first", career.current_round == 2 and career.seat == 0
			and hub.get_node("%Handover").visible)
	_finished += 1


## Two people in the same match, on the same side or against each other, with a device each.
func _check_together(same_side: bool) -> void:
	var career := _career()
	Managers.leave(career, 2)
	var ann := career.managers[0]
	var ben := career.managers[1]
	if not same_side:
		var f := LeagueRules.club_fixture(career, ann.club, 1)
		ben.club.squad.erase(ben.player)
		ben.club = f.away if f.home == ann.club else f.home
		ben.club.squad.append(ben.player)
	for row: Array in [[ann, 11], [ben, 3]]:
		row[0].club.squad.erase(row[0].player)
		row[0].club.squad.insert(row[1], row[0].player)
	await _open_hub(career)
	var hub := current_scene
	hub.get_node("%Handover/%Take").pressed.emit()
	_check("the first can't start without the other", not hub.get_node("%HomePanel/%Play").visible
			and "Ben Murphy" in hub.get_node("%HomePanel/%Detail").text)
	hub.get_node("%HomePanel/%Simulate").pressed.emit()
	await _frames(2)
	hub.get_node("%Handover/%Take").pressed.emit()
	hub.get_node("%HomePanel/%Play").pressed.emit()
	var seats: Control = hub.get_node("%MatchSeats")
	_check("the last is asked who plays with what", seats.visible)
	_press_key(KEY_SPACE)
	_press_key(KEY_SPACE)
	await _frames(2)
	_check("one keyboard isn't enough for two", seats.visible)
	_press_button(JOY_BUTTON_A)
	await _frames(6)
	var scene := current_scene
	_check("the match starts", scene.name != "PlayerHub" and scene._slots.size() == 2)
	var a: AIPlayer = scene._slots[0].controlled
	var b: AIPlayer = scene._slots[1].controlled
	_check("each controls their own", a.data.id == ann.player.id and b.data.id == ben.player.id
			and a.is_own_player and b.is_own_player and (a.team == b.team) == same_side)
	_check("each is shown their place", scene._place_guides.size() == 2)
	for i in 600:
		await physics_frame
	_check("and keeps them", scene._slots[0].controlled == a and scene._slots[1].controlled == b)
	# One goes off: the other still plays, at normal speed.
	var squad: MatchSquad = scene._squads[b.team]
	squad.has_assistant = false
	var on: PlayerData = squad.bench.filter(func(p: PlayerData) -> bool: return p.position == "DEF")[0]
	squad.order(ManagerDecision.make(MatchSquad.SUBSTITUTE, ben.club, [ben.player.id, on.id]), 40)
	scene._award_kickout(b.team)
	await _frames(3)
	_check("with one off the other plays on", scene._slots[1].controlled == null
			and scene._slots[0].controlled == a and not scene.get_node("%WatchBar").visible)
	await _play_out(scene)
	var fixture := LeagueRules.club_fixture(career, ann.club, 1)
	_check("the match counts for both", fixture.played and fixture.report.players.filter(
			func(s: PlayerMatchStats) -> bool: return s.player_id in [ann.player.id, ben.player.id]).size() == 2)
	scene._leave()
	await _frames(4)
	while _careers.is_closing_round():
		await process_frame
	_check("and the week goes on", career.current_round == 2)
	_finished += 1


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	current_scene.get_node("%MatchSeats")._input(event)


func _press_button(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	current_scene.get_node("%MatchSeats")._input(event)
