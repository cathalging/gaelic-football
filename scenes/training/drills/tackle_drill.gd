class_name TackleDrill
extends Drill
## Take the ball off somebody running at you.

const TIME_LIMIT := 12.0

var _foe: AIPlayer = null


func _init() -> void:
	id = &"tackle"
	title = "Tackle"
	aim = "Win the ball from the player running at you"
	hint = "Stay in front of them, and press {tackle} once when they flash white"
	how = [
		"Get in front of them, and a ring on them starts to fill. When it is full they flash white: press {tackle} once.",
		"Too early and you stumble. Gold, when you are late or behind them, only knocks the ball loose.",
		"The ring is fastest from straight ahead. From elsewhere they can dash out before it is full. Hold {jockey} to stay square.",
	]


func set_up() -> void:
	ground.field([6], [11])
	_foe = ground.away(11)
	var from := _around(Vector2(-120.0, 0.0), Vector2(40.0, 140.0))
	ground.place(ground.trainee, from)
	ground.place(_foe, from + Vector2(260.0, ground.rng.randf_range(-60.0, 60.0)))
	ground.isolate(_foe)   # or they would pass back to their keeper
	ground.give_ball(_foe)


func step(_delta: float) -> void:
	if elapsed > TIME_LIMIT:
		ground.fail("They held on to it")


func on_struck(by: AIPlayer, _kind: StringName) -> void:
	if by == _foe:
		ground.fail("They got it away")


func on_gathered(by: AIPlayer) -> void:
	if by == ground.trainee:
		ground.succeed("Your ball!")   # if they get a loose ball back, it is still on


func on_out() -> void:
	ground.try_again("Out of play. Go again")
