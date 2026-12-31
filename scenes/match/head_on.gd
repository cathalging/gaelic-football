class_name HeadOn
extends RefCounted
## HeadOn — the view of a penalty, from behind the kicker and facing the goal: where a spot of the flat pitch is
## on screen in it. PRESENTATION ONLY, as PitchProjection is for the rest of the match.
##
## Points are in units of a screen 480 across, with 0 in the middle, 0 at the top, and UNIT screen px to
## each. Left and right are as the kicker has them, so the flat y runs across, one way at one end of
## the pitch and the other way at the other.

const UNIT := 4.0            # canvas px to a unit
const BEHIND := 240.0        # flat px from the camera to the penalty spot …
const ABOVE := 100.0         # … and how high it is, so that the taker doesn't hide the goalkeeper
const HORIZON := -12.0       # units down the screen
const FOCUS := 530.0         # how much it is zoomed in
const NEAREST := 40.0        # flat px in front of the camera that something has to be

## Which goal it is: 1 for the one at the right of the usual view, -1 for the left.
var end := 1.0


func _init(which_end: float) -> void:
	end = which_end


## How far in front of the camera a flat spot is.
func depth(at: Vector2) -> float:
	return at.x * end - (PitchGeometry.HALF_LENGTH - Referee.PENALTY_DIST) + BEHIND


## Units to a flat px at `at`.
func scale_at(at: Vector2) -> float:
	return FOCUS / maxf(depth(at), NEAREST)


## Where a flat spot is, `height` px above the ground.
func spot(at: Vector2, height := 0.0) -> Vector2:
	var size := scale_at(at)
	return Vector2(at.y * end * size, HORIZON + (ABOVE - height * PitchProjection.Z_GAIN) * size)


## The flat spot on the goal line under `across` units from the middle.
func on_goal_line(across: float) -> Vector2:
	var line := Vector2(end * PitchGeometry.HALF_LENGTH, 0.0)
	return Vector2(line.x, across / scale_at(line) * end)


## Which way a stick pushed `way` on screen points on the flat pitch.
func turned(way: Vector2) -> Vector2:
	return Vector2(-way.y, way.x) * end


## The direction, out of PlayerFrames.DIRECTIONS, to draw somebody who faces `direction` on the flat pitch.
func direction(flat: int) -> int:
	return posmod(flat - 2 * int(end), PlayerFrames.DIRECTIONS)
