class_name DashDrill
extends Drill
## Beat a defender with a dash.

const PAST := 45.0   # px beyond the defender that counts as past them

var _foe: AIPlayer = null
var _from := Vector2.ZERO


func _init() -> void:
	id = &"dash"
	title = "Dash past a defender"
	aim = "Take the ball past the defender"
	hint = "Run at them, and press {sprint} when they glow red with a !"
	how = [
		"Run at them with {move}. When they glow red with a !, their tackle is coming.",
		"Press {sprint} then, and you dash around them before it lands.",
		"A dash uses one block of the bar at your feet, which refills by itself. With no green block left the dash is weaker.",
	]


func set_up() -> void:
	ground.field([11], [6])
	_foe = ground.away(6)
	_from = _around(Vector2(-60.0, 0.0), Vector2(40.0, 140.0))
	ground.place(ground.trainee, _from)
	ground.place(_foe, _from + Vector2(95.0, ground.rng.randf_range(-20.0, 20.0)), Vector2.LEFT)
	ground.give_ball(ground.trainee)


func step(_delta: float) -> void:
	var me := ground.trainee
	if me.is_carrying and me.global_position.x > _foe.global_position.x + PAST \
			and me.global_position.x > _from.x + 120.0:
		ground.succeed("Beat your man!")
	elif not me.is_carrying and elapsed > 0.2:
		ground.fail("They got the ball. Dash when they glow red")


func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	ground.fail("Keep the ball and take them on")


func on_foul(by_us: bool) -> void:
	if by_us:
		ground.fail("Too many steps! Solo with {solo}")
	else:
		super(by_us)
