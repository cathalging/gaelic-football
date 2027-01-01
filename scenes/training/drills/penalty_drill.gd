class_name PenaltyDrill
extends Drill
## Take a penalty, or save one, as in a shoot-out.

var _is_saving := false


static func taking() -> PenaltyDrill:
	var d := PenaltyDrill.new()
	d.id = &"penalty"
	d.title = "Take a penalty"
	d.aim = "Score from the penalty spot"
	d.hint = "Aim for a corner, hold {shoot} and let go before the red"
	d.how = [
		"{aim}, inside one of the posts. Hold {shoot} and let go.",
		"The keeper guesses a side as you kick, or stays. Close to the post you can beat them even when they guess right.",
		"More power gives the keeper less time, but past the green the kick can stray wide.",
	]
	return d


static func saving() -> PenaltyDrill:
	var d := PenaltyDrill.new()
	d._is_saving = true
	d.id = &"save"
	d.title = "Save a penalty"
	d.aim = "Keep the penalty out"
	d.hint = "Watch which way they turn, steer left or right that way and press {tackle} to dive"
	d.how = [
		"Steer left or right and press {tackle} to dive that way.",
		"You can't react to the ball, so watch the taker. They turn towards their corner just before they kick.",
		"Dive before they turn and they will go the other way.",
		"If they never turn it is coming down the middle, so stay where you are.",
	]
	return d


func set_up() -> void:
	if _is_saving:
		ground.field([1], [14])
	else:
		ground.field([11], [])
	ground.start_penalty(not _is_saving)


func on_penalty(is_goal: bool, miss: String) -> void:
	if not _is_saving:
		if is_goal:
			ground.succeed("Goal!")
		else:
			ground.fail(miss + (" Aim nearer the post" if miss == "Saved!" else ""))
	elif not is_goal and miss == "Saved!":
		ground.succeed("Saved!")
	elif not is_goal:
		ground.try_again("They missed. Go again")
	elif ground.trainee.is_down():
		ground.fail("Goal. Dive just after they turn, the way they turn")
	else:
		ground.fail("Goal. Steer left or right and press {tackle} to dive")
