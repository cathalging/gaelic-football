extends SceneTree
## Checks a match in a Player Career, where the person plays as one player: the AI passes to them
## and leaves the rest of the team alone, they can start on the bench, come on and be taken off.
## Run: godot --headless --fixed-fps 60 --path . -s tests/own_player_test_cli.gd
## Exits with code 1 if any check fails. The player's own careers are left alone.

const SAVE := "user://own_player_test.json"
const PARTS := 9

var _position := "FWD"   # of the player in _open_match(), and their kind
var _kind := 0
var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	await _check_screens()
	await _check_playing()
	await _check_calling()
	await _check_taken_off()
	await _check_bench()
	await _check_left_out()
	await _check_open()
	await _check_world_series()
	await _check_end()
	_check("every part ran to the end", _finished == PARTS)
	DirAccess.remove_absolute(SAVE)
	print("Own player checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## From the main menu to a week in the life of a new player, by pressing what is on the screen.
func _check_screens() -> void:
	_game.start_player_career()
	await _frames(3)
	var start := current_scene
	_check("the entry opens the player careers", start.name == "PlayerStart"
			and start.get_node("%SavesView").visible)
	start.get_node("%NewPlayer").pressed.emit()
	start.get_node("%FirstName").text = "Mary Kate"
	start.get_node("%Surname").text = "Ó Sé"
	start.get_node("%Continue").pressed.emit()
	var picker: Node = start.get_node("%ClubPicker")
	_check("some clubs are in reach", picker.get_node("%Clubs").get_children().any(
			func(b: Button) -> bool: return not b.disabled))
	for button: Button in picker.get_node("%Clubs").get_children():
		if not button.disabled:
			button.pressed.emit()
	start.get_node("%Start").pressed.emit()
	await _frames(3)
	var hub := current_scene
	var career: Career = _careers.active_career
	var me := career.controlled_player
	_check("the career starts", hub.name == "PlayerHub" and me.display_name == "Mary-Kate Ó-Sé")
	_check("it is listed with the players only", _careers.saves(true).any(func(s: SaveSummary) -> bool:
		return s.path == _careers.save_path and s.player == me.display_name)
			and not _careers.saves().any(func(s: SaveSummary) -> bool: return s.path == _careers.save_path))
	hub.get_node("%WeekPanel/%Focus").get_child(3).pressed.emit()
	hub.get_node("%WeekPanel/%FreeTime").get_child(1).pressed.emit()
	_check("a week is planned", career.player_life.focus == 3 and career.player_life.free_time == 1
			and career.player_life.effort == 1)
	hub.get_node("%WeekPanel")._helper_rows[1].get_child(1).pressed.emit()
	_check("and a physio taken on", career.player_life.helpers == ([0, 1, 0] as Array[int]))
	career.player_life.savings += 20_000
	hub.get_node("%LifePanel")._buttons[0].pressed.emit()
	_check("money buys a car", career.player_life.owned == ([0] as Array[int])
			and hub.get_node("%LifePanel")._buttons[0].disabled)
	_check("there is a friend at the club", hub.get_node("%LifePanel/%FriendLook").visible)
	hub.get_node("%MePanel/%Games").pressed.emit()
	_check("the manager answers a request", hub.get_node("%InboxPanel").visible
			and hub.get_node("%MePanel/%Games").disabled)
	var line_up := career.managed_club.squad.duplicate()
	hub.get_node("%TeamPanel")._buttons[3].pressed.emit()
	hub.get_node("%TeamPanel")._buttons[20].pressed.emit()
	_check("the team can only be looked at", career.managed_club.squad == line_up)
	var target: Node = hub.get_node("%HomePanel/%Target")
	_check("the manager wants something from anyone in the squad", target.visible == PlayerLife.is_in_squad(career))
	if target.visible:
		hub.get_node("%HomePanel/%Aim").get_child(2).pressed.emit()
		_check("and they can aim higher", career.player_life.aim == 2
				and hub.get_node("%HomePanel/%Asked").text.contains(MatchTargets.text(
				MatchTargets.kind(career), MatchTargets.amount(career, MatchTargets.Level.BOLD)).to_lower()))
	await _check_session(career)
	hub = current_scene
	hub.get_node("%HomePanel/%Simulate").pressed.emit()
	_check("a simulated week shows its progress", hub.get_node("%Working").visible)
	while _careers.is_closing_round():
		await process_frame
	_check("then goes on to the next", career.current_round == 2 and hub.get_node("%HomePanel").visible
			and not hub.get_node("%Working").visible)
	hub.get_node("%HomeButton").pressed.emit()
	await _frames(3)
	_check("the way out is on the screen", hub.get_node("%MenuButton").get_global_rect().end.y <= hub.size.y)
	_check("a week can be skipped only without a match", not hub.get_node("%HomePanel/%Skip").visible)
	hub.get_node("%MenuButton").pressed.emit()
	await _frames(3)
	_check("the save can be opened again", _careers.load_career(_careers.save_path)
			and _careers.active_career.current_round == 2)
	career = _careers.active_career
	_game.career_mode = _game.CareerMode.PLAYER
	_game.open_career_hub()
	await _frames(3)
	hub = current_scene
	var too_big: Array[String] = []
	while not LeagueRules.is_season_over(career):
		for button: Button in hub._panels:
			button.pressed.emit()
			await _frames(1)
			var page: Vector2 = hub.get_node("%Margin").get_combined_minimum_size()
			if page.x > hub.size.x or page.y > hub.size.y:
				too_big.append("%s in week %d %s" % [button.text, career.current_round, page])
		if _careers.managed_fixture() != null or career.current_round < LeagueRules.league_rounds(career):
			WeekRules.finish_week(career)
			hub._refresh()
			continue
		for m in career.inbox:
			if Inbox.can_answer(m):
				Inbox.answer(career, m.id, 0)
		hub._refresh()
		var week := career.current_round
		hub.get_node("%HomePanel/%Skip").pressed.emit()
		if career.current_round == week:
			_check("weeks without a match can be skipped", false)
			break
	_check("every screen fits all season %s" % ", ".join(too_big), too_big.is_empty())
	_careers.delete_save(_careers.save_path)
	_finished += 1


## For some minutes of only calling for the ball, their player is the only one they control, finds
## their own place and sees some of the ball.
func _check_playing() -> void:
	var scene := await _open_match(8)
	var own := _own(scene)
	var seat: PlayerInput = scene._slots[0]
	_check("they control their own player", own != null and seat.controlled == own
			and own.is_human_controlled and own.is_own_player)
	_check("the manager isn't them", scene._managed_team == -1)
	_check("no speed controls while they are on", not scene.get_node("%WatchBar").visible)
	var gets := [0]
	var team_gets := [0]
	scene._ball.gathered.connect(func(by: Node2D) -> void:
		if by == own:
			gets[0] += 1
		elif (by as AIPlayer).team == own.team:
			team_gets[0] += 1)
	var only_own := true
	var held := 0.0
	for i in 60 * 240:   # any shorter and it is down to luck
		await physics_frame
		only_own = only_own and seat.controlled == own and scene._all_players().filter(
				func(p: AIPlayer) -> bool: return p.is_human_controlled).size() == 1
		held = held + 1.0 / 60.0 if own.is_carrying else 0.0
		if held > 0.5 or (scene._sp_taker == own and scene._play_state == scene.Play.SET_PIECE):
			await _tap("pass")
			held = 0.0
		elif i % 240 == 0 and not own.is_carrying:
			await _tap("pass")
	_check("they never control anyone else", only_own)
	_check("the ball comes to them (%d of the team's %d)" % [gets[0], gets[0] + team_gets[0]],
			gets[0] >= 2)
	_check("they got through play (%d min)" % int(scene._match_time / 60.0), scene._match_time > 60.0)
	_finished += 1


## Calling for the ball brings it, and says so.
func _check_calling() -> void:
	var scene := await _open_match(11)
	var own := _own(scene)
	scene._play_state = scene.Play.LIVE
	var came := 0
	for attempt in 6:
		scene._reset_to_centre()
		scene._play_state = scene.Play.LIVE
		await _frames(2)
		var mate: AIPlayer = (scene._team_a if own.team == 0 else scene._team_b)[5]
		mate.global_position = Vector2.ZERO
		own.global_position = mate.global_position + Vector2(130.0 * own._attack_dir.x, 60.0)
		for p: AIPlayer in scene._all_players():
			if p.team != own.team:
				p.global_position.y = -330.0
		scene._give_ball_to(mate, mate.global_position)
		scene._play_state = scene.Play.LIVE
		await _frames(2)
		await _tap("pass")
		if attempt == 0:
			_check("the call is on", own.calling > 0.0)
			_check("the line of controls says that they can call for it",
					"call for the ball" in ControlGuide.AT[scene._moment_of(own)][0])
			mate.is_carrying = false
			_check("and not that they can change player", ControlGuide.AT[scene._moment_of(own)].all(
					func(words: String) -> bool: return "{switch_player}" not in words))
			mate.is_carrying = true
		for i in 180:
			await physics_frame
			if own.is_carrying:
				came += 1
				break
	_check("a call brings the ball (%d of 6)" % came, came >= 4)
	_finished += 1


## Taken off, they watch, and the match can be speeded up.
func _check_taken_off() -> void:
	var scene := await _open_match(11)
	var own := _own(scene)
	var squad: MatchSquad = scene._squads[own.team]
	var id := own.data.id
	var on: PlayerData = squad.bench.filter(func(p: PlayerData) -> bool:
		return p.position == own.data.position)[0]
	squad.has_assistant = false
	_check("the change is taken", squad.order(ManagerDecision.make(MatchSquad.SUBSTITUTE,
			_careers.active_career.managed_club, [id, on.id]), 40))
	scene._award_kickout(own.team)
	await _frames(3)
	_check("they are off", scene._slots[0].controlled == null and own.data == on)
	_check("the AI has the place", not own.is_human_controlled and not own.is_own_player
			and own.input == null)
	_check("speed controls appear", scene.get_node("%WatchBar").visible)
	scene._set_speed(4)
	await _play_out(scene)
	var fixture: FixtureData = _careers.managed_fixture()
	_check("the match counts", fixture.played)
	var stats := fixture.report.players.filter(func(s: PlayerMatchStats) -> bool: return s.player_id == id)
	_check("their part of the match is in the report", stats.size() == 1 and stats[0].minutes < 60)
	_check("the career saves", CareerStore.from_text(CareerStore.to_text(_careers.active_career)) != null)
	_check("speed goes back to normal on leaving", await _leaves(scene))
	_finished += 1


## On the bench they watch, and take over their player on coming on.
func _check_bench() -> void:
	var scene := await _open_match(17)
	_check("on the bench they control nobody", scene._slots[0].controlled == null)
	_check("and have the speed controls", scene.get_node("%WatchBar").visible)
	scene._set_speed(4)
	await _frames(120)
	_check("nor anybody later", scene._slots[0].controlled == null)
	var team: int = scene._slots[0].team
	var squad: MatchSquad = scene._squads[team]
	var id: int = scene._slots[0].player_id
	var me: PlayerData = squad.bench.filter(func(p: PlayerData) -> bool: return p.id == id)[0]
	var off: PlayerData = squad.players[11]
	_check("the change is taken", squad.order(ManagerDecision.make(MatchSquad.SUBSTITUTE,
			_careers.active_career.managed_club, [off.id, me.id]), 40))
	scene._award_kickout(team)
	await _frames(3)
	var own := _own(scene)
	_check("coming on, they take over", own != null and own.data == me and own.is_own_player)
	_check("at normal speed", Engine.time_scale == 1.0 and not scene.get_node("%WatchBar").visible)
	scene._leave()
	await _frames(3)
	_finished += 1


## Not even in the squad: the match can still be watched to the end.
func _check_left_out() -> void:
	var scene := await _open_match(-1)
	_check("left out, they control nobody", scene._slots[0].controlled == null
			and scene.get_node("%WatchBar").visible)
	scene._set_speed(4)
	await _play_out(scene)
	_check("the match counts", _careers.managed_fixture().played)
	_finished += 1


## The white arrow is honest: near and unmarked they can be found, and far away or behind the ball
## they can't. Having given the ball, they only get it straight back by running on ahead.
func _check_open() -> void:
	var scene := await _open_match(11)
	var own := _own(scene)
	var mate: AIPlayer = (scene._team_a if own.team == 0 else scene._team_b)[5]
	var forward := Vector2(own._attack_dir.x, 0.0)
	var found: Array[bool] = []
	for offset: Vector2 in [forward * 150.0, forward * 700.0, -forward * 150.0]:
		scene._reset_to_centre()
		scene._play_state = scene.Play.LIVE
		mate.global_position = Vector2.ZERO
		own.global_position = offset + Vector2(0.0, 40.0)
		for p: AIPlayer in scene._all_players():
			if p.team != own.team:
				p.global_position.y = -330.0
		scene._give_ball_to(mate, mate.global_position)
		scene._play_state = scene.Play.LIVE
		await _frames(3)
		found.append(own.is_open)
	_check("open when near and ahead, not far away or behind %s" % [found], found == ([true, false, false] as Array[bool]))
	own.global_position = Vector2(20.0 * forward.x, 0.0)
	own._gave_it = AIPlayer.GAVE_IT_TIME
	_check("no giving it straight back to somebody standing still", not mate._can_find(own))
	_check("their place is shown while the ball is in play", own.place_to_be().is_finite())
	scene._leave()
	await _frames(3)
	_finished += 1


## Called up, they play for their province, and the match counts for the World Series.
func _check_world_series() -> void:
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0,
			LookData.new(), "Munster")
	var me := career.controlled_player
	for attribute in PlayerFactory.ATTRIBUTES:
		me.set(attribute, 90)
	while SeriesRules.week(career) == 0:
		if PlayerDeals.must_choose(career):
			break
		WeekRules.finish_week(career)
	me.injury_weeks = 0
	if me not in SeriesRules.team_named(career, "Munster").squad:
		var squad := SeriesRules.team_named(career, "Munster").squad
		squad[squad.find_custom(func(p: PlayerData) -> bool: return p.position == "FWD")] = me
	SquadRules.pick_best(SeriesRules.team_named(career, "Munster"))
	await _open_hub(career)
	var home := current_scene.get_node("%HomePanel")
	_check("the next match is Munster's", "Munster" in home.get_node("%Match").text
			and SeriesRules.NAME in home.get_node("%TableHeading").text and home.get_node("%Play").visible)
	home.get_node("%Play").pressed.emit()
	await _frames(4)
	var scene := current_scene
	var own := _own(scene)
	_check("they play for Munster", own != null and own.data.id == me.id
			and [_careers.managed_fixture().home, _careers.managed_fixture().away][own.team].club_name == "Munster")
	scene._set_speed(1)
	await _play_out(scene)
	var fixture: FixtureData = _careers.managed_fixture()
	_check("the match counts", fixture.played and fixture.cup == SeriesRules.NAME)
	scene._leave()
	await _frames(3)
	while _careers.is_closing_round():
		await process_frame
	_check("as a cap, and the report is kept", PlayerLife.caps(career) == 1 and fixture.report != null)
	SeriesRules.team_named(career, "Munster").squad.erase(me)
	await _open_hub(career)
	home = current_scene.get_node("%HomePanel")
	_check("without them there is nothing to play", not home.get_node("%Play").visible
			and home.get_node("%Simulate").visible and "Munster" in home.get_node("%Match").text)
	_finished += 1


