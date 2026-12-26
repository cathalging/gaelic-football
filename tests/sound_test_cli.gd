extends SceneTree
## Checks that the match and menu sounds are there and go off for the right events.
##   godot --headless --fixed-fps 60 --path . -s tests/sound_test_cli.gd

const LINE := PitchGeometry.HALF_LENGTH
const POST := PitchGeometry.GOAL_HW
const BAR := PitchGeometry.CROSSBAR_HEIGHT

var _match: Node = null
var _ball: Ball = null
var _heard: Array[StringName] = []
var _failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_check_files()
	_check_frame_of_goal()
	await _check_menu()
	_match = (load("res://scenes/match/MatchScene.tscn") as PackedScene).instantiate()
	root.add_child(_match)
	_ball = _match.get_node("Ball")
	_ball.heard.connect(func(sound: StringName, _strength: float) -> void: _heard.append(sound))
	await _frames(5)
	await _check_ball()
	_check_crowd()
	print("%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_files() -> void:
	for sound: StringName in MatchAudio.LEVELS.keys() + CrowdAudio.LEVELS.keys():
		var stream := SoundTakes.stream(sound) as AudioStreamRandomizer
		_check("%s has %d take(s)" % [sound, stream.streams_count], stream.streams_count > 0)
	_check("Effects and Crowd have their own volume", AudioServer.get_bus_index(MatchAudio.BUS) > 0
			and AudioServer.get_bus_index(CrowdAudio.BUS) > 0)


func _check_frame_of_goal() -> void:
	var crosses := func(y: float, height: float) -> bool:
		return MatchAudio.strikes_frame(Vector2(LINE - 5.0, y), height, Vector2(LINE + 5.0, y), height)
	_check("a ball off the post is heard", crosses.call(POST, 10.0) and crosses.call(-POST, 60.0))
	_check("and off the crossbar", crosses.call(0.0, BAR))
	_check("but not one through the middle, or wide",
			not crosses.call(0.0, 5.0) and not crosses.call(0.0, BAR + 20.0) and not crosses.call(POST + 30.0, BAR))


func _check_menu() -> void:
	var ui := root.get_node("UiAudio")
	var accept: AudioStreamPlayer = ui._players[&"accept"]
	var back: AudioStreamPlayer = ui._players[&"back"]
	var button := Button.new()
	button.name = "Play"
	root.add_child(button)
	button.pressed.emit()
	await process_frame
	_check("a button sounds when pressed", accept.playing and not back.playing)
	accept.stop()
	button.queue_free()
	button = Button.new()
	button.name = "BackButton"
	root.add_child(button)
	button.pressed.emit()
	await process_frame
	_check("a back button sounds different", back.playing and not accept.playing)
	button.queue_free()


func _check_ball() -> void:
	var player: AIPlayer = _match._team_a[8]
	_match._give_ball_to(player, Vector2.ZERO)
	_check("a ball placed for a restart is silent", _heard.is_empty())

	_away()
	player._stun_timer = 9.0
	player.is_carrying = false
	_ball.release_kick_pass(Vector2.RIGHT, 0.5)
	for i in 240:
		_away()
		await physics_frame
	_check("a kick that lands is a kick then one bounce (%s)" % [_heard], _heard == [&"kick", &"bounce"])

	_heard.clear()
	player._stun_timer = 0.0
	player.pick_up_ball()
	_check("gathered off the ground", _heard == [&"pickup"])

	_heard.clear()
	player.is_carrying = false
	_ball.release_hand_pass(Vector2.RIGHT, 0.5)
	while _ball.ball_state == Ball.State.FLYING:
		_away()
		await physics_frame
	player.pick_up_ball()
	await _frames(10)
	_check("a hand pass taken as it lands is a catch (%s)" % [_heard], _heard.slice(0, 2) == [&"hand_pass", &"catch"]
			and &"bounce" not in _heard)


func _check_crowd() -> void:
	var crowd: CrowdAudio = _match.get_node("CrowdAudio")
	_match.set_physics_process(false)
	_ball.last_touch_team = 0
	_ball.global_position = Vector2(-800.0, 0.0)
	var own_end := crowd._target_tension()
	_ball.global_position = Vector2(800.0, 0.0)
	_check("the crowd rises near goal, not at a team's own end", own_end == 0.0 and crowd._target_tension() > 0.9)
	crowd.react_score(0, true)
	_check("and roars at a goal", (crowd._reactions[&"crowd_goal"] as AudioStreamPlayer).playing)


## Keep everyone clear of the ball.
func _away() -> void:
	for p: AIPlayer in _match._all_players():
		p.global_position = Vector2(-700.0 + p.jersey * 25.0, 400.0 + p.team * 60.0)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
