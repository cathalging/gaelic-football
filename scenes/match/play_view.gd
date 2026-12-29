class_name PlayView
extends RefCounted
## PlayView — how closely the camera shows play, and what it keeps on screen while it does. It eases in
## when there is an attack near a goal and follows a shot to the posts, and goes back out for kickouts and
## long balls. PRESENTATION ONLY: it reads the match and tells the BroadcastCamera.
##
## Going closer must never cost anybody their view. So whatever matters is a point that has to fit: the
## ball, the goal, where a kick will land, and the players of the people at this computer. If they
## are too far apart to fit, the view stays as it was.

## Flat px from the goal at which the camera starts to go closer, and at which it is as close as it gets.
const FROM := 540.0
const FULL := 300.0

# Times the usual zoom.
const ATTACK   := 1.4
const ON_BALL  := 1.22   # … while somebody here has the ball, and has to see who is free
const SHOT     := 1.5
const KICKOUT  := 0.88
const HIGH     := 0.88   # at most this far out, for a ball in the air and where it lands

const REPLAY   := 4.6    # not times the usual zoom, but this close for everybody …
const REPLAY_WIDEST := 3.0

const GOAL_TOP := 90.0   # height over the goal line to keep in view
const TOO_FAST := 2.0    # times the usual speed: from here on a moving view is only a blur


## Tell `camera` what to show. `own` are the players people at this computer have, `is_kickout` is true
## until it is taken, `landing` is where a high ball or a charged kick comes down, or Vector2.INF.
##
## `is_replay` is for a goal being shown again.
static func show(camera: BroadcastCamera, ball: Ball, own: Array[AIPlayer], is_kickout: bool,
		landing: Vector2, is_replay := false) -> void:
	if is_replay:
		var usual := camera.usual_zoom()
		camera.frame([PitchProjection.at_height(ball.global_position, ball.height),
				PitchProjection.ground(_goal_at(ball.global_position))], REPLAY_WIDEST / usual, REPLAY / usual, 1.0)
		return
	if Engine.time_scale > TOO_FAST:
		camera.frame([], 1.0, 1.0, 0.0)
		return
	if is_kickout:
		camera.frame([], KICKOUT, KICKOUT, 0.0)
		return
	var seen := ball.drawn_at()
	var at := Vector2(seen.x, seen.y)
	var is_high := ball.ball_state == Ball.State.FLYING and landing.is_finite()
	var points: Array[Vector2] = []
	if ball.shooter != null and ball.ball_state != Ball.State.CARRIED:
		_add_goal(points, at)
		if absf(at.x) < PitchGeometry.HALF_LENGTH:
			points.append(PitchProjection.at_height(at, seen.z))
		camera.frame(points, 1.0, SHOT, 1.0)
		return
	var focus := landing if is_high else at
	var close := closeness(focus)
	if close > 0.0:
		_add_goal(points, focus)
	points.append(PitchProjection.ground(at))
	if landing.is_finite():
		points.append(PitchProjection.ground(landing))
	var has_ball := false
	for player in own:
		if close > 0.0:
			points.append(PitchProjection.ground(player.drawn_spot()))
		has_ball = has_ball or player.is_carrying
	camera.frame(points, HIGH if is_high else 1.0, lerpf(1.0, ON_BALL if has_ball else ATTACK, close), close)


## 0 out the field, up to 1 near either goal.
static func closeness(spot: Vector2) -> float:
	return 1.0 - smoothstep(FULL, FROM, spot.distance_to(_goal_at(spot)))


static func _goal_at(spot: Vector2) -> Vector2:
	return Vector2(PitchGeometry.HALF_LENGTH * (1.0 if spot.x >= 0.0 else -1.0), 0.0)


static func _add_goal(points: Array[Vector2], spot: Vector2) -> void:
	points.append(PitchProjection.ground(_goal_at(spot)))
	points.append(PitchProjection.at_height(_goal_at(spot), GOAL_TOP))