## The screens at the end of a long career fit, and its totals add up.
func _check_end() -> void:
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Australia", "FWD", 0, LookData.new())
	career.controlled_player.age = PlayerLife.LAST_AGE
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	var last: PlayerCareerRecord = career.player_life.records[0]
	for i in 17:
		var record: PlayerCareerRecord = last.duplicate()
		record.season = career.season - i - 1
		record.appearances = 20
		record.caps = 3
		career.player_life.records.push_front(record)
	await _open_hub(career)
	var hub := current_scene
	_check("all seasons are in the totals", PlayerLife.totals(career).appearances == 17 * 20 + last.appearances
			and PlayerLife.caps(career) == 17 * 3 + last.caps)
	for button: Button in [hub.get_node("%HomeButton"), hub.get_node("%HistoryButton")]:
		button.pressed.emit()
		await _frames(2)
		_check("%s fits at the end" % button.text, hub.get_node("Margin").size.y <= hub.size.y)
	_finished += 1


func _open_hub(career: Career) -> void:
	_careers.save_path = SAVE
	_careers._set_career(career)
	_game.career_mode = _game.CareerMode.PLAYER
	_game.open_career_hub()
	await _frames(4)


func _leaves(scene: Node) -> bool:
	scene._leave()
	await _frames(3)
	return Engine.time_scale == 1.0 and not paused


