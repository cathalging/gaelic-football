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
const WIDE      := &"wide"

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
## Where the ball is when this ends: stopped, or just out of play.
var end := Vector2.ZERO
## True if the ball leaves the pitch before it stops, scores included.
var goes_out := false
## What a shot that goes out would be, if the keeper doesn't stop it: GOAL, POINT or WIDE.
## Empty for a pass, or a shot that stops short.
var result: StringName = &""

var _tick := 1.0 / 60.0


## The launch values BallPhysics gives this kind of kick.
static func launch(kind: StringName, direction: Vector2, power: float) -> Dictionary:
	match kind:
		HAND_PASS: return BallPhysics.hand_pass(direction, power)
		KICK_PASS: return BallPhysics.kick_pass(direction, power)
		GOAL:      return BallPhysics.shot(direction, power, true)
		_:         return BallPhysics.shot(direction, power, false)


## Follow a ball that is at `pos` and `height`, moving at `velocity` and `vertical_speed`.
## `tick` is the physics step. Only a shot (`is_shot`) gets a `result`.
static func run(pos: Vector2, velocity: Vector2, height: float, vertical_speed: float,
		wind: Vector2, tick: float, is_shot: bool = false) -> KickForecast:
	var f := KickForecast.new()
	f._tick = tick
	f.flight.append(Vector3(pos.x, pos.y, height))
	var steps_left := int(MAX_SECONDS / tick)
	while height > 0.0 and steps_left > 0:
		steps_left -= 1
		var from := pos
		var from_height := height
		velocity += wind * tick
		pos += velocity * tick
		vertical_speed -= BallPhysics.GRAVITY * tick
		height = maxf(0.0, height + vertical_speed * tick)
		f.flight.append(Vector3(pos.x, pos.y, height))
		if Referee.is_out(pos):
			f.goes_out = true
			if is_shot:
				f.result = _shot_result(from, from_height, pos, height)
			break
	f.landing = pos
	f.landing_height = height
	f.end = pos
	if f.goes_out:
		return f
	while velocity != Vector2.ZERO and steps_left > 0:
		steps_left -= 1
		velocity = BallPhysics.ground_friction_step(velocity, tick)
		var from := pos
		pos += velocity * tick
		f.end = pos
		if Referee.is_out(pos):
			f.goes_out = true
			if is_shot:
				f.result = _shot_result(from, 0.0, pos, 0.0)
			break
		f.roll.append(pos)
	return f


static func _shot_result(from: Vector2, from_height: float, to: Vector2, to_height: float) -> StringName:
	var verdict := Referee.scoring_verdict(from, from_height, to, to_height)
	if not verdict["scored"]:
		return WIDE
	return GOAL if verdict["is_goal"] else POINT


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
