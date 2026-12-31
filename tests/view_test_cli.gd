extends SceneTree
## Checks what the camera shows: closer near the goals, back out for kickouts and long balls, and always
## with the ball, the goal and people's own players on screen.
## Run: godot --headless --fixed-fps 60 --path . -s tests/view_test_cli.gd
## Exits with code 1 if any check fails.

const SCREEN := Vector2(1920.0, 1080.0)

var _failures := 0
var _camera: BroadcastCamera
var _ball: Ball


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(SCREEN)
	await _check_views()
	await _check_match()
	print("View checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## The rules of PlayView, with a ball put in one place after another.
func _check_views() -> void:
	var stage := Node2D.new()
	root.add_child(stage)
	_camera = BroadcastCamera.new()
	_camera.zoom = Vector2(2.0, 2.0)
	stage.add_child(_camera)
	_camera.make_current()
	_ball = load("res://scenes/match/ball.gd").new()
	_ball.is_puppet = true
	stage.add_child(_ball)
	_camera.ball = _ball

	await _settle(Vector2(0.0, 0.0))
	_check("play in midfield is shown as ever", is_equal_approx(_camera.zoom.x, 2.0))
	for spot: Vector2 in [Vector2(PitchGeometry.HALF_LENGTH - 200.0, 0.0), Vector2(260.0 - PitchGeometry.HALF_LENGTH, 200.0),
			Vector2(PitchGeometry.HALF_LENGTH - 280.0, -180.0), Vector2(200.0 - PitchGeometry.HALF_LENGTH, 250.0)]:
		await _settle(spot)
		_check("an attack at %s is closer (%.2f), with ball and goal on screen" % [spot, _camera.zoom.x],
				_camera.zoom.x > 2.2 and _is_shown(spot) and _is_shown(Vector2(signf(spot.x) * PitchGeometry.HALF_LENGTH, 0.0)))
	for spot: Vector2 in [Vector2(860.0, 520.0), Vector2(-860.0, -520.0), Vector2(500.0, 500.0)]:
		await _settle(spot)
		_check("a ball at %s is on screen" % spot, _is_shown(spot))
	await _settle(Vector2(700.0, 0.0), true)
	_check("a kickout is shown from farther out (%.2f)" % _camera.zoom.x, _camera.zoom.x < 1.9)

	var far := AIPlayer.new()
	far.position = Vector2(-100.0, 400.0)
	await _settle(Vector2(700.0, 0.0), false, [far])
	_check("no closer while somebody's own player wouldn't fit (%.2f)" % _camera.zoom.x, is_equal_approx(_camera.zoom.x, 2.0))
	far.position = Vector2(560.0, 100.0)
	far.is_carrying = true
	await _settle(Vector2(560.0, 100.0), false, [far])
	var on_ball := _camera.zoom.x
	far.is_carrying = false
	await _settle(Vector2(560.0, 100.0), false, [far])
	_check("less close with the ball (%.2f) than without (%.2f)" % [on_ball, _camera.zoom.x], on_ball < _camera.zoom.x)
	far.free()

	_ball.ball_state = Ball.State.FLYING
	await _settle(Vector2(0.0, 0.0), false, [], Vector2(320.0, 100.0))
	_check("a long ball is shown with where it lands", _is_shown(Vector2(0.0, 0.0)) and _is_shown(Vector2(320.0, 100.0))
			and _camera.zoom.x <= 2.0)
	stage.free()


## Half a minute of a match between the computers.
func _check_match() -> void:
	var gm := root.get_node("GameManager")
	gm.match_config = MatchConfig.new()
	var scene: Node = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(scene)
	_camera = scene._camera
	var closest := 0.0
	var lost := 0
	for i in 3600:
		await physics_frame
		closest = maxf(closest, _camera.zoom.x)
		if scene._play_state == scene.Play.LIVE and not _is_shown(scene._ball.global_position):
			lost += 1
	_check("the camera goes in for attacks in a match (%.2f)" % closest, closest > 2.4)
	_check("the ball stays on screen (%d steps off it)" % lost, lost < 10)
	scene.queue_free()


func _settle(spot: Vector2, is_kickout := false, own: Array[AIPlayer] = [], landing := Vector2.INF) -> void:
	_ball.global_position = spot
	for i in 240:
		_camera.look_at_spot = landing
		PlayView.show(_camera, _ball, own, is_kickout, landing)
		await process_frame


func _is_shown(spot: Vector2) -> bool:
	var off := (PitchProjection.ground(spot) - _camera.global_position).abs()
	return off.x < SCREEN.x / _camera.zoom.x * 0.5 and off.y < SCREEN.y / _camera.zoom.y * 0.5


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1
