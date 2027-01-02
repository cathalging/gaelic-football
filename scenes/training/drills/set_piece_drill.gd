class_name SetPieceDrill
extends Drill
## Take a free, or a kickout.

const WAIT := 4.0   # seconds after the kick before it is given up on

var _is_kickout := false
var _struck_at := -1.0


static func free_kick() -> SetPieceDrill:
	var d := SetPieceDrill.new()
	d.id = &"free"
	d.title = "Point from a free"
	d.aim = "Kick the free over the bar"
	d.hint = "Hold {shoot} and let go when the ring is white and between the posts"
	d.how = [
		"{aim}, hold {shoot} and let go when the ring is white and between the posts.",
		"Take your time. You can't move, but nobody can come near you until you kick it.",
		"From far out, or out wide, there is less of a gap to aim at. In a match, a pass is often better from there.",
	]
	return d


static func kickout() -> SetPieceDrill:
	var d := SetPieceDrill.new()
	d._is_kickout = true
	d.id = &"kickout"
	d.title = "Kickout"
	d.aim = "Find a team-mate with the kickout"
	d.hint = "{switch_player} sends whoever you aim at, and held it sends everybody. Hold {pass} and let go as the ring reaches the crosshair"
	d.how = [
		"Put the crosshair where you want the ball, then hold {pass}. The kick reaches steadily farther: let go as the ring gets to the crosshair, which turns green, or sooner to drop it short. Hold on and it goes past.",
		"The ball has to leave the arc before your team can play it, so even a tap goes that far.",
		"Your team-mates take up their places and wait. Aim at one and press {switch_player} to send them along the blue dots, or hold it to send everybody. Once they are back you can send them again. Frees work the same way.",
		"Kick to where they are running, to one who has lost their marker. A long one is a high ball, so be ready to catch it with {tackle}.",
	]
	return d


func set_up() -> void:
	_struck_at = -1.0
	if _is_kickout:
		ground.whole_teams()
		ground.start_kickout()
		return
	ground.field([11], [])
	var way := Vector2.LEFT.rotated(ground.rng.randf_range(-0.75, 0.75))
	ground.start_free(Vector2(PitchGeometry.HALF_LENGTH, 0.0) + way * ground.rng.randf_range(240.0, 360.0))


func step(_delta: float) -> void:
	if _struck_at >= 0.0 and elapsed - _struck_at > WAIT:
		ground.fail("Nobody got it" if _is_kickout else "Short! Hold it a little longer")


func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	if _struck_at >= 0.0:
		return   # a punch at the end of a kickout, say
	_struck_at = elapsed
	if not _is_kickout and not ground.is_shot():
		ground.fail("That was a pass. Use {shoot}")


func on_gathered(by: AIPlayer) -> void:
	if not _is_kickout:
		ground.fail("The keeper has it")
	elif by.team == ground.trainee.team:
		ground.succeed("Your ball!")
	else:
		ground.fail("They won it")


func on_score(by_us: bool, is_goal: bool) -> void:
	if by_us and not is_goal:
		ground.succeed("Over the bar!")
	elif by_us:
		ground.try_again("A goal! Now one over the bar")


func on_out() -> void:
	ground.fail("Out of play" if _is_kickout else "Wide!")
