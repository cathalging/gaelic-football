class_name Goalkeeping
extends RefCounted
## Goalkeeping — where a keeper stands, how they go for a shot and whether they stop it.
## Pure and node-free, shared by the played match and MatchRunner.
##
## A save is physical, and there is no luck in it: the keeper stands by where the ball is, never by where
## anybody is aiming, reacts after REACTION, runs for the shot's line, dives at the last moment, and stops
## exactly what reach() gets to. So the same shot always ends the same way, and is beaten by placing it, by
## getting close, by hitting it hard, or by moving the ball across so that they are still on their way over
## (GUARD_SPEED). They read how a shot drops, and go back to their line for one coming down behind them.
## To make goals easier or harder, change REACTION, DIVE_SPEED or ARMS.

const GUARD_RADIUS := 44.0    # how far off the goal's centre the keeper stands, towards the ball …
const GUARD_DEEP   := 24.0    # … and with the ball far out, when the danger is one dropping in behind them
const GUARD_NEAR   := 200.0   # px from goal to the ball up to which they are all the way out …
const GUARD_FAR    := 400.0   # … and from which they stay back
const GUARD_MIN_X  := 14.0    # … but never nearer their own line than this
const GUARD_MAX_Y  := 46.0    # … nor further across than this, just inside the post
const SPEED        := 171.0   # running for a shot
const GUARD_SPEED  := 105.0   # keeping between the ball and the goal: a ball moved across quickly beats it …
const GUARD_LOST   := 60.0    # … unless they are farther than this from where they should be, when they run
const LINE_SPEED   := 60.0    # a person edging along their line before a penalty
const REACTION     := 0.15    # seconds after the kick before they move for it
const DIVE_LEAD    := 0.32    # they leave their feet this long before the ball arrives
const DIVE_SPEED   := 120.0
const DIVE_WIDE    := 8.0     # px outside a post that a shot still brings a dive
const DIVE_DOWN    := 0.75    # seconds on the ground from the start of a dive
const DIVE_DRAG    := 4.0
const HANDS        := 16.0    # a ball passing nearer than this is stopped standing …
const SURE         := 12.0    # … and one nearer than this needs no dive
const ARMS         := 25.0    # reach in a dive with the arms all the way out …
const ARMS_OUT     := 0.16    # … which takes this many seconds
const SAVE_SKILL   := 4.0     # px further in a dive with 100 for tackling, which is their hands, and less with 0
const HOLD         := 9.0     # nearer than this is held, not parried
const HOLD_DIVING  := 14.0    # … in a dive
const HOLD_DOWN    := 0.45    # seconds on the ground with a ball held in a dive, and safe
const HIGH         := 14.0    # a ball above this (arc px) is dived for at full height
const READ_STEP    := 1.0 / 30.0   # they follow its way ahead in steps of this many seconds …
const READ_STEPS   := 90      # … and this many of them
const CATCH_HEIGHT := PitchGeometry.CROSSBAR_HEIGHT - 4.0   # they go to where it has dropped to this …
const JUMP_HEIGHT  := PitchGeometry.CROSSBAR_HEIGHT + 12.0  # … and on the line, reach up to one dropping under the bar
const LINE_GAP     := 10.0    # px in front of the line, as near to it as anybody gets
const READ_CURL    := 0.7     # share of a shot's bend they see coming, so a curler can still fool them a little

const FAR_SHOT     := 250.0   # px from goal past which a shot is saved for being too far out

# At a penalty there is no time to react, so they go one way as it is struck, or stay. It is a guess: nothing
# tells them which way the taker is aiming.
const GUESS_STAY   := 0.3     # chance that they don't go before they have seen it
const GUESS_TIME   := 0.06    # seconds after the kick that they go. Any later and they never leave the middle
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


const READ_RANGE   := 330.0   # px from goal within which a shot being lined up is a threat


## Where to stand for a ball at `ball_pos`: closing the angle, with as much to cover on one side as the other.
## That is the line that halves the angle between the posts, which is nearer the near post from out wide.
static func guard_spot(ball_pos: Vector2, goal_x: float) -> Vector2:
	var left := ball_pos.distance_to(Vector2(goal_x, -PitchGeometry.GOAL_HW))
	var right := ball_pos.distance_to(Vector2(goal_x, PitchGeometry.GOAL_HW))
	var centre := Vector2(goal_x, PitchGeometry.GOAL_HW * (left - right) / (left + right))
	var to_ball := ball_pos - centre
	var out := lerpf(GUARD_RADIUS, GUARD_DEEP, clampf(inverse_lerp(GUARD_NEAR, GUARD_FAR, to_ball.length()), 0.0, 1.0))
	var spot := to_ball.limit_length(minf(out, to_ball.length() * 0.5))
	var infield := -signf(goal_x)
	return Vector2(goal_x + infield * maxf(spot.x * infield, GUARD_MIN_X),
			clampf(centre.y + spot.y, -GUARD_MAX_Y, GUARD_MAX_Y))


## How fast they go to where they should stand, `gap` px away.
static func guard_speed(gap: float) -> float:
	return GUARD_SPEED if gap <= GUARD_LOST else SPEED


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


