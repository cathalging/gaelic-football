class_name CarryDrill
extends Drill
## Run with the ball without taking too many steps.

const DISTANCE := 620.0
const NEAR := 40.0   # px from the ring that counts as there

var _ring := Vector2.ZERO
var _last_steps := 0.0
var _has_soloed := false
var _has_bounced := false


func _init() -> void:
	id = &"carry"
	title = "Hop and solo"
	aim = "Run the ball to the ring, with a hop and a solo on the way"
	hint = "{solo} to hop, and again to solo. Press it by the time the four dots fill"
	how = [
		"The dots over your player count your steps. You are allowed four, so with all four dots red, the next step is a free to the other side.",
		"Steps only count when you are properly running: not standing, jogging or charging a kick.",
		"Press {solo} to play the ball back to yourself and start the count again, as often as you like.",
		"It takes turns: first a hop, which costs nothing, then a solo, which slows you for a moment.",
	]


func set_up() -> void:
	ground.field([11], [])
	var from := _around(Vector2(-DISTANCE * 0.5, 0.0), Vector2(20.0, 160.0))
	_ring = from + Vector2(DISTANCE, ground.rng.randf_range(-90.0, 90.0))
	ground.place(ground.trainee, from)
	ground.give_ball(ground.trainee)
	ground.point_at(_ring)
	_last_steps = 0.0
	_has_soloed = false
	_has_bounced = false


func step(_delta: float) -> void:
	var me := ground.trainee
	if not me.is_carrying:
		return
	if me.steps_taken < _last_steps:
		if me.has_bounced:
			_has_bounced = true
		else:
			_has_soloed = true
	_last_steps = me.steps_taken
	if me.global_position.distance_to(_ring) > NEAR:
		return
	if _has_soloed and _has_bounced:
		ground.succeed("Well carried!")
	else:
		ground.try_again("You got there. Now fit in a hop and a solo: press it twice")


func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	ground.fail("Keep the ball this time")


func on_foul(_by_us: bool) -> void:
	ground.fail("Too many steps!")
