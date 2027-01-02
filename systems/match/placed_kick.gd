class_name PlacedKick
extends RefCounted
## PlacedKick — how a person passes from a free, a 45, a sideline ball or a kickout. They put a crosshair where
## they want the ball, then hold the button: the kick reaches steadily farther, past the crosshair too, and goes as
## far as it has got when they let go. Pure and node-free, so that a guest's computer can show the same kick.
##
## Shots at goal from a restart, and everything in open play, don't use it.

const MOVE_SPEED := 620.0    # px/s the crosshair moves with a stick pushed all the way
const REACH_SPEED := 560.0   # px/s the kick reaches farther while the button is held
const FORGIVES := 36.0       # px short of the crosshair or past it that still count as on it
const STARTS_AT := 420.0     # px from the ball, towards their goal
const GOAL_ROOM := 120.0     # … but no nearer that goal than this
const EDGE := 15.0           # px inside the lines that a stick can take the crosshair


## Where the crosshair is as the kick is given.
static func start(ball_spot: Vector2, goal: Vector2) -> Vector2:
	return ball_spot.move_toward(goal, clampf(ball_spot.distance_to(goal) - GOAL_ROOM, 1.0, STARTS_AT))


## The crosshair after a stick has pushed it along `steer` for `delta` seconds.
static func move(crosshair: Vector2, steer: Vector2, delta: float) -> Vector2:
	var edge := Vector2(PitchGeometry.HALF_LENGTH - EDGE, PitchGeometry.HALF_WIDTH - EDGE)
	return (crosshair + steer * steer.length() * MOVE_SPEED * delta).clamp(-edge, edge)


static func shortest() -> float:
	return BallPhysics.kick_pass_distance(0.0)


static func longest() -> float:
	return BallPhysics.kick_pass_distance(1.0)


## How far the kick goes once it has been charged for `seconds`. `least` is the shortest it can be and `wanted` how
## far off the crosshair is.
static func reach(seconds: float, least: float, wanted: float) -> float:
	var out := minf(least + REACH_SPEED * maxf(seconds, 0.0), longest())
	return wanted if absf(out - wanted) <= FORGIVES else out


## The {dir, power} that brings the ball down `distance` px away along `way`, allowing for the wind.
static func to_land(way: Vector2, distance: float, wind: Vector2) -> Dictionary:
	var spot := way * distance
	var aimed := spot
	var power := 0.0
	for i in 4:   # the time in the air depends on the distance and the other way round
		power = BallPhysics.kick_pass_power_for_distance(aimed.length())
		var seconds := BallPhysics.kick_pass_time(power)
		aimed = spot - wind * 0.5 * seconds * seconds
	return {"dir": aimed.normalized(), "power": power}
