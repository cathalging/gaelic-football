extends SceneTree
## Checks the styles of the teams the computer runs (TeamStyle, ClubStyles): who gets which, that a person's team never
## has one, and that a match looks like it.
## Run: godot --headless --fixed-fps 60 --path . -s tests/team_style_test_cli.gd
## Exits with code 1 if any check fails.

const Kind := TeamStyle.Kind
const MATCHES := 6   # one match says little: hand passes vary by a fifth

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_styles()
	_check_clubs()
	_check_careers()
	_check_squads()
	_check_long_ball()
	_check_simulated()
	await _check_played()
	print("Team style checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_styles() -> void:
	var usual := TacticsData.new()
	for kind: int in range(1, Kind.size()):
		var style := TeamStyle.STYLES[kind]
		var t := TacticsData.new()
		TeamStyle.give(t, kind)
		_check("%s has words and instructions of its own" % style["name"], style["does"] != "" and style["advice"] != ""
				and style["choices"].size() > 1 and style["choices"].keys().all(func(choice: int) -> bool:
					return TacticsChoices.current(t, choice) == style["choices"][choice]))
		_check("… with habits that exist", style["habits"].keys().all(func(field: String) -> bool:
			return usual.get(field) != null and t.get(field) == usual.get(field)))
		_check("… and the words say so", Mail.style_of(t).begins_with(style["name"]) and TacticsChoices.describe(t).begins_with(style["name"]))
	var changed := TacticsData.new()
	TeamStyle.give(changed, Kind.RUNNING)
	TeamStyle.give(changed, Kind.NONE)
	_check("taking a style away leaves the usual way", changed.duties.is_empty() and changed.runner_count == usual.runner_count
			and TeamStyle.name_of(changed) == "")
	TeamStyle.give(changed, Kind.PATIENT)
	TacticsEdits.apply(changed, TacticsEdits.SET_CHOICE, [0, 2] as Array[int])
	_check("changing tactics by hand ends the style", changed.style == Kind.NONE)


func _check_clubs() -> void:
	for world: String in [Career.COUNTY, Career.PRO]:
		var seen: Dictionary[int, Dictionary] = {}
		for club in CareerFactory.clubs_of(world):
			ClubStyles.give(club)
			if not seen.has(club.division):
				seen[club.division] = {}
			seen[club.division][club.tactics.style] = true
		_check("every league has at least five styles (%s)" % world,
				seen.values().all(func(kinds: Dictionary) -> bool: return kinds.size() >= 5))
	_check("every county is in the list", CountyWorld.COUNTIES.all(func(row: Array) -> bool: return ClubStyles.COUNTIES.has(row[0])))
	var club := CareerFactory.clubs_of(Career.PRO)[0]
	var before := ClubStyles.of(club)
	club.manager_terms = 1
	_check("a new manager brings another", ClubStyles.of(club) != before)


func _check_careers() -> void:
	var career := CareerFactory.create("Sligo", 5)
	_check("a manager starts with none, and everybody else has one", career.managed_club.tactics.style == Kind.NONE
			and career.clubs.all(func(c: ClubData) -> bool: return c == career.managed_club or c.tactics.style == ClubStyles.of(c)))
	_check("so do the clubs in the county", career.county_clubs.all(func(c: ClubData) -> bool: return c.tactics.style != Kind.NONE))
	for club in career.clubs:
		club.tactics.style = Kind.NONE
	TacticsChoices.apply(career.managed_club.tactics, 0, 2)
	CareerUpgrade.upgrade(career, 13)
	_check("an older career gets them, but not the manager's team", career.managed_club.tactics.style == Kind.NONE
			and TacticsChoices.current(career.managed_club.tactics, 0) == 2
			and career.clubs.filter(func(c: ClubData) -> bool: return c.tactics.style == Kind.NONE).size() == 1)
	var left := career.managed_club
	JobRules.leave_club(career.managers[0])
	_check("a team its manager has left gets one", left.tactics.style == ClubStyles.of(left))
	var player := PlayerCareerFactory.create("Dunlarkin", 5, "A", "B", "Ireland", "FWD", 0, LookData.new())
	_check("in a Player Career every team has one", (player.clubs + player.series_teams).all(func(c: ClubData) -> bool:
		return c.tactics.style != Kind.NONE))


func _check_squads() -> void:
	var club := _club(1, Kind.PATIENT)
	var squad := MatchSquad.of(club, 0, club.squad)
	_check("habits are only for a team the computer runs", squad.tactics_now().hold_ball == 0.0)
	squad.reacts = true
	_check("… and it has them from the start", squad.tactics_now().hold_ball > 0.0)
	_check("its own tactics are left alone", squad.tactics.hold_ball == 0.0 and club.tactics.hold_ball == 0.0)
	squad.read_score(-4, 58)
	_check("nobody keeps the ball when they need a goal", squad.tactics_now().hold_ball == 0.0)


func _check_long_ball() -> void:
	var club := _club(1, Kind.LONG_BALL)
	club.squad[14].look.build = LookData.Build.STOCKY
	club.squad[14].look.height = 1.0 + HighBall.HEIGHT_RANGE
	var squad := MatchSquad.of(club, 0, club.squad)
	squad.reacts = true
	_check("the biggest inside forward is the target", squad.tactics_now().target_man == 15)
	squad.away[club.squad[14]] = MatchSquad.NEVER
	_check("… until sent off, and then it is somebody else", squad.tactics_now().target_man not in [0, 15])
	var target := Vector2(560, 0)
	var from := Vector2(150, 0)
	var on := func(enemies: Array, room := INF) -> bool: return LongBall.is_on(from, target, Vector2.RIGHT, room, enemies)
	_check("a long ball is on with one marker", on.call([target + Vector2(60, 0)]))
	_check("… not with two", not on.call([target + Vector2(60, 0), target + Vector2(0, 70)]))
	_check("… nor with no time to kick it", not on.call([], LongBall.ROOM - 1.0))


## Two teams at opposite ends, in matches by MatchRunner.
func _check_simulated() -> void:
	var by_hand := [0, 0]
	var by_foot := [0, 0]
	for i in MATCHES:
		var runner := MatchRunner.new()
		runner.begin(_club(1, Kind.PATIENT), _club(2, Kind.LONG_BALL), 30 + i, MatchEnding.Rule.DRAW, [true, true] as Array[bool])
		while not runner.step(1000):
			pass
		var report: MatchReport = runner.result()["report"]
		for team in 2:
			by_hand[team] += report.teams[team].hand_passes
			by_foot[team] += report.teams[team].kick_passes
	print("  hand and kick passes a match: patient %d and %d, long ball %d and %d" % [by_hand[0] / MATCHES, by_foot[0] / MATCHES,
			by_hand[1] / MATCHES, by_foot[1] / MATCHES])
	_check("a patient team passes by hand far more", by_hand[0] > by_hand[1] * 1.4)
	_check("a long ball team kicks a bigger share", float(by_foot[1]) / (by_foot[1] + by_hand[1]) > float(by_foot[0]) / (by_foot[0] + by_hand[0]) * 1.4)


## In the played match, for as long as it takes one of them to drop a ball in on the target man.
func _check_played() -> void:
	var game := root.get_node("GameManager")
	var config := MatchConfig.new()
	config.home_club = _club(1, Kind.LONG_BALL)
	config.away_club = _club(2, Kind.PATIENT)
	game.match_config = config
	var match_scene: Node = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(match_scene)
	await physics_frame
	var ball: Ball = match_scene.get_node("Ball")
	_check("the played match has their habits", match_scene._tactics_a.long_ball > 0.0 and match_scene._tactics_b.hold_ball > 0.0)
	var seen := [false]
	var target: int = match_scene._tactics_a.target_man
	ball.released.connect(func(by: Node2D, _kind: StringName, _dir: Vector2) -> void:
		var spot := ball.global_position
		_note.call_deferred(ball, by, spot, target, seen))
	for i in 60 * 240:
		if seen[0]:
			break
		await physics_frame
	_check("a long ball goes to the target man", seen[0])
	match_scene.queue_free()


func _note(ball: Ball, by: Node2D, from: Vector2, target: int, seen: Array) -> void:
	var to := ball.intended_receiver as AIPlayer
	if by != null and (by as AIPlayer).team == 0 and to != null and to.jersey == target \
			and from.distance_to(to.global_position) > LongBall.SHORTEST:
		seen[0] = true


func _club(id: int, kind: Kind) -> ClubData:
	var club := Appearance.exhibition_club(id)
	club.id = id
	for i in club.squad.size():
		club.squad[i].id = id * 100 + i
	club.tactics = TacticsData.new()
	TeamStyle.give(club.tactics, kind)
	return club


func _check(what: String, passed: bool) -> void:
	print("  %s  %s" % ["ok  " if passed else "FAIL", what])
	_failures += int(not passed)
