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
	title = "Solo and bounce"
	aim = "Run the ball to the ring, with a solo and a bounce on the way"
	hint = "{solo} to solo, {bounce} to bounce once. Do one before the four dots fill"
	how = [
		"The dots over your player count your steps. After four without a solo or a bounce, it is a free to the other side.",
		"Press {solo} to solo: as often as you like, but it slows you for a moment.",
		"Press {bounce} to bounce: it doesn't slow you, but you only get one until you give the ball away.",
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
		if me.has_bounced and not _has_bounced:
			_has_bounced = true
		else:
			_has_soloed = true
	_last_steps = me.steps_taken
	if me.global_position.distance_to(_ring) > NEAR:
		return
	if _has_soloed and _has_bounced:
		ground.succeed("Well carried!")
	else:
		ground.try_again("You got there. Now use a %s too" % ("bounce" if _has_soloed else "solo"))


func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	ground.fail("Keep the ball this time")


func on_foul(_by_us: bool) -> void:
	ground.fail("Too many steps!")
