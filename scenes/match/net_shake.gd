class_name NetShake
extends RefCounted
## NetShake — how far a goal's net is pushed out by a ball that hit it, and how it settles.
## PRESENTATION ONLY.

const LASTS := 1.6       # seconds
const PUSH := 19.0       # flat px at the spot that was hit, for the hardest shot
const REACH := 24.0      # px around that spot that go with it
const RIPPLE := 3.5      # px the rest of the net shakes

var _spot := Vector2.ZERO      # across the goal, and height
var _way := Vector2.RIGHT      # on the flat pitch
var _strength := 0.0
var _age := INF


## A ball hit the net at `spot` (across the goal, height), going `way`, `strength` 0 to 1.
func hit(spot: Vector2, way: Vector2, strength: float) -> void:
	_spot = spot
	_way = way
	_strength = strength
	_age = 0.0


func advance(delta: float) -> void:
	_age += delta


func is_moving() -> bool:
	return _age < LASTS


## How far the net has moved at `y` across the goal and `z` up.
func at(y: float, z: float) -> Vector2:
	if not is_moving() or z <= 0.0:
		return Vector2.ZERO
	var tied := 0.45 if z >= PitchGeometry.CROSSBAR_HEIGHT else 1.0   # to the frame, along the top
	var away := Vector2(y, z).distance_to(_spot)
	var fade := exp(-3.0 * _age) * (1.0 - _age / LASTS)
	var bulge := minf(_age / 0.07, 1.0) * cos(9.0 * _age) * exp(-pow(away / REACH, 2.0)) * PUSH
	var ripple := sin(26.0 * _age - away * 0.12) * RIPPLE
	return _way * (bulge + ripple) * fade * tied * _strength
