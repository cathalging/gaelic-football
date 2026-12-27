class_name SoloGoDrill
extends Drill
## Take a free by running on with the ball.

const DISTANCE := 320.0
const NEAR := 40.0   # px from the ring that counts as there
const WAIT := 6.0    # seconds to have gone in

var _ring := Vector2.ZERO


func _init() -> void:
	id = &"solo_and_go"
	title = "Solo and go"
	aim = "Take the free to yourself and run to the ring"
	goal = 3
	hint = "{solo} to take the free to yourself, then run"
	how = [
		"At a free, press {solo} instead of kicking. You play the ball to yourself and run on with it.",
		"The other side have been moved back 13 metres, and nobody can tackle you for the first few steps.",
		"Press it as soon as the whistle goes to catch them before they are set. You can't do it at a 45, a sideline ball or a kickout, or close to their goal.",
	]


func set_up() -> void:
	ground.field([11], [])
	var from := _around(Vector2(-60.0, 0.0), Vector2(120.0, 200.0))
	_ring = from + Vector2(DISTANCE, ground.rng.randf_range(-90.0, 90.0))
	ground.start_free(from)
	ground.point_at(_ring)


func step(_delta: float) -> void:
	if ground.trainee.is_carrying and ground.trainee.global_position.distance_to(_ring) < NEAR:
		ground.succeed("Away you go!")
	elif elapsed > WAIT and ground.trainee.is_set_piece_taker:
		ground.try_again("Press {solo} to go")


func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	ground.fail("You kicked it. Press {solo} instead")
