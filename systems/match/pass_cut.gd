class_name PassCut
extends RefCounted
## PassCut — cutting out a pass in the air, for the played match and MatchRunner alike.
##
## A flat pass (any hand pass, and a kick too low to be a HighBall) goes through nobody: an
## opponent whose hands it passes takes it, or gets a touch that knocks it loose if it is at
## the edge of their reach. It is all position, with no press and nothing rolled for, so a
## pass is safe if the way to the receiver is clear and stays clear.

const REACH       := 24.0   # px from the path of the ball that a player gets a hand to it
const CATCH_REACH := 18.0   # …and within which they hold it
const FREE_FROM   := 34.0   # px from the passer before it can be cut out, so a hand pass beats the tackler
const KICK_FREE_FROM := BlockRules.RANGE   # the same for a kick, which has to be blocked before that (BlockRules)
## A deflected ball keeps this much of its pace, and nobody can gather it for DEFLECT_SKID.
const DEFLECT_PACE := 0.35
const DEFLECT_SKID := 0.15

## Seconds an AI needs to read a pass before going for it. Difficulty scales it.
const READ_TIME := 0.2
## How soon an AI passer thinks opponents will read a pass it is weighing up. Difficulty
## scales it, so that better passers see more of the danger.
const EXPECTED_READ := 0.10
const _STEP     := 0.05     # seconds between the places on its path an AI considers


## How near `pos` the ball came, going from `from` to `to`.
static func distance_to_path(pos: Vector2, from: Vector2, to: Vector2) -> float:
	return pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, from, to))


## Which of `opponents` cuts the ball out as it goes `from` → `to`, or -1. It happens as the
## ball draws level with them, so that how near it came is known. A team-mate of the passer who
## is nearer the ball keeps them off it.
static func cut_by(opponents: PackedVector2Array, team_mates: PackedVector2Array, struck_from: Vector2,
		from: Vector2, to: Vector2, is_kick := false) -> int:
	if struck_from.distance_to(to) < (KICK_FREE_FROM if is_kick else FREE_FROM):
		return -1
	var best := REACH
	var by := -1
	for i in opponents.size():
		var d := distance_to_path(opponents[i], from, to)
		var is_level := (opponents[i] - from).dot(to - from) >= 0.0 and (opponents[i] - to).dot(to - from) <= 0.0
		if d < best and is_level:
			best = d
			by = i
	if by == -1:
		return -1
	for mate in team_mates:
		if mate.distance_to(struck_from) > FREE_FROM and distance_to_path(mate, from, to) < best:
			return -1
	return by


static func is_caught(pos: Vector2, from: Vector2, to: Vector2) -> bool:
	return distance_to_path(pos, from, to) <= CATCH_REACH


## True if one of `opponents` could cut out a pass by an AI `from` → `to`, reading it in `read`.
static func is_risky(from: Vector2, to: Vector2, opponents: Array, read: float) -> bool:
	var air_time := BallPhysics.pass_time(from.distance_to(to))
	if BallPhysics.GRAVITY * air_time * air_time / 8.0 > HighBall.MIN_PEAK:
		return false   # too high for them
	var velocity := (to - from) / air_time
	for o: Vector2 in opponents:
		if distance_to_path(o, from, to) < AIPlayer.CHASE_SPEED * air_time + CATCH_REACH \
				and meeting_point(o, AIPlayer.CHASE_SPEED, from, velocity, air_time, read).is_finite():
			return true
	return false


## The first place on a pass's path that a player at `pos` moving at `speed` can reach in time,
## or Vector2.INF. `air_time` is how long the ball has left in the air, and `read` how long they
## still need before they see it.
static func meeting_point(pos: Vector2, speed: float, ball_pos: Vector2, ball_velocity: Vector2,
		air_time: float, read: float) -> Vector2:
	var t := _STEP
	while t <= air_time:
		var spot := ball_pos + ball_velocity * t
		if pos.distance_to(spot) - CATCH_REACH <= speed * maxf(0.0, t - read):
			return spot
		t += _STEP
	return Vector2.INF
