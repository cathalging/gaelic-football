class_name KickForecast
extends RefCounted
## KickForecast — where a ball will fly, land, roll and be gathered, worked out ahead of
## time. Pure and node-free.
##
## It holds no numbers of its own: launches, gravity and friction all come from BallPhysics
## and are stepped exactly as Ball steps a live ball, so retuning the ball retunes this.

## Kinds of kick a player can be about to make.
const HAND_PASS := &"hand_pass"
const KICK_PASS := &"kick_pass"
const POINT     := &"point"
const GOAL      := &"goal"

const MAX_SECONDS := 8.0   # safety stop; no kick stays in play this long
const REACH_STEP  := 3     # check who reaches the ball every this many ticks of the roll

## Ball positions in the air, one per physics tick, as (x, y, height). Starts at the kick.
var flight := PackedVector3Array()
## Ball positions on the ground after landing, one per physics tick, until it stops.
var roll := PackedVector2Array()
## Where the ball first comes down, or where it leaves play if that happens first.
var landing := Vector2.ZERO
## The ball's height at `landing`: 0 on the ground, more if it leaves play in the air.
var landing_height := 0.0
## True if the ball leaves the pitch before it stops, scores included.
var goes_out := false

var _tick := 1.0 / 60.0


## The launch values BallPhysics gives this kind of kick.
static func launch(kind: StringName, direction: Vector2, power: float) -> Dictionary:
	match kind:
		HAND_PASS: return BallPhysics.hand_pass(direction, power)
		KICK_PASS: return BallPhysics.kick_pass(direction, power)
		GOAL:      return BallPhysics.shot(direction, power, true)
		_:         return BallPhysics.shot(direction, power, false)


## Follow a ball that is at `pos` and `height`, moving at `velocity` and `vertical_speed`.
## `tick` is the physics step. A shot (`is_shot`) ends at the end line even between the posts,
## because the height it crosses at is what counts.
static func run(pos: Vector2, velocity: Vector2, height: float, vertical_speed: float,
		wind: Vector2, tick: float, is_shot: bool = false) -> KickForecast:
	var f := KickForecast.new()
	f._tick = tick
	f.flight.append(Vector3(pos.x, pos.y, height))
	var steps_left := int(MAX_SECONDS / tick)
	while height > 0.0 and steps_left > 0:
		steps_left -= 1
		velocity += wind * tick
		pos += velocity * tick
		vertical_speed -= BallPhysics.GRAVITY * tick
		height = maxf(0.0, height + vertical_speed * tick)
		f.flight.append(Vector3(pos.x, pos.y, height))
		if is_out(pos) or (is_shot and absf(pos.x) > PitchGeometry.HALF_LENGTH):
			f.goes_out = true
			break
	f.landing = pos
	f.landing_height = height
	if f.goes_out:
		return f
	while velocity != Vector2.ZERO and steps_left > 0:
		steps_left -= 1
		velocity = BallPhysics.ground_friction_step(velocity, tick)
		pos += velocity * tick
		if is_out(pos):
			f.goes_out = true
			break
		f.roll.append(pos)
	return f


## True once a ball at `pos` is out of play: over a sideline, or over an end line outside
## the goal.
static func is_out(pos: Vector2) -> bool:
	return absf(pos.y) > PitchGeometry.HALF_WIDTH \
			or (absf(pos.x) > PitchGeometry.HALF_LENGTH and absf(pos.y) >= PitchGeometry.GOAL_HW)


## Index of the player likely to gather the ball: the first who could have run to within
## `reach` of it once it is down. `speeds` are their running speeds, in the same order as
## `positions`. -1 if nobody gets there before it stops or goes out.
func first_to_ball(positions: PackedVector2Array, speeds: PackedFloat32Array, reach: float) -> int:
	for step in range(0, roll.size(), REACH_STEP):
		var seconds := (flight.size() + step) * _tick
		var best := -1
		var best_spare := 0.0
		for i in positions.size():
			var spare := reach + speeds[i] * seconds - positions[i].distance_to(roll[step])
			if spare > best_spare:
				best_spare = spare
				best = i
		if best != -1:
			return best
	return -1