## Where `keeper` can best meet a shot at the goal at `goal_x`, and the seconds until the ball is there, as
## (x, y, time): the nearest point to them on its way that is low enough to reach. `drift` is what pushes it
## sideways. The time is negative once it has gone past.
static func meeting_point(keeper: Vector2, pos: Vector2, vel: Vector2, height: float, vertical_speed: float,
		drift: Vector2, goal_x: float) -> Vector3:
	var line := absf(goal_x) - LINE_GAP
	var best := Vector3(pos.x, pos.y, -1.0)
	var nearest := INF
	var from := pos
	var push := drift * READ_CURL
	for step in range(1, READ_STEPS + 1):
		var t := step * READ_STEP
		var at := pos + vel * t + 0.5 * push * t * t
		var is_last := absf(at.x) >= line
		if is_last and absf(from.x) < line:
			at = from.lerp(at, inverse_lerp(absf(from.x), absf(at.x), line))
		if is_last or height + vertical_speed * t - 0.5 * BallPhysics.GRAVITY * t * t <= CATCH_HEIGHT:
			var point := Geometry2D.get_closest_point_to_segment(keeper, from, at)
			var gap := point.distance_squared_to(keeper)
			if gap < nearest:
				nearest = gap
				var time := t - READ_STEP * (1.0 - from.distance_to(point) / maxf(from.distance_to(at), 0.001))
				best = Vector3(point.x, point.y, time if point != pos else -1.0)
		if is_last:
			break
		from = at
	return best


## The velocity of a dive to `meeting`, or ZERO if it is too early or the ball is coming near enough to
## stop standing.
static func dive(keeper: Vector2, meeting: Vector3) -> Vector2:
	var across := Vector2(meeting.x, meeting.y) - keeper
	if meeting.z < 0.0 or meeting.z > DIVE_LEAD or across.length() <= SURE:
		return Vector2.ZERO
	var slowed := (1.0 - exp(-DIVE_DRAG * maxf(meeting.z, 0.02))) / DIVE_DRAG
	return across.normalized() * minf(DIVE_SPEED, across.length() / slowed)


## px by which a shot from `from` at `aim` on the goal line, at `speed`, would get past a keeper standing at `keeper`.
## Below 0 they get there. For an AI to judge whether a goal is on.
static func beaten_by(keeper: Vector2, from: Vector2, aim: Vector2, speed: float) -> float:
	var dir := from.direction_to(aim)
	var along := (keeper - from).dot(dir)
	if along <= 0.0:
		return INF   # they have gone round them
	var spare := maxf(along / speed - REACTION, 0.0)
	return (from + dir * along).distance_to(keeper) - reach(50.0, spare) \
			- DIVE_SPEED * (1.0 - exp(-DIVE_DRAG * spare)) / DIVE_DRAG


## Which way a keeper goes for a penalty: -1 or 1 along the goal line, or 0 to wait and see.
static func guess(rng: RandomNumberGenerator) -> float:
	var roll := rng.randf()
	return 0.0 if roll < GUESS_STAY else -1.0 if roll < (1.0 + GUESS_STAY) * 0.5 else 1.0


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


## How near a ball has to pass to be stopped: always the same for the same keeper, so a shot either beats them or
## doesn't. `skill` is their tackling, which for a keeper is their hands. `spent` is the seconds since they dived,
## below 0 if they haven't, and `is_behind` a ball going past on the side they dived away from.
static func reach(skill: float, spent: float, is_behind := false) -> float:
	if spent < 0.0 or is_behind:
		return HANDS
	return lerpf(HANDS, ARMS + (skill - 50.0) / 50.0 * SAVE_SKILL, clampf(spent / ARMS_OUT, 0.0, 1.0))


## True if a ball at `ball_pos` goes past behind a keeper who dived with `way`.
static func is_behind(keeper: Vector2, ball_pos: Vector2, way: Vector2) -> bool:
	return (ball_pos - keeper).y * way.y < 0.0


## True if a keeper can get to a ball at this height (arc px): one dropping in under the bar is jumped for.
static func is_in_reach_up(height: float, drops_in: bool) -> bool:
	return height <= (JUMP_HEIGHT if drops_in else PitchGeometry.CROSSBAR_HEIGHT)


## The velocity of a dive told to go the way of `steer`: across the line of a ball coming from
## `ball_pos`, or ZERO if it is steered straight at the ball or away from it.
static func dive_by_hand(keeper: Vector2, ball_pos: Vector2, steer: Vector2) -> Vector2:
	var across := keeper.direction_to(ball_pos).orthogonal()
	var side := across.dot(steer)
	return across * signf(side) * HAND_SPEED if absf(side) > 0.3 else Vector2.ZERO


## How near a ball has to pass to be saved `spent` seconds into a dive by hand.
static func hand_reach(skill: float, spent: float) -> float:
	return HAND_STRETCH + (skill - 50.0) / 50.0 * HAND_SKILL if spent <= HAND_FRESH else HANDS


## Why a shot from `distance` px was saved, in words for whoever took it. `height` is the ball's as it got there.
static func why_saved(distance: float, is_diving: bool, height: float) -> String:
	if distance > FAR_SHOT:
		return "Saved! They had time to read it"
	if is_diving:
		return "Saved! Go nearer the post"
	return "Saved! Too close to the keeper" if height <= HIGH else "Saved! Keep it low"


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
