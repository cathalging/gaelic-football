class_name SaveDrill
extends Drill
## Keep out a shot at goal, as somebody who plays as a goalkeeper does.

const DRAWS_BACK := 0.9    # seconds before the shooter starts to charge the shot

var _foe: AIPlayer = null
var _struck_at := -1.0


func _init() -> void:
	id = &"save_shot"
	title = "Save a shot"
	aim = "Keep the ball out of the net"
	hint = "Steer to the side it is going, and press {tackle} to dive"
	how = [
		"Stand between the ball and the middle of your goal. A step towards the shooter leaves them less to aim at.",
		"When the shot comes, steer up or down to the side it is going and press {tackle} to dive. A ring shows where it will pass.",
		"You can hold {tackle} first and then pick the side.",
		"Go the right way in time and you stop whatever you can reach. A ball straight at you needs no dive.",
		"This is how you save in a Player Career as a goalkeeper. In other matches the keeper dives by themselves.",
	]


func set_up() -> void:
	ground.field([1], [14])
	_foe = ground.away(14)
	_struck_at = -1.0
	ground.trainee.learns_saving = true
	var goal := Vector2(-PitchGeometry.HALF_LENGTH, 0.0)
	var from := _around(goal + Vector2(200.0, 0.0), Vector2(40.0, 90.0))
	ground.place(_foe, from)
	ground.hold(_foe)
	ground.give_ball(_foe)
	ground.place(ground.trainee, Goalkeeping.guard_spot(from, goal.x))
	ground.face_goal(_foe)


func step(_delta: float) -> void:
	ground.trainee.reset_tackle_chance()   # this one is only about the save
	if _struck_at < 0.0:
		if elapsed >= DRAWS_BACK and _foe.is_carrying:
			ground.shoot_low(_foe, elapsed - DRAWS_BACK)
	elif not ground.is_shot():
		ground.succeed("Saved!")
		return
	var spot := ground.trainee.place_to_be() if _struck_at >= 0.0 or _foe.shows_side(_foe.difficulty.tackle_warning) \
			else Vector2.INF
	ground.point_at(spot)


func on_struck(by: AIPlayer, _kind: StringName) -> void:
	if by == _foe:
		_struck_at = elapsed


func on_gathered(by: AIPlayer) -> void:
	if by == ground.trainee and _struck_at >= 0.0:
		ground.succeed("Saved!")
	elif by == ground.trainee:
		ground.try_again("Good tackle. This time let them shoot, and save it")


func on_score(_by_us: bool, _is_goal: bool) -> void:
	ground.fail("Goal. Steer to the side it is going and press {tackle}" if not ground.trainee.is_down()
			else "Goal. Dive to the side that the ball is going")


func on_out() -> void:
	if ground.is_shot():
		ground.try_again("Wide. Go again")
	else:
		ground.succeed("Round the post!")