func _play_out(scene: Node) -> void:
	scene._half = 2
	scene._match_time = 1700.0
	var limit := 60 * 240
	while not scene._full_time and limit > 0:
		await process_frame
		limit -= 1
	await _frames(300)


## The first match of a new Player Career, with the player at `place` in the squad, or injured for -1.
## The week's training session, from the front page and back.
func _check_session(career: Career) -> void:
	current_scene.get_node("%HomePanel/%Practise").pressed.emit()
	await _frames(4)
	var ground := current_scene
	_check("a session opens on its one drill", ground.name == "TrainingGround" and ground.drills.size() == 1)
	ground.get_node("%TrainingMenu").leave_requested.emit()
	await _frames(4)
	_check("leaving before it starts costs nothing", current_scene.name == "PlayerHub"
			and not PlayerSession.has_trained(career))
	current_scene.get_node("%HomePanel/%Practise").pressed.emit()
	await _frames(4)
	ground = current_scene
	ground.get_node("%TrainingMenu").chosen.emit(0)
	_check("they train as themselves", ground.trainee.data == career.controlled_player and not paused)
	_check("and have the badge that is theirs, or none",
			ground.trainee.style in [PlayerStyle.of(career.controlled_player), PlayerStyle.Kind.NONE])
	for i in PlayerSession.TRIES:
		while not ground._is_trying:
			await physics_frame
		if i % 2 == 0:
			ground.succeed("Good")
		else:
			ground.fail("Bad")
	while current_scene == ground:
		await process_frame
	await _frames(4)
	_check("the session counts", current_scene.name == "PlayerHub" and career.player_life.session_score == 5
			and current_scene.get_node("%HomePanel/%Practise").disabled)


func _open_match(place: int) -> Node:
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", PlayerFactory.NAMES.keys()[0],
			_position, _kind, LookData.new())
	var me := career.controlled_player
	var squad := career.managed_club.squad
	squad.erase(me)
	if place == -1:
		me.injury_weeks = 3
		squad.append(me)
	else:
		squad.insert(place, me)
	for club in career.clubs:   # what is checked shouldn't hang on the tactics the seed gives them
		club.tactics = TacticsData.new()
	_careers.save_path = SAVE
	_careers._set_career(career)
	_game.career_mode = _game.CareerMode.PLAYER
	var seat := MatchPlayerSlot.new()
	seat.is_keyboard = true
	_careers.play_match(seat)
	await _frames(4)
	return current_scene


func _own(scene: Node) -> AIPlayer:
	return scene._slots[0].controlled as AIPlayer


func _tap(action: String) -> void:
	var seat: PlayerInput = current_scene._slots[0]
	seat._pressed[action] = true
	await physics_frame
	await physics_frame
	seat._pressed[action] = false
	await physics_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
