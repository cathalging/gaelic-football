class_name ShootingDrill
extends Drill
## Kick points over the bar, kick one from outside the arc for two, or beat the keeper for a goal.

const WAIT := 3.0   # seconds after the shot before it is given up on

var _for_goal := false
var _is_curler := false
var _way := 0.0   # up or down the pitch, for a run that takes their good foot
var _for_two := false
var _struck_at := -1.0


static func points() -> ShootingDrill:
	var d := ShootingDrill.new()
	d.id = &"points"
	d.title = "Kick a point"
	d.aim = "Kick the ball over the bar"
	d.how = [
		"Run at the posts, hold {shoot} and let go in the green. {line_up}.",
		"The ring shows where the ball will cross the line. White is good and red is going wide.",
		"The dots either side of the ring show how far it could stray. Shots are safest close in, with nobody near you.",
	]
	return d


static func curler() -> ShootingDrill:
	var d := ShootingDrill.new()
	d._is_curler = true
	d.id = &"curler"
	d.title = "Curl a point"
	d.aim = "Run across the goal and curl one over the bar"
	d.hint = "Run the way of the ring, then hold {shoot}. {line_up}"
	d.how = [
		"Run across the goal, not at it, and hold {shoot}. You keep running that way. {line_up}.",
		"Running to the right takes the right foot, and to the left the left. The words over the power bar say if it is the strong one.",
		"From out wide, a curler on the strong foot is the safest shot there is. On the weak foot it can go anywhere.",
		"Defenders tackle quicker while you shoot. Dash to pull out of it.",
	]
	return d


static func two_points() -> ShootingDrill:
	var d := ShootingDrill.new()
	d._for_two = true
	d.id = &"two_points"
	d.title = "Score a two-pointer"
	d.aim = "Kick the ball over the bar from outside the arc"
	d.goal = 3
	d.how = [
		"The curved line is 40 metres from goal. Over the bar from on or outside it is worth two points.",
		"Stand still, {aim} between the posts, hold {shoot} and let go in the green. An orange ring with a 2 means it is worth two.",
		"It is easy to miss from out here, as the dots either side of the ring show. Having room to kick helps, and so does a good kicker.",
	]
	return d


static func goals() -> ShootingDrill:
	var d := ShootingDrill.new()
	d._for_goal = true
	d.id = &"goals"
	d.title = "Score a goal"
	d.aim = "Beat the keeper"
	d.how = [
		"Hold {goal} to go for a goal. It keeps the ball low, where {shoot} lifts it over the bar.",
		"The keeper covers the middle and stops whatever they can reach. Aim just inside a post. The closer you are, the more of the goal is open.",
		"Run across the goal before you shoot, and they are still on their way over: go for the side they are leaving open.",
		"More power gives them less time, but stay out of the red.",
	]
	return d


func set_up() -> void:
	ground.field([11], [])
	var out := Referee.ARC_RADIUS + ground.rng.randf_range(12.0, 40.0)
	var from := Vector2(PitchGeometry.HALF_LENGTH, 0.0) + Vector2.LEFT.rotated(ground.rng.randf_range(-0.4, 0.4)) * out if _for_two \
			else _around(Vector2(PitchGeometry.HALF_LENGTH - 165.0, 0.0), Vector2(20.0, 80.0)) if _for_goal \
			else _around(Vector2(PitchGeometry.HALF_LENGTH - 250.0, 0.0), Vector2(70.0, 170.0))
	if _is_curler:   # attacking to the right, down the screen is to their right
		_way = -1.0 if ground.trainee.data.foot == PlayerData.Foot.LEFT else 1.0
		from = Vector2(PitchGeometry.HALF_LENGTH - ground.rng.randf_range(180.0, 230.0),
				-_way * ground.rng.randf_range(230.0, 290.0))
		ground.point_at(from + Vector2(20.0, _way * 150.0))
	ground.place(ground.trainee, from, Vector2(0.0, _way))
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
		return
	var bend := by._bend(by.aim_dir)
	if _is_curler and bend == 0.0:
		ground.fail("That was a straight one. Be running across the goal when you press {shoot}")
	elif _is_curler and signf(bend) != _way:
		ground.fail("That was the weak foot. Run the other way")


func on_score(by_us: bool, is_goal: bool) -> void:
	if not by_us:
		return
	if _is_curler and not is_goal:
		ground.succeed("What a curler!")
	elif _for_two and not is_goal and not ground.is_two():
		ground.try_again("Only one point: you were inside the arc")
	elif is_goal == _for_goal:
		ground.succeed("Goal!" if is_goal else "Two points!" if _for_two else "Over the bar!")
	elif is_goal:
		ground.try_again("A goal! Now one over the bar: use {shoot}")
	else:
		ground.try_again("Over the bar. For a goal, use {goal}")


func on_gathered(by: AIPlayer) -> void:
	if by.team != ground.trainee.team:
		ground.fail("Saved! Go for the corner away from them" if _for_goal else "The keeper has it")


func on_out() -> void:
	ground.fail("Wide!" if _struck_at >= 0.0 else "Out of play")
