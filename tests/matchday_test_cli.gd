extends SceneTree
## Checks a career match watched from the sideline: the choice in the career hub, speeds, the
## match menu and the report.
## Run: godot --headless --fixed-fps 60 --path . -s tests/matchday_test_cli.gd
## Exits with code 1 if any check fails. The player's own careers are left alone.

const SAVE := "user://matchday_test.json"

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
	await _check_watching()
	await _check_speed_changes_nothing()
	await _check_report()
	await _check_managing()
	_check_assistants()
	_check("every part ran to the end", _finished == 5)
	DirAccess.remove_absolute(SAVE)
	print("Matchday checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_watching() -> void:
	await _open_hub()
	current_scene.get_node("%OverviewPanel/%Watch").pressed.emit()
	await _frames(3)
	var match_scene := current_scene
	_check("Watch opens the match with nobody playing", match_scene.name == "MatchScene"
			and match_scene._slots.is_empty() and match_scene.get_node("%WatchBar").visible)
	match_scene._set_speed(4)
	var fast: float = await _clock_run(match_scene)
	match_scene._set_speed(1)
	var ratio: float = fast / await _clock_run(match_scene)
	_check("x4 runs four times as fast (%.1f)" % ratio, absf(ratio - 4.0) < 0.3)

	await _press("pause")
	_check("pause opens the menu", paused and match_scene.get_node("%MatchMenu").visible)
	var before: float = match_scene._match_time
	await _frames(20)
	_check("the match stands still", match_scene._match_time == before)
	await _press("pause")
	_check("pause again carries on", not paused and not match_scene.get_node("%MatchMenu").visible)
	var board: BreakBoard = match_scene.get_node("%BreakBoard")
	board.show_break("Half time", ["1-02", "0-05"], "", BreakBoard.details_of(match_scene._report()), "Go on", true)
	await _frames(2)
	_check("the board at half time leaves the speeds in reach", not board.get_node("%Panel").get_global_rect()
			.intersects(match_scene.get_node("%WatchBar").get_global_rect()))
	board.hide()
	await _press("pause")
	match_scene.get_node("%MatchMenu/%LeaveButton").pressed.emit()
	await _frames(2)
	_check("leaving asks first", current_scene == match_scene)
	match_scene.get_node("%MatchMenu/%LeaveButton").pressed.emit()
	await _frames(3)
	_check("then goes back to the hub", current_scene.name == "CareerHub" and not paused)
	_check("the match doesn't count", not _careers.managed_fixture().played)
	_check("the speed is back to normal", Engine.time_scale == 1.0
			and Engine.physics_ticks_per_second == 60)
	_finished += 1


## The same match for the same game time must be the same whatever the speed.
func _check_speed_changes_nothing() -> void:
	var places: Array[PackedVector2Array] = []
	for speed: int in [1, 4]:
		await _open_hub()
		_careers.watch_match()
		await process_frame
		await process_frame
		current_scene._set_speed(speed)
		var steps := 0
		while steps < 1200:
			await physics_frame
			steps += 1
		var where := PackedVector2Array()
		for p in current_scene._all_players():
			where.append(p.global_position)
		places.append(where)
	_check("a fast match plays out as a slow one", places[0] == places[1])
	_finished += 1


## Watch the last minutes of a match, and follow its report into the career.
func _check_report() -> void:
	await _open_hub()
	_careers.watch_match()
	await _frames(3)
	var match_scene := current_scene
	match_scene._half = 2
	match_scene._match_time = 600.0
	match_scene._set_speed(4)
	while not match_scene._full_time:
		await process_frame
	await _frames(300)
	var menu: Node = match_scene.get_node("%MatchMenu")
	_check("full time shows the report", menu.visible and menu.get_node("%LeaveButton").has_focus())
	var fixture: FixtureData = _careers.managed_fixture()
	var report := fixture.report
	_check("the career has the result and the report", fixture.played and report != null
			and not fixture.result.has("report"))
	for team: int in [0, 1]:
		var score: Dictionary = fixture.result["home_score" if team == 0 else "away_score"]
		_check("scorers add up to the score", report.total(team, &"goals") == score["goals"]
				and report.total(team, &"points") == score["points"])
	var scores := report.events.filter(func(e: MatchEvent) -> bool:
		return e.kind != MatchEvent.Kind.SUBSTITUTION)
	_check("a timeline of every score", scores.size() == report.scores(0) + report.scores(1))
	_check("players passed the ball", report.total(0, &"passes_completed") > 3
			and report.total(0, &"passes_completed") <= report.total(0, &"passes"))
	var career: Career = _careers.active_career
	var stats := SeasonStats.of(fixture.home.squad[14], career.season, fixture.home)
	_check("it is in the player's season", stats != null and stats.appearances == 1
			and stats.average_rating() > 0.0)
	var text := CareerStore.to_text(career)
	_check("saves and loads", CareerStore.to_text(CareerStore.from_text(text)) == text)
	menu.get_node("%LeaveButton").pressed.emit()
	await _frames(3)
	_check("Continue goes to the hub", current_scene.name == "CareerHub")
	_finished += 1


## Change the team and the tactics from the match menu of a watched match.
## The talk at half time, in the menu, and that it lasts.
func _check_talk(scene: Node, side: int, club: ClubData) -> void:
	var squad: MatchSquad = scene._squads[side]
	var menu: Node = scene.get_node("%MatchMenu")
	var talk := ManagerDecision.make(MatchSquad.HALF_TIME_TALK, club, [1])
	_check("no talk before half time", not squad.can_talk() and not squad.order(talk, 5))
	for lead in [-9, -2, 0, 2, 9]:
		for better in [-6, 0, 6]:
			var best := -9
			for i in HalfTimeTalk.TALKS.size():
				best = maxi(best, HalfTimeTalk.reaction(i, lead, better)[0])
			_check("there is a good thing to say at %d, %d" % [lead, better], best >= 1)
	squad.reach_half_time(-4, scene._squads[1 - side])
	scene._squads[1 - side].reach_half_time(4, squad)
	scene.get_node("%BreakBoard").visible = true
	await _press("pause")
	var page: Node = menu.get_node("%Talk")
	_check("at half time the menu opens at the talk", page.visible and page.is_ancestor_of(root.gui_get_focus_owner()))
	var before := squad.ability(3, 30)
	var did: int = HalfTimeTalk.reaction(1, -4, squad.half_time.y)[0]
	(page.get_node("%Talks").get_child(2) as Button).pressed.emit()
	await _frames(2)
	_check("what is said counts (%d%%)" % did, squad.talk == 1 and absf(squad.ability(3, 30) - before - did * 0.01) < 0.0001)
	_check("once, and it says how it went", not squad.order(talk, 31) and page.get_node("%Said").visible)
	var copy := MatchSquad.of(club, side, squad.players)
	copy.line_out(MatchRecorder.new())
	copy.take_data(squad.to_data())
	_check("another computer sees it", copy.talk == 1 and copy.half_time == squad.half_time)
	scene.get_node("%BreakBoard").visible = false
	await _press("pause")


func _check_managing() -> void:
	await _open_hub()
	_careers.watch_match()
	await _frames(3)
	var scene := current_scene
	var side: int = scene._managed_team
	var squad: MatchSquad = scene._squads[side]
	var roster: Array = scene._team_a if side == 0 else scene._team_b
	var club: ClubData = _careers.active_career.managed_club
	var usual := club.squad.duplicate()
	scene._play_state = scene.Play.LIVE
	await _press("pause")
	var menu: Node = scene.get_node("%MatchMenu")
	menu.get_node("%BenchButton").pressed.emit()
	var page: Node = menu.get_node("%Bench")
	var off := squad.players[10]
	var on := squad.bench[2]
	page._buttons[off.id].pressed.emit()
	page._buttons[on.id].pressed.emit()
	_check("a substitution waits for the ball to be dead", squad.waiting.size() == 1
			and roster[10].data == off)
	page._buttons[squad.players[12].id].pressed.emit()
	page._buttons[squad.players[14].id].pressed.emit()
	_check("so do two players switching", squad.waiting.size() == 2)
	_check("nobody can be in two changes", not squad.order(ManagerDecision.make(
			MatchSquad.SUBSTITUTE, club, [off.id, squad.bench[0].id]), 5))
	_check("or come on without being on the bench", not squad.order(ManagerDecision.make(
			MatchSquad.SUBSTITUTE, club, [squad.players[3].id, 999999]), 5))
	menu.get_node("%Tactics")._send(TacticsEdits.SET_FORMATION, [4])
	_check("a new formation counts at once", roster[8].brief.line == Formation.Line.HALF_FORWARD
			and Formation.name_of(club.tactics) != "All-out attack")
	await _press("pause")
	var right := squad.players[14]
	scene._award_kickout(side)
	await _frames(2)
	_check("the changes are made at the next kickout", roster[10].data == on
			and roster[10].shirt == squad.shirt_of(on) and roster[12].data == right
			and squad.waiting.is_empty() and squad.subs_left == 4)
	_check("someone who went off can't come back", not squad.order(ManagerDecision.make(
			MatchSquad.SUBSTITUTE, club, [on.id, off.id]), 5))
	var report: MatchReport = scene._report()
	var noted := report.events.any(func(e: MatchEvent) -> bool:
		return e.player_id == on.id and e.other_id == off.id)
	_check("the report has the substitution and the orders", noted and report.orders.size() == 3)
	await _check_talk(scene, side, club)
	_check("the club's own line-up is left alone", club.squad == usual)
	var text := CareerStore.to_text(_careers.active_career)
	_check("the career still saves", CareerStore.from_text(text) != null)
	scene._leave()
	await _frames(3)
	_finished += 1


## In a simulated career match both teams tire, and their assistants change the team.
func _check_assistants() -> void:
	var career := CareerFactory.create("Kerry", 7)
	var f := career.fixtures[0]
	f.home.squad[15].injury_weeks = 2
	var hurt := f.home.squad[15].id
	var result := MatchRunner.simulate(f.home, f.away, 5)
	var report: MatchReport = result["report"]
	for team: int in [0, 1]:
		var subs := report.of_team(team).size() - 15
		_check("team %d brings on substitutes (%d)" % [team, subs], subs >= 2 and subs <= 5)
		_check("fifteen are on throughout", report.total(team, &"minutes") == 15 * 60)
	var played := report.players.map(func(s: PlayerMatchStats) -> int: return s.player_id)
	_check("nobody injured comes on", hurt not in played)
	_check("the same seed gives the same match", MatchReport.same_result(result,
			MatchRunner.simulate(f.home, f.away, 5)))
	var squad := MatchSquad.of(f.home, 0, f.home.squad.slice(0, 15))
	_check("players tire", squad.energy(5, 60) < squad.energy(5, 1)
			and squad.ability(5, 60) < squad.ability(5, 1) - 0.03 and squad.ability(5, 60) > 0.8)
	var better := MatchSquad.of(f.away, 1, f.away.squad.slice(0, 15).map(_twenty_better))
	var own := squad.ability(5, 1)
	MatchSquad.even_out(squad, better)
	var gap := better._rating() * better.level - squad._rating() * squad.level
	_check("half of the difference between two teams is taken away", better.level < 1.0 and squad.level > 1.0
			and absf(gap - (better._rating() - squad._rating()) * 0.5) < 0.01)
	_check("but not from a team's own choices", squad.ability(5, 1) == own and squad.ability_in_play(5, 1) > own)
	MatchSquad.even_out(squad, squad)
	_check("and nothing from teams that are level", squad.level == 1.0)
	_finished += 1


func _twenty_better(p: PlayerData) -> PlayerData:
	var out := p.duplicate() as PlayerData
	for attribute: StringName in [&"pace", &"passing", &"shooting", &"tackling", &"stamina"]:
		out.set(attribute, p.get(attribute) + 20)
	return out


func _open_hub() -> void:
	_careers.save_path = SAVE
	_careers._set_career(CareerFactory.create("Kerry", 7))
	_game.career_mode = _game.CareerMode.MANAGER
	_game.open_career_hub()
	await _frames(3)


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)
		await _frames(2)


## How far the clock runs in 60 frames of open play. It stands still for frees and kickouts.
func _clock_run(match_scene: Node) -> float:
	var total := 0.0
	var counted := 0
	while counted < 60:
		var before: float = match_scene._match_time
		var was_live: bool = match_scene._play_state == 0
		await _frames(1)
		if was_live and match_scene._play_state == 0:
			total += match_scene._match_time - before
			counted += 1
	return total


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
