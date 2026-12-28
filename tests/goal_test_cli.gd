extends SceneTree
## Checks the goals, scoring, landing preview and keeper in the played match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/goal_test_cli.gd
## Exits with code 1 if any check fails.

const LIVE := 0
const TICK := 1.0 / 60.0
const AWAY := Vector2(-200.0, 300.0)   # out of the way of every shot

var _match: Node = null
var _ball: Ball = null
var _failures := 0
var _shown_two := false    # the ring in flight said it was worth two
var _shown_wide := false   # the ring turned red during the last _outcome()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("GameManager").match_config = MatchConfig.single_player()
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_ball = _match._ball
	_check_drawing_order()
	await _check_walls()
	await _check_scoring()
	await _check_other_balls()
	await _check_two_points()
	await _check_keeper()
	await _check_closed_down()
	_check_goals_in_a_match()
	print("Goal checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Computer teams go for goal often enough. Four or five a match is usual, and a change to passing or
## tackling once left hardly any without a check failing.
func _check_goals_in_a_match() -> void:
	var goals := 0
	for number in 4:
		var result := MatchRunner.simulate(ClubData.new(), ClubData.new(), 1 + number)
		goals += result["home_score"]["goals"] + result["away_score"]["goals"]
	_check("computer teams score goals (%d in 4 matches)" % goals, goals >= 8 and goals <= 40)


## The goals are depth-sorted with everything that moves, and a ball changes sides of a post
## exactly where the score does.
func _check_drawing_order() -> void:
	var goals: Node2D = _match.get_node("Goals")
	var moving: Array = _match._all_players() + [_ball, _match._official]
	_check("goals, players, referee and ball share one depth order", _match.y_sort_enabled
			and goals.y_sort_enabled and goals.z_index == 0
			and moving.all(func(n: Node2D) -> bool: return n.get_parent() == _match and n.z_index == 0))
	var depths := goals.get_children().map(func(part: Node2D) -> float: return part.global_position.y)
	_check("near post sorts at the edge of a score", is_equal_approx(depths.max(), GoalArt.POST_DEPTH)
			and Referee.between_posts(depths.max() - 0.01) and not Referee.between_posts(depths.max() + 0.01))
	_check("far post too", is_equal_approx(depths.min(), -GoalArt.POST_DEPTH))


## Nobody gets into a goal, from any side.
func _check_walls() -> void:
	var line := PitchGeometry.HALF_LENGTH
	for from: Vector2 in [Vector2(line - 40.0, 0.0), Vector2(line - 40.0, 50.0),
			Vector2(line + 14.0, 110.0), Vector2(line + 14.0, -110.0), Vector2(line + 80.0, 10.0)]:
		for end_sign: float in [1.0, -1.0]:
			var start := from * Vector2(end_sign, 1.0)
			var carries := from.x < line
			var player: AIPlayer = _match._team_a[13]
			_stage(player, start)
			if not carries:
				player._drop_carry()
				_ball.global_position = Vector2.ZERO
			var entered := false
			for i in 60:
				_clear(player)
				player.steps_taken = 0.0
				player.velocity = (Vector2(end_sign * (line + 14.0), 0.0) - player.global_position).normalized() * 300.0
				player._slide()
				entered = entered or _is_in_goal(player.global_position)
				await physics_frame
				entered = entered or _is_in_goal(player.global_position)
			_check("can't run into the goal from %s" % start, not entered)


## Shots at every part of the goal's frame, compared with the geometry and the preview.
func _check_scoring() -> void:
	var wrong := 0
	var disagreed := 0
	var misled := 0
	var shots := 0
	var outside := Referee.SCORE_MARGIN + PitchGeometry.GOAL_HW
	for team in 2:
		for distance: float in [12.0, 60.0, 150.0, 300.0]:
			for degrees: float in [-60.0, 0.0, 60.0]:
				for y: float in [-outside - 2.0, -outside + 2.0, -40.0, 0.0, 40.0, outside - 2.0, outside + 2.0]:
					for z: float in [4.0, PitchGeometry.CROSSBAR_HEIGHT - 2.0, PitchGeometry.CROSSBAR_HEIGHT + 2.0, 80.0]:
						var goal_x := Referee.attack_goal_x(team)
						var spot := Vector2(goal_x, 0.0) \
								+ Vector2(-signf(goal_x), 0.0).rotated(deg_to_rad(degrees)) * distance
						var expected := KickForecast.WIDE
						if absf(y) < outside:
							expected = KickForecast.GOAL if z < PitchGeometry.CROSSBAR_HEIGHT else KickForecast.POINT
						var player: AIPlayer = (_match._team_a if team == 0 else _match._team_b)[13]
						_stage(player, spot)
						_aim(player, Vector2(goal_x, y), z)
						var forecast := KickForecast.run(_ball.global_position, _ball.velocity, _ball.height,
								_ball.vertical_speed, _ball.wind, TICK, true)
						var given := await _outcome(player)
						shots += 1
						wrong += int(given != expected)
						disagreed += int(given != forecast.result)
						misled += int(_shown_wide != (expected == KickForecast.WIDE))
						if given != expected and wrong <= 5:
							print("      %s from %s at y=%.0f z=%.0f: %s, not %s" % [team, spot, y, z, given, expected])
	_check("%d shots around the posts and bar are given right (%d wrong)" % [shots, wrong], wrong == 0)
	_check("and the preview agrees (%d don't)" % disagreed, disagreed == 0)
	_check("and the ring in flight is red for wides only (%d aren't)" % misled, misled == 0)


func _check_other_balls() -> void:
	var player: AIPlayer = _match._team_a[13]
	var line := PitchGeometry.HALF_LENGTH

	_stage(player, Vector2(line - 60.0, 0.0))
	_release(player)
	_ball.ball_state = Ball.State.FREE
	_ball.height = 0.0
	_ball.velocity = Vector2(400.0, 0.0)
	_check("a shot that rolls in is a goal", await _outcome(player) == KickForecast.GOAL)
	await _frames(20)
	_check("and the net holds the ball", _is_in_goal(_ball.global_position))

	_stage(player, Vector2(line - 60.0, 0.0))
	var before := _tally()
	player.is_carrying = false
	_ball.release_hand_pass(Vector2.RIGHT, 1.0)
	player._stun_timer = 5.0
	for i in 60:
		if _match._play_state != LIVE:
			break
		_clear(player)
		await physics_frame
	_check("a pass into the goal doesn't score, and is a kickout", _tally() == before
			and _match._play_state != LIVE and _match._sp_taker == _match._team_b[0])

	_stage(player, Vector2(line - 20.0, 0.0))
	_match._team_a[12].global_position = Vector2(line - 30.0, 60.0)
	_aim(player, Vector2(line, 20.0), 5.0)
	_check("a goal from inside the small square stands", await _outcome(player, [_match._team_a[12]]) == KickForecast.GOAL)


## A kick over the bar from on or outside the arc is worth two, but not from a 45.
func _check_two_points() -> void:
	for team in 2:
		var player: AIPlayer = (_match._team_a if team == 0 else _match._team_b)[13]
		var goal := Vector2(Referee.attack_goal_x(team), 0.0)
		for degrees: float in [-55.0, 0.0, 40.0]:
			for case: Array in [[Referee.ARC_RADIUS + 3.0, false, 2], [Referee.ARC_RADIUS - 12.0, false, 1],
					[Referee.ARC_RADIUS + 60.0, false, 2], [Referee.ARC_RADIUS + 65.0, true, 1]]:
				_stage(player, goal + (Vector2.ZERO - goal).normalized().rotated(deg_to_rad(degrees)) * case[0])
				_ball.is_45 = case[1]
				var twos := player.stats.two_pointers
				var before := _tally()
				_aim(player, goal, 60.0)
				var given := await _outcome(player)
				_check("%s from %d px at %d degrees is worth %d" % ["a 45" if case[1] else "a point", case[0], degrees, case[2]],
						given == KickForecast.POINT and _tally().y - before.y == case[2]
						and player.stats.two_pointers - twos == case[2] - 1
						and _shown_two == (case[2] == 2))
	var player: AIPlayer = _match._team_a[13]
	_stage(player, Vector2(PitchGeometry.HALF_LENGTH - Referee.ARC_RADIUS - 20.0, 0.0))
	var before := _tally()
	_aim(player, Vector2(PitchGeometry.HALF_LENGTH, 0.0), 10.0)
	_check("a goal from out there is still a goal", await _outcome(player) == KickForecast.GOAL
			and _tally().y == before.y)
	_stage(player, Vector2(300.0, 0.0))
	_match._award_45(0, 1.0, 0.0)
	_check("a 45 is known for one", _ball.is_45 and not _match._is_two_from(_match._sp_taker))
	var report: MatchReport = _match._report()
	_check("scores are counted, not points", report.scores(0) == report.total(0, &"goals")
			+ report.total(0, &"points") - report.total(0, &"two_pointers"))


## The keeper stops what they can reach and nothing else.
func _check_keeper() -> void:
	var line := PitchGeometry.HALF_LENGTH
	var keeper: AIPlayer = _match._team_b[0]
	var at_them := 0
	var out_of_reach := 0
	var from_behind := 0
	var corners := 0
	var middles := 0
	for i in 40:
		at_them += int(await _keeper_stops(Vector2(line - 150.0, 0.0), Vector2(line - 40.0, 0.0), 0.0))
		out_of_reach += int(await _keeper_stops(Vector2(line - 50.0, 0.0), Vector2(line - 40.0, -90.0), 30.0))
		from_behind += int(await _keeper_stops(Vector2(line - 12.0, 0.0), Vector2(line - 40.0, 0.0), 0.0))
		corners += int(await _keeper_stops(Vector2(line - 160.0, 0.0), Vector2(line - 44.0, 0.0), 44.0 if i % 2 == 0 else -44.0))
		middles += int(await _keeper_stops(Vector2(line - 250.0, 0.0), Vector2(line - 44.0, 0.0), 0.0))
	_check("shots straight at the keeper are nearly all saved (%d of 40)" % at_them, at_them >= 32)
	_check("shots from distance too (%d of 40)" % middles, middles >= 28)
	_check("a keeper at the other side saves none (%d of 40)" % out_of_reach, out_of_reach == 0)
	_check("nor one who has been rounded (%d of 40)" % from_behind, from_behind == 0)
	_check("a corner from 12 m beats them sometimes (%d of 40 saved)" % corners, corners >= 5 and corners <= 30)
	_check("the keeper is back on their feet", not keeper.is_down() or keeper.is_diving())


## Drive a shot from `spot` to `y` on the line, with the keeper at `keeper_spot`.
func _keeper_stops(spot: Vector2, keeper_spot: Vector2, y: float) -> bool:
	var player: AIPlayer = _match._team_a[13]
	var keeper: AIPlayer = _match._team_b[0]
	_stage(player, spot)
	keeper.global_position = keeper_spot
	_release(player)
	var target := Vector2(PitchGeometry.HALF_LENGTH, y)
	var launch := BallPhysics.shot((target - spot).normalized(), 0.75, true)
	_ball.velocity = launch["velocity"]
	_ball.vertical_speed = launch["vertical_speed"]
	_ball.height = launch["height"]
	return await _outcome(player, [keeper]) == &"saved"


## An AI close to goal with somebody standing in front of them takes the point or goes low, and
## whichever it is, standing there doesn't stop it.
func _check_closed_down() -> void:
	var shooter: AIPlayer = _match._team_b[13]
	var blocker: AIPlayer = _match._team_a[3]
	var low := 0
	var points := 0
	var blocked := 0
	for i in 40:
		_stage(shooter, Vector2(shooter._goal_centre.x * 0.84, 60.0 if i % 2 == 0 else -60.0))
		_match._kickout_team = -1   # it is not a catch from a kickout
		var charged_down := blocker.stats.interceptions
		var is_struck := false
		for step in 100:
			_clear(shooter, [blocker])
			blocker._tackle_cd = 1.0   # they only stand there
			blocker.global_position = shooter.global_position \
					+ (shooter._goal_aim_point() - shooter.global_position).normalized() * 34.0
			await physics_frame
			if not is_struck and _ball.shooter == shooter:
				is_struck = true
				low += int(_ball.is_goal_attempt)
				points += int(not _ball.is_goal_attempt)
			if is_struck and (_ball.shooter == null or _ball.global_position.distance_to(shooter.global_position) > 90.0):
				break
		blocked += blocker.stats.interceptions - charged_down
	_check("closed down near goal, some go low (%d) and some take the point (%d)" % [low, points],
			low >= 8 and points >= 8)
	_check("and standing there blocks none of them (%d)" % blocked, blocked == 0)


# ── Staging ───────────────────────────────────────────────────────────────────

## Fresh live play with `player` on the ball at `spot` and everyone else out of the way.
func _stage(player: AIPlayer, spot: Vector2) -> void:
	_match._finish_replay()
	_match._resume_play()
	_match._foul.close()
	_match._match_time = 0.0
	_match._save_rolled = false
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	_clear(player)
	player.global_position = spot
	_match._give_ball_to(player, spot)


## Strike the ball so that it crosses the end line at `target`, `z` high.
func _aim(player: AIPlayer, target: Vector2, z: float) -> void:
	_release(player)
	var to_target := target - _ball.global_position
	var ticks := ceilf(to_target.length() / 500.0 / TICK)
	var time := ticks * TICK
	# Undo the wind and gravity, stepped as Ball steps them.
	var steps := TICK * TICK * ticks * (ticks + 1.0) * 0.5
	_ball.velocity = (to_target - _ball.wind * steps) / time
	_ball.height = 4.0
	_ball.vertical_speed = (z - _ball.height + BallPhysics.GRAVITY * steps) / time


func _release(player: AIPlayer) -> void:
	player.is_carrying = false
	player._stun_timer = 5.0   # so they don't gather their own shot
	_ball.shooter = player
	_ball.release_kick(Vector2.RIGHT, 0.5, true)
	_ball.is_goal_attempt = false   # nobody charges it down


## What the match gives for the shot in flight: GOAL, POINT, WIDE or &"saved".
func _outcome(player: AIPlayer, kept: Array = []) -> StringName:
	var before := _tally()
	_match._update_kick_preview()
	_shown_wide = _match._kick_preview._lost
	_shown_two = _match._kick_preview._is_two
	for i in 200:
		_clear(player, kept)
		await physics_frame
		if _match._play_state == LIVE:
			_match._update_kick_preview()
			_shown_wide = _shown_wide or _match._kick_preview._lost
		var now := _tally()
		if now.x > before.x:
			return KickForecast.GOAL
		if now.y > before.y:
			return KickForecast.POINT
		if _ball.shooter == null:
			return &"saved"
		if _match._play_state != LIVE:
			return KickForecast.WIDE
	return &""


func _tally() -> Vector2i:
	return Vector2i(_match._home_goals + _match._away_goals, _match._home_points + _match._away_points)


func _clear(player: AIPlayer, kept: Array = []) -> void:
	for p: AIPlayer in _match._all_players():
		if p != player and p not in kept:
			p.global_position = AWAY + Vector2(p.jersey * 25.0, p.team * 60.0)


func _is_in_goal(pos: Vector2) -> bool:
	return absf(pos.x) > PitchGeometry.HALF_LENGTH \
			and absf(pos.x) < PitchGeometry.HALF_LENGTH + PitchGeometry.GOAL_DEPTH \
			and absf(pos.y) < PitchGeometry.GOAL_HW


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
