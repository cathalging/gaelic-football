extends SceneTree
## Checks what follows a goal: the banner, the net, the celebrations and the replay, that it is short, and that
## skipping it changes nothing.
## Run: godot --headless --fixed-fps 60 --path . -s tests/goal_moment_test_cli.gd
## Exits with code 1 if any check fails.

const LONGEST := 8.0   # seconds from the goal to the kickout

var _failures := 0
var _match: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var watched := await _check_goal(0, false)
	var skipped := await _check_goal(0, true)
	var apart := 0.0   # a step more or less has gone since
	for i in watched.size():
		apart = maxf(apart, watched[i].distance_to(skipped[i]))
	_check("the kickout is the same however much was watched (%.1f px)" % apart, apart < 5.0)
	await _check_goal(1, true)
	await _check_own_goal()
	await _check_penalty()
	print("Goal moment checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _open() -> void:
	var config := MatchConfig.single_player()
	config.match_seed = 5
	config.home_club = Appearance.exhibition_club(0)
	config.away_club = Appearance.exhibition_club(1)
	for side in 2:
		PlayerFactory.give_side([config.home_club, config.away_club][side], side)
	root.get_node("GameManager").start_match(config)
	await _steps(200)
	_match = current_scene
	while _match._play_state != _match.Play.LIVE:
		await _steps(1)
	_match._end_high_ball()
	_match._throwing_in = false
	_match._advanced_mark.cancel()


## A player of `team` scores from close in. Returns where everybody is once the kickout is given.
func _check_goal(team: int, is_skipped: bool) -> Array[Vector2]:
	await _open()
	var scorer: AIPlayer = (_match._team_a if team == 0 else _match._team_b)[13]
	var end := scorer._attack_dir.x
	await _shoot(scorer, end)
	var hud: HUD = _match._hud
	_check("%s: a goal, and the banner is up" % team, _match._play_state == _match.Play.SETTLE and hud._goal_banner.is_open
			and "'" in hud._goal_banner._line.text)
	await _steps(20)
	_check("%s: the net shakes" % team, _match._goals._nets[0 if end < 0.0 else 1].is_moving())
	var steps := 20
	while _match._ceremony._actors[team].is_empty() and steps < 200:
		await _steps(1)
		steps += 1
	var before := _places()
	await _steps(125)
	steps += 125
	var hero: PitchActor = _match._ceremony._actors[team][13]
	_check("%s: the scorer celebrates, with others round them" % team, hero._drawn == &"celebrate"
			and _match._ceremony._actors[team].filter(func(a: PitchActor) -> bool:
				return a.position.distance_to(hero.position) < 45.0).size() >= 3)
	_check("%s: heads are down on the other side" % team, _match._ceremony._actors[1 - team].all(
			func(a: PitchActor) -> bool: return a._drawn == &"dejected"))
	_check("%s: the players themselves stay put" % team, before == _places())
	var seat: PlayerInput = _match._slots[0]
	if not is_skipped:
		while _match._play_state == _match.Play.SETTLE and steps < 600:
			await _steps(1)
			steps += 1
		_check("%s: a replay follows, close up" % team, _match._play_state == _match.Play.REPLAY and hud._replay_bars.visible
				and _match._ceremony.get_child_count() == 0 and not hud._goal_banner.is_open)
		await _steps(5)
		_check("%s: from close up (%.1f)" % [team, _match._camera.zoom.x], _match._camera.zoom.x >= PlayView.REPLAY_WIDEST)
		while _match._play_state == _match.Play.REPLAY and steps < 900:
			await _steps(1)
			steps += 1
		_check("%s: it is soon over (%.1f s)" % [team, steps / 60.0], steps / 60.0 < LONGEST)
	else:
		seat._pressed["pass"] = true
		while _match._play_state != _match.Play.SET_PIECE and steps < 900:
			await _steps(1)
			steps += 1
	_check("%s: then the kickout" % team, _match._play_state == _match.Play.SET_PIECE and _match._ball.kickout_team == 1 - team
			and not hud._replay_bars.visible and not hud._goal_banner.is_open
			and _match._all_players().all(func(p: AIPlayer) -> bool: return p.visible and not p.replay))
	var out := _places()
	if is_skipped:
		await _steps(2)
		_check("%s: the press that skipped it isn't a kick" % team, seat.controlled == null
				or (seat.controlled as AIPlayer).windup_power() < 0.0)
		seat._pressed["pass"] = false
		await _steps(2)
		_check("%s: nor when it is let go" % team, _match._play_state == _match.Play.SET_PIECE)
	return out


## Put in by the other side: no scorer to name or to celebrate.
func _check_own_goal() -> void:
	await _open()
	await _shoot(_match._team_a[2], -1.0)
	_check("an own goal counts for the other team", _match._away_goals == 1)
	_check("nobody is named for it", not "'" in _match._hud._goal_banner._line.text)
	await _steps(700)
	_check("play goes on after it", _match._play_state != _match.Play.SETTLE and _match._play_state != _match.Play.REPLAY)


## A goal straight from a penalty: the replay is of the kick, and not of the foul before it.
func _check_penalty() -> void:
	await _open()
	var taker: AIPlayer = _match._team_b[13]
	_match._give_ball_to(taker, Vector2(300.0, 100.0))
	await _steps(30)
	_match._award_set_piece("Penalty", _match._penalty_spot(1), taker)
	_match._team_a[0].global_position = Vector2(-taker._attack_dir.x * 300.0, 300.0)
	await _steps(20)
	_match._sp_countdown = 0.0
	taker.is_carrying = false
	_match._ball.shooter = taker
	_match._ball.release_kick(taker._attack_dir, 0.7, true)
	var steps := 0
	while _match._play_state != _match.Play.REPLAY and steps < 900:
		await _steps(1)
		steps += 1
	var frames: Array[Dictionary] = _match._goal_replay._frames
	var furthest := 0.0
	for i in range(1, frames.size()):
		furthest = maxf(furthest, (frames[i]["ball"] as Vector2).distance_to(frames[i - 1]["ball"]))
	_check("the replay of a penalty has no jump in it (%d steps, %.0f px at most)" % [frames.size(), furthest],
			_match._play_state == _match.Play.REPLAY and furthest < 20.0)
	_check("and starts with the taker on the ball", frames[int(_match._goal_replay._at)]["held"])


func _shoot(shooter: AIPlayer, end: float) -> void:
	shooter.global_position = Vector2(end * 780.0, 30.0)
	(_match._team_b if end > 0.0 else _match._team_a)[0].global_position = Vector2(end * 800.0, -300.0)
	_match._give_ball_to(shooter, shooter.global_position)
	shooter.is_carrying = false
	_match._ball.shooter = shooter
	_match._ball.release_kick(Vector2(end, 0.0), 0.7, true)
	var steps := 0
	while _match._play_state == _match.Play.LIVE and steps < 120:
		await _steps(1)
		steps += 1


func _places() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: AIPlayer in _match._all_players():
		out.append(p.global_position)
	return out


func _steps(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
