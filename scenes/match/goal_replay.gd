class_name GoalReplay
extends RefCounted
## GoalReplay — the last couple of seconds of play, and showing them again slowly after a goal.
## PRESENTATION ONLY. The match scene calls record() every step, then begin(), tick() and finish().
## However much of it is watched, finish() leaves everybody where they were when the goal was scored.

const STEPS_A_SECOND := 60.0
const FRAMES := 170        # steps kept
const LEAST_FRAMES := 8    # too few to be worth showing
const RUN_UP := 28         # steps shown before the ball is struck
const AT_MOST := 110       # … and the most steps shown before the end, whatever happened
const RUN_UP_SPEED := 0.6
const SLOW := 0.3          # times the speed it was played at, from the strike on

var _frames: Array[Dictionary] = []
var _at := 0.0
var _strike := 0           # the step the ball was struck on
var _ball: Ball
var _players: Array
var _official: MatchOfficial


func _init(ball: Ball, players: Array, official: MatchOfficial) -> void:
	_ball = ball
	_players = players
	_official = official


## Keep this step.
func record() -> void:
	var positions := PackedVector2Array()
	var facings   := PackedVector2Array()
	var poses     := PackedInt32Array()
	for ai: AIPlayer in _players:
		positions.append(ai.global_position)
		facings.append(ai.facing)
		poses.append(ai.recorded_pose())
	_frames.append({
		"ball":   _ball.global_position,
		"height": _ball.height,
		"held":   _ball.ball_state == Ball.State.CARRIED,
		"pos":    positions,
		"fac":    facings,
		"pose":   poses,
		"official": _official.recorded(),
	})
	if _frames.size() > FRAMES:
		_frames.pop_front()


## Start afresh, because everybody has been put somewhere else: a replay across that would jump.
func forget() -> void:
	_frames.clear()


func is_worth_showing() -> bool:
	return _frames.size() >= LEAST_FRAMES


## Stop the world, and go back to just before the ball was struck.
func begin() -> void:
	_strike = _frames.size() - 1
	while _strike > 0 and not _frames[_strike]["held"]:
		_strike -= 1
	_at = maxi(maxi(_strike - RUN_UP, _frames.size() - AT_MOST), 0)
	_set_showing(true)
	_show(int(_at), 0.0)


## Go on by `delta` seconds. Returns false once it is over.
func tick(delta: float) -> bool:
	_at += delta * STEPS_A_SECOND * (RUN_UP_SPEED if _at < _strike else SLOW)
	if _at >= _frames.size() - 1:
		return false
	_show(int(_at), _at - int(_at))
	return true


## Everybody is as they were at the end.
func finish() -> void:
	if not _frames.is_empty():
		_show(_frames.size() - 1, 0.0)
	_frames.clear()
	_set_showing(false)


func _set_showing(on: bool) -> void:
	_ball.replay_frozen = on
	_official.replay = on
	for ai: AIPlayer in _players:
		ai.replay = on


## Show a frame, or `part` of the way from it to the next, as it is slow enough to see the steps.
func _show(number: int, part: float) -> void:
	var now := _frames[number]
	var next := _frames[mini(number + 1, _frames.size() - 1)]
	_ball.global_position = (now["ball"] as Vector2).lerp(next["ball"], part)
	_ball.height          = lerpf(now["height"], next["height"], part)
	_ball.replay_held     = now["held"]
	_ball.queue_redraw()
	_official.show_recorded(now["official"])
	for i in _players.size():
		var ai := _players[i] as AIPlayer
		ai.global_position = (now["pos"][i] as Vector2).lerp(next["pos"][i], part)
		ai.facing          = now["fac"][i]
		ai.show_recorded_pose(now["pose"][i])
		ai.redraw()
