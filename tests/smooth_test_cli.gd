extends SceneTree
## Checks the things that keep a match smooth: nothing is loaded from disk during play, the grass is
## painted again a slice at a time, and people move evenly on a screen faster than the match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/smooth_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _match: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var config := MatchConfig.new()
	config.match_seed = 5
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	_check_loaded()
	await _check_grass()
	await _check_ball()
	await _check_even()
	print("Smoothness checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_loaded() -> void:
	var missing := (PlayerFrames.ANIMATIONS + MatchOfficial.ANIMATIONS).filter(
			func(anim: StringName) -> bool: return not PlayerFrames._sheets.has(anim))
	_check("every animation is loaded before play starts (missing: %s)" % [missing], missing.is_empty())


func _check_grass() -> void:
	var grass: PixelLayer = _match._pitch._grass
	var steps := 0
	while not grass.is_processing() and steps < 400:
		await process_frame
		steps += 1
	_check("the grass is painted again as it wears", grass.is_processing())
	await process_frame
	_check("but not until the last of it has been drawn", grass._slice == 0)
	var painted := 0.0
	var widest := 0.0
	var frames := 0
	while grass.is_processing() and frames < 200:
		grass._paint_slice()   # by itself it waits for pictures to be drawn, and here there are none
		frames += 1
		if grass._window.position.x <= painted + 0.5:
			painted = maxf(painted, grass._window.position.x + grass._window.size.x)
		widest = maxf(widest, grass._window.size.x)
	_check("all of it, with no gaps", is_equal_approx(painted, grass._view.size.x))
	_check("but never much in one frame (%d of %d px)" % [widest, grass._view.size.x], widest < grass._view.size.x * 0.1)


## A ball that is held is in their hands, and nowhere else.
func _check_ball() -> void:
	var ball: Ball = _match._ball
	var draws := [0]
	ball.draw.connect(func() -> void: draws[0] += 1)
	while ball.ball_state == Ball.State.CARRIED:
		await process_frame
	while ball.ball_state != Ball.State.CARRIED:
		await process_frame
	draws[0] = 0
	for _i in 3:
		await process_frame
	_check("the ball is drawn again once somebody has it", draws[0] > 0)


## Fewer steps than pictures, as on a 144 Hz screen: everything still has to move a little for each picture.
func _check_even() -> void:
	Engine.physics_ticks_per_second = 25
	await process_frame
	var players: Array = _match._all_players()
	var before: Array[Vector2] = []
	var where: Array[Vector2] = []
	var stops := 0
	var moves := 0
	var astray := 0.0
	for i in 300:
		await process_frame
		for n in players.size():
			var p: AIPlayer = players[n]
			var seen := PitchProjection.ground(p.drawn_spot())
			if i > 0 and p.velocity.length() > 100.0:
				moves += 1
				stops += int(seen.distance_to(before[n]) < 0.2)
				if p.global_position.distance_to(where[n]) < StepMotion.JUMP:
					astray = maxf(astray, seen.distance_to(PitchProjection.ground(p.global_position)))
			if i == 0:
				before.append(seen)
				where.append(p.global_position)
			before[n] = seen
			where[n] = p.global_position
	_check("a running player is seen to move in every picture (%d stops in %d)" % [stops, moves],
			moves > 500 and stops < moves * 0.05)
	_check("and never far from where the match has them (%.1f px)" % astray, astray < StepMotion.JUMP)
	Engine.physics_ticks_per_second = 60


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
