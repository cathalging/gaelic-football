class_name PassDrill
extends Drill
## Find a team-mate with a hand pass, or a kick pass.

const WAIT := 2.2   # seconds after the pass for somebody to gather it

var _is_kick := false
var _mate: AIPlayer = null
var _struck_at := -1.0


static func hand_pass() -> PassDrill:
	var d := PassDrill.new()
	d.id = &"hand_pass"
	d.title = "Hand pass"
	d.aim = "Hand pass to the team-mate in the ring"
	d.how = [
		"{aim}, then tap {pass}.",
		"The faint dots show where a tap would send the ball. A ring on your team-mate means it will reach them.",
		"A hand pass is short but quick, and always goes where you aim. It is the safe way out under pressure.",
	]
	return d


static func kick_pass() -> PassDrill:
	var d := PassDrill.new()
	d._is_kick = true
	d.id = &"kick_pass"
	d.title = "Kick pass"
	d.aim = "Kick pass to the team-mate in the ring"
	d.how = [
		"{aim}. Tap {pass}, then press it again straight away and hold.",
		"The longer you hold, the farther it goes. Let go when the landing ring is on your team-mate.",
		"In the green the kick goes where you aim. Amber strays, and red can go anywhere.",
	]
	return d


func set_up() -> void:
	ground.field([11, 13], [])
	_mate = ground.home(13)
	var from := _around(Vector2(-150.0, 0.0), Vector2(60.0, 120.0))
	var way := Vector2.RIGHT.rotated(ground.rng.randf_range(-0.55, 0.55) if _is_kick
			else ground.rng.randf_range(-1.3, 1.3))
	var far := ground.rng.randf_range(260.0, 420.0) if _is_kick else ground.rng.randf_range(80.0, 135.0)
	ground.place(ground.trainee, from)
	ground.place(_mate, from + way * far, -way)
	ground.hold(_mate)
	ground.give_ball(ground.trainee)
	ground.point_at(_mate.global_position)
	_struck_at = -1.0


func step(_delta: float) -> void:
	if _struck_at >= 0.0 and elapsed - _struck_at > WAIT:
		ground.fail("It didn't reach them")


func on_struck(by: AIPlayer, kind: StringName) -> void:
	if by != ground.trainee:
		return
	if ground.is_shot():
		ground.fail("That was a shot. Use {pass}")
	elif _is_kick and kind == Ball.HAND_PASS:
		ground.fail("That was a hand pass. Tap, then press again and hold")
	elif not _is_kick and kind == Ball.KICK:
		ground.fail("That was a kick. Tap just once")
	else:
		_struck_at = elapsed
		ground.release(_mate)   # they go to meet it, as in a match


func on_gathered(by: AIPlayer) -> void:
	if by == _mate and _struck_at >= 0.0:
		ground.succeed("Good pass!")
	elif _struck_at >= 0.0:
		ground.fail("It didn't reach them")
