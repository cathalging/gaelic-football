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
	_ball.global_position = Vector2(100.0 - LINE, 0.0)
	var own_end := crowd._target_tension()
	_ball.global_position = Vector2(LINE - 100.0, 0.0)
	_check("the crowd rises near goal, not at a team's own end", own_end == 0.0 and crowd._target_tension() > 0.9)
	crowd.react_score(0, true)
	_check("and roars at a goal", (crowd._reactions[&"crowd_goal"] as AudioStreamPlayer).playing)
	_check("which the other side groans at", _is_heard(crowd, &"crowd_groan"))
	_check_sides(crowd)
	_check_stakes()
	_check_finish(crowd)


func _is_heard(crowd: CrowdAudio, sound: StringName) -> bool:
	return (crowd._reactions[sound] as AudioStreamPlayer).playing


## What is heard when `what` happens in a quiet ground.
func _heard_after(crowd: CrowdAudio, what: Callable) -> Array[StringName]:
	for player: AudioStreamPlayer in crowd._reactions.values():
		player.stop()
	crowd._rest = 0.0
	crowd._won_rest = 0.0
	what.call()
	var out: Array[StringName] = []
	for sound: StringName in crowd._reactions:
		if _is_heard(crowd, sound):
			out.append(sound)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


func _check_sides(crowd: CrowdAudio) -> void:
	_check("a great save is a roar from one side and an ooh from the other",
			_heard_after(crowd, crowd.react_save.bind(0, true)) == [&"crowd_ooh", &"crowd_roar"])
	_check("a near miss is an ooh", _heard_after(crowd, crowd.react_wide.bind(60.0, 0)) == [&"crowd_ooh"])
	_check("a bad wide is a groan", _heard_after(crowd, crowd.react_wide.bind(400.0, 0)) == [&"crowd_groan"])
	_check("a point is cheered", _heard_after(crowd, crowd.react_score.bind(0, false)) == [&"crowd_point"])
	_check("a two-pointer is a roar", _heard_after(crowd, crowd.react_score.bind(0, false, true)) == [&"crowd_roar"])
	_check("a ball won near your own goal is cheered",
			_heard_after(crowd, crowd.react_won_ball.bind(0, 700.0)) == [&"crowd_cheer"])
	_check("but not one won in midfield", _heard_after(crowd, crowd.react_won_ball.bind(0, 0.0)).is_empty())


func _check_stakes() -> void:
	var stakes := func(margin: int, minute: int, passion := 0.0) -> float: return CrowdMood.stakes(margin, minute, passion)
	_check("nothing hangs on a score early on", stakes.call(0, 30) == 0.0 and stakes.call(0, 45) == 0.0)
	_check("everything does in the last minutes of a level match", stakes.call(0, 59) == 1.0)
	_check("a match that is won grips nobody", stakes.call(8, 59) == 0.0)
	_check("a final grips sooner", stakes.call(1, 46, CrowdMood.FINAL) > 0.0 and stakes.call(1, 46) == 0.0)
	_check("extra time grips from the start", stakes.call(0, 61) >= CrowdMood.EXTRA_TIME)
	_check("a late equaliser or lead turns a match, and a second point doesn't",
			CrowdMood.is_turning_point(-1, 0, 0.8) and CrowdMood.is_turning_point(-1, 2, 0.8)
			and not CrowdMood.is_turning_point(1, 2, 0.8) and not CrowdMood.is_turning_point(-1, 0, 0.0))
	_check("those behind are clapped on", CrowdMood.urged(57, 1, 0.8, 0.0) == 1
			and CrowdMood.urged(57, -1, 0.8, 0.0) == 0 and CrowdMood.urged(57, 0, 0.0, 0.0) == -1)


## Let the crowd settle to how it would sound for the ball where it is. Returns the murmur and the buzz in dB.
func _settle(crowd: CrowdAudio) -> Vector2:
	crowd._letting_go = 0.0
	for i in 600:
		crowd._process(1.0 / 60.0)
	return Vector2(crowd._murmur.volume_db, crowd._buzz.volume_db)


func _check_finish(crowd: CrowdAudio) -> void:
	_ball.ball_state = Ball.State.FREE
	_ball.shooter = null
	_ball.global_position = Vector2.ZERO
	var early := _settle(crowd)
	crowd.set_stakes(1.0)
	var late := _settle(crowd)
	_check("midfield play late in a close match is watched in a hush (%.0f dB)" % (late.x - early.x),
			late.x < early.x - 4.0)
	_ball.global_position = Vector2(LINE - 50.0, 0.0)
	var near := _settle(crowd)
	_check("but not play near goal", crowd.hush == 0.0 and near.y > late.y + 20.0)
	_ball.ball_state = Ball.State.FLYING
	_ball.shooter = _match._team_a[13]
	var shot := _settle(crowd)
	_check("a shot in the air is watched in near silence", shot.x < near.x - 10.0 and shot.y < near.y - 20.0)
	crowd.react_score(0, false, false, true)
	_ball.ball_state = Ball.State.FREE
	_ball.shooter = null
	crowd.set_stakes(0.0)
	crowd._process(1.0)
	_check("and what comes of it is let out at once", crowd.hush == 0.0)

	_ball.ball_state = Ball.State.CARRIED
	_ball.carrier = _match._team_a[13]
	crowd.hold_breath(LINE - 50.0)
	_settle(crowd)
	_check("they hold their breath for a penalty", crowd.hush == 1.0)
	_ball.global_position.x = 700.0
	_settle(crowd)
	_check("and let it go if it is carried off instead", crowd.hush == 0.0)
	_ball.carrier = null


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
