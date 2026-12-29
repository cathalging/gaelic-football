class_name StepMotion
extends RefCounted
## StepMotion — where to draw something that the match moves in steps. PRESENTATION ONLY.
##
## The match goes 60 steps a second, but a screen can show 120 or 144 pictures, and they never quite keep time
## with each other. Drawn where it is after the last step, a player stands still for some pictures and jumps
## for others. So they are drawn on the way from the step before to the last one, up to one step late.
## Nothing in the match may ask where that is.

const JUMP := 40.0   # flat px in one step that is a new place and not a move

var _from := Vector3.ZERO    # x and y on the flat pitch, and the height
var _to := Vector3.ZERO


## It is at `spot` after this step.
func step_to(spot: Vector2, height := 0.0) -> void:
	_from = _to
	_to = Vector3(spot.x, spot.y, height)
	if Vector2(_from.x, _from.y).distance_to(spot) > JUMP:
		_from = _to


## It is at `spot` now, without having moved there.
func put_at(spot: Vector2, height := 0.0) -> void:
	_to = Vector3(spot.x, spot.y, height)
	_from = _to


## Where to draw it: x and y on the flat pitch, and the height.
func now() -> Vector3:
	return _from.lerp(_to, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


func spot() -> Vector2:
	var at := now()
	return Vector2(at.x, at.y)
