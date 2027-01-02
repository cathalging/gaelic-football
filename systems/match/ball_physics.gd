class_name BallPhysics
extends RefCounted
## BallPhysics — the ball's flight as pure, node-free maths (the ball half of the
## "simulation ≠ presentation" split — see CLAUDE.md). Ground friction, the gravity
## arc, the steady wind drift and every kick's launch profile live here as static
## functions and constants. The Ball node (scenes/match/ball.gd) integrates a live
## ball through these each physics frame and a headless MatchEngine.simulate() steps
## its own ball the same way, so a played and a simulated ball fly identically.
##
## Fully deterministic: pure maths, no randomness, no nodes, no wall-clock. The launch
## profiles are the single source of truth for how far/high each kick travels, so the
## Ball's release_* methods, the live landing-marker prediction and the sim all agree.

# The pace of the ball. To make it faster or slower without changing how far any kick
# goes, scale every speed (and H_FRICTION) by k, and GRAVITY, GROUND_DECEL and WIND_MAX
# by k².

# ── Ground physics (a loose ball rolling to rest) ─────────────────────────────────
## Rolling resistance: a FREE ball bleeds speed at H_FRICTION × current speed, plus a
## small constant floor so it always comes to a definite stop rather than creeping.
const H_FRICTION    := 3.4
const GROUND_DECEL  := 17.0   # constant px/s² floor added to the friction each step

# ── Arc physics (a ball in flight) ────────────────────────────────────────────────
## Downward acceleration on the height scalar (px/s²). Gentle, so shots hang and carry
## over the line. Height is a separate scalar that never moves the 2D world position —
## it only decides arc/landing and (in the live view) the draw lift.
const GRAVITY := 315.0

# ── Launch profiles ───────────────────────────────────────────────────────────────
# Each kick maps power (0..1) to a flat speed, an initial vertical (arc) speed and a
# starting height. These were the magic numbers inside Ball.release_*; centralised here
# so the node, the landing prediction and the sim share one definition of every kick.

# Hand pass — short, flat and quick: about as fast off the hand as a full kick pass, over a
# fraction of the distance. Min kept low so a close pass drops to a nearby player.
const HAND_PASS_SPEED_MIN := 90.0
const HAND_PASS_SPEED_MAX := 620.0
const HAND_PASS_V0        := 12.0   # tiny loft so it reads as airborne
const HAND_PASS_H0        := 6.0

# Kicked pass — the longest kick there is, so that nobody needs the shoot button for distance. Flat and
# quick up to KICK_PASS_LOFT_FROM, which is where the amber begins to bite, and from there it is hoisted higher
# and farther, to hang over midfield from a kickout.
# Its minimum profile overlaps the end of a hand-pass range, so target-aware AI can
# choose any ordinary passing distance without a dead zone that always overshoots.
const KICK_PASS_SPEED_MIN := 240.0
const KICK_PASS_SPEED_MAX := 675.0
const KICK_PASS_V0_MIN    := 75.0
const KICK_PASS_V0_MAX    := 150.0
const KICK_PASS_H0        := 5.0
const KICK_PASS_LOFT_FROM := 0.8     # power
const KICK_PASS_LONG_SPEED := 540.0  # at full power
const KICK_PASS_LONG_V0    := 290.0

# Point attempt — lofted so it clears the bar and can't be charged down low.
const POINT_SPEED_MIN := 270.0
const POINT_SPEED_MAX := 540.0
const POINT_V0_MIN    := 180.0
const POINT_V0_MAX    := 345.0
const POINT_H0        := 5.0

# Goal attempt — driven in low and hard, where a defender in front can block it (BlockRules).
const GOAL_SPEED_MIN := 405.0
const GOAL_SPEED_MAX := 615.0
const GOAL_V0_MIN    := 37.5
const GOAL_V0_MAX    := 90.0
const GOAL_H0        := 4.0


## One ground-friction step for a FREE ball: bleed `velocity` toward rest by the
## speed-proportional friction plus the constant floor. Returns the new velocity.
static func ground_friction_step(velocity: Vector2, delta: float) -> Vector2:
	var speed := velocity.length()
	return velocity.move_toward(Vector2.ZERO, H_FRICTION * speed * delta + GROUND_DECEL * delta)


## Launch values for a hand pass along `direction` (unit) at `power` (0..1):
## {velocity, vertical_speed, height}.
static func hand_pass(direction: Vector2, power: float) -> Dictionary:
	return {
		"velocity":       direction * lerpf(HAND_PASS_SPEED_MIN, HAND_PASS_SPEED_MAX, power),
		"vertical_speed": HAND_PASS_V0,
		"height":         HAND_PASS_H0,
	}


## The horizontal range of a hand pass at `power`. The arc is fixed, so the
## duration is fixed too; this exposes the actual landing distance rather than
## making callers guess from the launch speed.
static func hand_pass_distance(power: float) -> float:
	var speed := lerpf(HAND_PASS_SPEED_MIN, HAND_PASS_SPEED_MAX, clampf(power, 0.0, 1.0))
	return speed * time_of_flight(HAND_PASS_H0, HAND_PASS_V0)


