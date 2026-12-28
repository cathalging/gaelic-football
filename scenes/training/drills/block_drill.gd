class_name BlockDrill
extends Drill
## Charge down a low shot.
##
## The one drill that tells an AI what to do: left to itself, it takes a point about half the time
## when somebody is in the way of a goal (AIBrain.shoots_through).

const DRAWS_BACK := 1.1    # seconds before the shooter starts to charge the shot
const WAIT := 1.6          # seconds after the shot

var _foe: AIPlayer = null
var _struck_at := -1.0


func _init() -> void:
	id = &"block"
	title = "Charge down a shot"
	aim = "Block the shot as it leaves the boot"
	hint = "Get in front of them, and press {tackle} once when your ring turns white"
	how = [
		"Get in front of the shooter, within a few metres, in line with the way they are facing.",
		"A ring closes on your player as they draw the leg back. Press {tackle} once when it turns white and your arms are up as the ball is struck.",
		"Just standing there stops nothing. Too early and your arms are down again, too late and the ball has gone.",
		"You can block any kick, but one for a point climbs over your hands unless you are close.",
	]


func set_up() -> void:
	ground.field([6], [14])
	_foe = ground.away(14)
	_struck_at = -1.0
	var goal := Vector2(-PitchGeometry.HALF_LENGTH, 0.0)
	var from := _around(goal + Vector2(185.0, 0.0), Vector2(10.0, 90.0))
	ground.place(_foe, from)
	ground.hold(_foe)
	ground.give_ball(_foe)
	ground.face_goal(_foe)
	# Beside them, and out of the line of the shot.
	ground.place(ground.trainee, from + _foe.facing.orthogonal() * _either_side() * 85.0 - _foe.facing * 15.0)


func step(_delta: float) -> void:
	ground.trainee.reset_tackle_chance()   # this one is only about the block
	if _struck_at < 0.0:
		if elapsed >= DRAWS_BACK and _foe.is_carrying:
			ground.shoot_low(_foe, elapsed - DRAWS_BACK)
	elif elapsed - _struck_at > WAIT:
		ground.fail("Press {tackle} when your ring turns white")


func on_struck(by: AIPlayer, _kind: StringName) -> void:
	if by == _foe:
		_struck_at = elapsed


func on_block() -> void:
	ground.succeed("Blocked!")


func on_gathered(by: AIPlayer) -> void:
	if by.is_keeper:
		ground.fail("The keeper saved you. Block it with {tackle}")
	elif by == ground.trainee:
		ground.try_again("Good tackle. This time let them shoot, and block it")


func on_score(_by_us: bool, _is_goal: bool) -> void:
	ground.fail("Goal. Press {tackle} when your ring turns white")


func on_out() -> void:
	ground.fail("Press {tackle} when your ring turns white")
