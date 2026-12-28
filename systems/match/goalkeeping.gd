class_name Goalkeeping
extends RefCounted
## Goalkeeping — where a keeper stands, how they go for a shot and whether they stop it.
## Pure and node-free, shared by the played match and MatchRunner.
##
## A save is physical: the keeper reacts after REACTION, runs for the shot's line, dives at
## the last moment, and can only save a ball that passes within HANDS of their feet, or STRETCH
## when they are at full length. So a shot is beaten by placing it, by shooting early or by going
## round them, never by a roll alone. They also shade across to where a person is aiming a shot at
## goal, a moment behind (read_aim), so changing the aim late sends them the wrong way.
## To make goals easier or harder, change REACTION, DIVE_SPEED or the SAVE_ odds.

const GUARD_RADIUS := 44.0    # how far off the goal's centre the keeper stands, towards the ball
const GUARD_MIN_X  := 14.0    # … but never nearer their own line than this
const GUARD_MAX_Y  := 46.0    # … nor further across than this, just inside the post
const SPEED        := 171.0   # across the goal, and running for a shot
const LINE_SPEED   := 60.0    # a person edging along their line before a penalty
const REACTION     := 0.15    # seconds after the kick before they move for it
const DIVE_LEAD    := 0.32    # they leave their feet this long before the ball arrives
const DIVE_SPEED   := 150.0
const DIVE_WIDE    := 8.0     # px outside a post that a shot still brings a dive
const DIVE_DOWN    := 0.75    # seconds on the ground from the start of a dive
const DIVE_DRAG    := 4.0
const HANDS        := 20.0    # a ball passing nearer than this can be saved standing …
const STRETCH      := 28.0    # … and nearer than this in a dive, when the arms are out
const HOLD         := 9.0     # nearer than this is held, not parried
const HOLD_DIVING  := 14.0    # … in a dive
const HOLD_DOWN    := 0.45    # seconds on the ground with a ball held in a dive, and safe
const HIGH         := 14.0    # a ball above this (arc px) is dived for at full height
const SAVE_CLOSE   := 0.95    # chance of stopping a ball straight at them …
const SAVE_STRETCH := 0.35    # … and one at the fingertips
const SAVE_SKILL   := 0.30    # a keeper with 100 for tackling stops this much more, one with 0 less …
const SAVE_BEST    := 0.98    # … but nobody stops everything
# A ball pushed away. Near a post it is turned round it for a 45. Anywhere else it spills out in
# front, for whoever gets there first.
const ROUND_POST   := 0.5     # share of the goal's half width past which it goes round the post
const TIP_SPEED    := 320.0
const PARRY_SPEED  := 290.0

# A person who dives by hand picks the side and the moment, so nothing is left to chance: they stop
# whatever they reach.
const HAND_TELL    := 0.10    # seconds before an AI's shot that they are shown its side, times Difficulty.tackle_warning
const HAND_SPEED   := 190.0   # they leave their feet later than an AI, which knew all along
const HAND_STRETCH := 28.0    # reach with 50 for saving …
const HAND_SKILL   := 8.0     # … and this much more with 100, or less with 0
const HAND_FRESH   := 0.5     # seconds into a dive after which they are flat, and reach only HANDS

# Reading a shot at goal that a person is lining up.
const READ_RANGE   := 330.0   # px from goal
const READ_TIME    := 0.30    # seconds they are behind the aim. Difficulty scales it
const READ_SHARE   := 0.5     # how much of the way to it they go …
const READ_MOST    := 16.0    # … and px at most


## Where to stand for a ball at `ball_pos`: between it and the middle of the goal, closing
## the angle.
static func guard_spot(ball_pos: Vector2, goal_x: float) -> Vector2:
	var centre := Vector2(goal_x, 0.0)
	var to_ball := ball_pos - centre
	var spot := to_ball.limit_length(minf(GUARD_RADIUS, to_ball.length() * 0.5))
	var infield := -signf(goal_x)
	return Vector2(goal_x + infield * maxf(spot.x * infield, GUARD_MIN_X),
			clampf(spot.y, -GUARD_MAX_Y, GUARD_MAX_Y))