## Pick the hand-pass power that lands as close as possible to `distance`.
## This is intentionally clamped: a receiver farther than the full-power range
## needs a kick pass, rather than a pass which dies well short of them.
static func hand_pass_power_for_distance(distance: float) -> float:
	var flight := time_of_flight(HAND_PASS_H0, HAND_PASS_V0)
	var speed := clampf(distance / flight, HAND_PASS_SPEED_MIN, HAND_PASS_SPEED_MAX)
	return inverse_lerp(HAND_PASS_SPEED_MIN, HAND_PASS_SPEED_MAX, speed)


## The horizontal range of a kick pass at `power`.
static func kick_pass_distance(power: float) -> float:
	var p := clampf(power, 0.0, 1.0)
	return _kick_pass_speed(p) * time_of_flight(KICK_PASS_H0, _kick_pass_v0(p))


static func _kick_pass_speed(power: float) -> float:
	if power <= KICK_PASS_LOFT_FROM:
		return lerpf(KICK_PASS_SPEED_MIN, KICK_PASS_SPEED_MAX, power / KICK_PASS_LOFT_FROM)
	return lerpf(KICK_PASS_SPEED_MAX, KICK_PASS_LONG_SPEED, inverse_lerp(KICK_PASS_LOFT_FROM, 1.0, power))


static func _kick_pass_v0(power: float) -> float:
	if power <= KICK_PASS_LOFT_FROM:
		return lerpf(KICK_PASS_V0_MIN, KICK_PASS_V0_MAX, power / KICK_PASS_LOFT_FROM)
	return lerpf(KICK_PASS_V0_MAX, KICK_PASS_LONG_V0, inverse_lerp(KICK_PASS_LOFT_FROM, 1.0, power))


## Choose a kick-pass power by solving its range curve. It is monotonic, so a
## small fixed bisection is deterministic and avoids a magic distance/power ratio.
static func kick_pass_power_for_distance(distance: float) -> float:
	var low := 0.0
	var high := 1.0
	for _i in 8:
		var mid := (low + high) * 0.5
		if kick_pass_distance(mid) < distance:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


## Seconds a kick pass at `power` is in the air.
static func kick_pass_time(power: float) -> float:
	return time_of_flight(KICK_PASS_H0, _kick_pass_v0(power))


## Seconds an AI's pass takes to come down `distance` away: by hand if it can reach, else kicked.
static func pass_time(distance: float) -> float:
	if distance <= hand_pass_distance(1.0):
		return time_of_flight(HAND_PASS_H0, HAND_PASS_V0)
	return time_of_flight(KICK_PASS_H0, _kick_pass_v0(kick_pass_power_for_distance(distance)))


## Launch values for a kicked pass along `direction` (unit) at `power` (0..1).
static func kick_pass(direction: Vector2, power: float) -> Dictionary:
	return {
		"velocity":       direction * _kick_pass_speed(power),
		"vertical_speed": _kick_pass_v0(power),
		"height":         KICK_PASS_H0,
	}


## How fast a low shot at goal leaves the foot.
static func goal_speed(power: float) -> float:
	return lerpf(GOAL_SPEED_MIN, GOAL_SPEED_MAX, power)


## Launch values for a charged shot along `direction` (unit) at `power` (0..1).
## `is_goal` drives the flat/low goal arc; otherwise a lofted point attempt.
static func shot(direction: Vector2, power: float, is_goal: bool) -> Dictionary:
	if is_goal:
		return {
			"velocity":       direction * goal_speed(power),
			"vertical_speed": lerpf(GOAL_V0_MIN, GOAL_V0_MAX, power),
			"height":         GOAL_H0,
		}
	return {
		"velocity":       direction * lerpf(POINT_SPEED_MIN, POINT_SPEED_MAX, power),
		"vertical_speed": lerpf(POINT_V0_MIN, POINT_V0_MAX, power),
		"height":         POINT_H0,
	}


## Seconds a ball launched at height `h0` with initial vertical speed `v0` stays in
## the air, i.e. the positive root of h0 + v0·t − ½g·t² = 0.
static func time_of_flight(h0: float, v0: float) -> float:
	return (v0 + sqrt(v0 * v0 + 2.0 * GRAVITY * h0)) / GRAVITY


## Closed-form landing point of a ball launched from `pos` with flat velocity `vel`,
## starting height `h0` / vertical speed `v0`, drifting on steady `wind`. Mirrors the
## per-frame FLYING integration, so the marker and the sim agree on where it comes down.
static func landing_point(pos: Vector2, vel: Vector2, wind: Vector2, h0: float, v0: float) -> Vector2:
	var t := time_of_flight(h0, v0)
	return pos + vel * t + 0.5 * wind * t * t
