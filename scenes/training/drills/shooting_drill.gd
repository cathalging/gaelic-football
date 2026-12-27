class_name ShootingDrill
extends Drill
## Kick points over the bar, or beat the keeper for a goal.

const WAIT := 3.0   # seconds after the shot before it is given up on

var _for_goal := false
var _struck_at := -1.0


static func points() -> ShootingDrill:
	var d := ShootingDrill.new()
	d.id = &"points"
	d.title = "Kick a point"
	d.aim = "Kick the ball over the bar"
	d.how = [
		"{aim} between the posts, hold {shoot} and let go in the green.",
		"The ring shows where the ball will cross the line. White is good and red is going wide.",
		"The dots either side of the ring show how far it could stray. Shots are safest close in, with nobody near you.",
	]
	return d


static func goals() -> ShootingDrill:
	var d := ShootingDrill.new()
	d._for_goal = true
	d.id = &"goals"
	d.title = "Score a goal"
	d.aim = "Beat the keeper"
	d.how = [
		"Tap {shoot}, then press it again straight away and hold. That keeps the ball low.",
		"Aim for the corner the keeper is farther from. They can only save what they can reach.",
		"More power gives them less time, but stay out of the red.",
	]
	return d


func set_up() -> void:
	ground.field([11], [])
	var from := _around(Vector2(PitchGeometry.HALF_LENGTH - 165.0, 0.0), Vector2(20.0, 80.0)) if _for_goal \
			else _around(Vector2(PitchGeometry.HALF_LENGTH - 250.0, 0.0), Vector2(70.0, 170.0))
	ground.place(ground.trainee, from)
	ground.give_ball(ground.trainee)
	_struck_at = -1.0


func step(_delta: float) -> void:
	if _struck_at >= 0.0 and elapsed - _struck_at > WAIT:
		ground.fail("Short! Hold it a little longer")


func on_struck(by: AIPlayer, _kind: StringName) -> void:
	if by != ground.trainee:
		return
	_struck_at = elapsed
	if not ground.is_shot():
		ground.fail("That was a pass. Use {shoot}")


func on_score(by_us: bool, is_goal: bool) -> void:
	if not by_us:
		return
	if is_goal == _for_goal:
		ground.succeed("Goal!" if is_goal else "Over the bar!")
	elif is_goal:
		ground.try_again("A goal! Now one over the bar: hold {shoot} once")
	else:
		ground.try_again("Over the bar. For a goal, tap {shoot}, then press and hold")


func on_gathered(by: AIPlayer) -> void:
	if by.team != ground.trainee.team:
		ground.fail("Saved! Go for the corner away from them" if _for_goal else "The keeper has it")


func on_out() -> void:
	ground.fail("Wide!" if _struck_at >= 0.0 else "Out of play")