## True if a ball in the air will cross the goal line at `goal_x` between the posts,
## or within `wide` px of them. `under_bar` also asks that it is low enough for a goal.
static func is_on_target(pos: Vector2, vel: Vector2, height: float, vertical_speed: float,
		wind: Vector2, goal_x: float, under_bar: bool, wide := 0.0) -> bool:
	if vel.x * goal_x <= 0.0 or absf(pos.x) >= PitchGeometry.HALF_LENGTH:
		return false
	var t := (goal_x - pos.x) / vel.x
	if not Referee.between_posts(maxf(absf(pos.y + vel.y * t + 0.5 * wind.y * t * t) - wide, 0.0)):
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


## Where a keeper thinks a shot is going, `delta` after they thought it was `read` px along the
## line, while it is aimed at `aim`. `slowness` is Difficulty.keeper_reaction.
static func read_aim(read: float, aim: float, slowness: float, delta: float) -> float:
	var reach := PitchGeometry.GOAL_HW
	return lerpf(read, clampf(aim, -reach, reach), 1.0 - exp(-delta / (READ_TIME * slowness)))


## How far across a keeper goes for that, from where they would stand (guard_spot).
static func lean(read: float, stand_y: float) -> float:
	return clampf((read - stand_y) * READ_SHARE, -READ_MOST, READ_MOST)


## The velocity of a dive to `meeting`, or ZERO if it is too early or the ball is coming
## straight at the keeper.
static func dive(keeper: Vector2, meeting: Vector3) -> Vector2:
	var across := Vector2(meeting.x, meeting.y) - keeper
	if meeting.z < 0.0 or meeting.z > DIVE_LEAD or across.length() <= HOLD:
		return Vector2.ZERO
	return across.normalized() * minf(DIVE_SPEED, across.length() / maxf(meeting.z, 0.02))


## True if a dive at a ball this high (arc px) when it arrives is one at full height.
static func is_high(height: float, vertical_speed: float, time: float) -> bool:
	return height + vertical_speed * time - 0.5 * BallPhysics.GRAVITY * time * time > HIGH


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
static func save_chance(gap: float, skill: float = 50.0, is_diving := false) -> float:
	var reach := STRETCH if is_diving else HANDS
	if gap > reach:
		return 0.0
	return minf(lerpf(SAVE_CLOSE, SAVE_STRETCH, gap / reach) * (1.0 + (skill - 50.0) / 50.0 * SAVE_SKILL),
			SAVE_BEST)


## The velocity of a dive told to go the way of `steer`: across the line of a ball coming from
## `ball_pos`, or ZERO if it is steered straight at the ball or away from it.
static func dive_by_hand(keeper: Vector2, ball_pos: Vector2, steer: Vector2) -> Vector2:
	var across := keeper.direction_to(ball_pos).orthogonal()
	var side := across.dot(steer)
	return across * signf(side) * HAND_SPEED if absf(side) > 0.3 else Vector2.ZERO


## How near a ball has to pass to be saved `spent` seconds into a dive by hand.
static func hand_reach(skill: float, spent: float) -> float:
	return HAND_STRETCH + (skill - 50.0) / 50.0 * HAND_SKILL if spent <= HAND_FRESH else HANDS


static func is_held(gap: float, is_diving: bool) -> bool:
	return gap <= (HOLD_DIVING if is_diving else HOLD)


## True if a save at `ball_pos` turns the ball round the post, for a 45.
static func is_round_post(ball_pos: Vector2, is_diving: bool) -> bool:
	return is_diving and absf(ball_pos.y) > PitchGeometry.GOAL_HW * ROUND_POST


## Velocity of a ball the keeper pushes away: round the post, or out to the side it came.
static func parry(keeper: Vector2, ball_pos: Vector2, goal_x: float, is_diving: bool) -> Vector2:
	if is_round_post(ball_pos, is_diving):
		var past := Vector2(goal_x, signf(ball_pos.y) * (PitchGeometry.GOAL_HW + 22.0))
		return ball_pos.direction_to(past) * TIP_SPEED
	var side := signf(ball_pos.y - keeper.y)
	return Vector2(-signf(goal_x), side * 2.0).normalized() * PARRY_SPEED
