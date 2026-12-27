class_name Goalkeeping
extends RefCounted
## Goalkeeping — where a keeper stands, how they go for a shot and whether they stop it.
## Pure and node-free, shared by the played match and MatchRunner.
##
## A save is physical: the keeper reacts after REACTION, runs for the shot's line, dives at
## the last moment, and can only save a ball that passes within HANDS of their body. So a
## shot is beaten by placing it, by shooting early or by going round them, never by a roll
## alone. To make goals easier or harder, change REACTION, DIVE_SPEED or the SAVE_ odds.

const GUARD_RADIUS := 44.0    # how far off the goal's centre the keeper stands, towards the ball
const GUARD_MIN_X  := 14.0    # … but never nearer their own line than this
const GUARD_MAX_Y  := 46.0    # … nor further across than this, just inside the post
const SPEED        := 171.0   # across the goal, and running for a shot
const LINE_SPEED   := 60.0    # a person edging along their line before a penalty
const REACTION     := 0.15    # seconds after the kick before they move for it
const DIVE_LEAD    := 0.20    # they leave their feet this long before the ball arrives
const DIVE_SPEED   := 190.0
const DIVE_DOWN    := 0.75    # seconds on the ground from the start of a dive
const DIVE_DRAG    := 4.0
const HANDS        := 20.0    # a ball passing nearer the body than this can be saved
const HOLD         := 9.0     # … and nearer than this is held, not parried
const SAVE_CLOSE   := 0.95    # chance of stopping a ball straight at them …
const SAVE_STRETCH := 0.45    # … and one at the fingertips
const SAVE_SKILL   := 0.30    # a keeper with 100 for tackling stops this much more, one with 0 less …
const SAVE_BEST    := 0.98    # … but nobody stops everything
const PARRY_SPEED  := 340.0


## Where to stand for a ball at `ball_pos`: between it and the middle of the goal, closing
## the angle.
static func guard_spot(ball_pos: Vector2, goal_x: float) -> Vector2:
	var centre := Vector2(goal_x, 0.0)
	var to_ball := ball_pos - centre
	var spot := to_ball.limit_length(minf(GUARD_RADIUS, to_ball.length() * 0.5))
	var infield := -signf(goal_x)
	return Vector2(goal_x + infield * maxf(spot.x * infield, GUARD_MIN_X),
			clampf(spot.y, -GUARD_MAX_Y, GUARD_MAX_Y))


## True if a ball in the air will cross the goal line at `goal_x` between the posts.
## `under_bar` also asks that it is low enough for a goal.
static func is_on_target(pos: Vector2, vel: Vector2, height: float, vertical_speed: float,
		wind: Vector2, goal_x: float, under_bar: bool) -> bool:
	if vel.x * goal_x <= 0.0 or absf(pos.x) >= PitchGeometry.HALF_LENGTH:
		return false
	var t := (goal_x - pos.x) / vel.x
	if not Referee.between_posts(pos.y + vel.y * t + 0.5 * wind.y * t * t):
		return false
	return not under_bar or height + vertical_speed * t - 0.5 * BallPhysics.GRAVITY * t * t \
			<= PitchGeometry.CROSSBAR_HEIGHT


## The nearest point to `keeper` on the ball's line, and the seconds until the ball is there,
## as (x, y, time). The time is negative once it has gone past.
static func meeting_point(keeper: Vector2, ball_pos: Vector2, vel: Vector2) -> Vector3:
	var speed := maxf(vel.length(), 1.0)
	var dir := vel / speed
	var along := (keeper - ball_pos).dot(dir)
	var point := ball_pos + dir * along
	return Vector3(point.x, point.y, along / speed)


## The velocity of a dive to `meeting`, or ZERO if it is too early or the ball is coming
## straight at the keeper.
static func dive(keeper: Vector2, meeting: Vector3) -> Vector2:
	var across := Vector2(meeting.x, meeting.y) - keeper
	if meeting.z < 0.0 or meeting.z > DIVE_LEAD or across.length() <= HOLD:
		return Vector2.ZERO
	return across.normalized() * minf(DIVE_SPEED, across.length() / maxf(meeting.z, 0.02))


## How far from `keeper` the ball passed while moving from `from` to `to`, or INF if it did
## not pass them.
static func passing_gap(keeper: Vector2, from: Vector2, to: Vector2) -> float:
	var step := to - from
	var length := step.length()
	if length < 0.001:
		return INF
	var along := (keeper - from).dot(step / length)
	if along <= 0.0 or along > length:
		return INF
	return (keeper - from - step / length * along).length()


## Chance that a keeper stops a ball passing `gap` px from them. None out of reach. `skill` is
## their tackling, which for a keeper is their hands.
static func save_chance(gap: float, skill: float = 50.0) -> float:
	if gap > HANDS:
		return 0.0
	return minf(lerpf(SAVE_CLOSE, SAVE_STRETCH, gap / HANDS) * (1.0 + (skill - 50.0) / 50.0 * SAVE_SKILL),
			SAVE_BEST)


## Velocity of a ball the keeper pushes away: towards the side it came, clear of the goalmouth.
static func parry(keeper: Vector2, ball_pos: Vector2, goal_x: float) -> Vector2:
	var side := signf(ball_pos.y - keeper.y)
	return Vector2(-signf(goal_x), side * 2.0).normalized() * PARRY_SPEED
