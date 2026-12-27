class_name LinkDrill
extends Drill
## Work with a team-mate: a one-two, or sending them on a run for a long ball (see LinkPlay).

const TIME_LIMIT := 9.0
const WAIT := 3.5   # seconds after the kick for somebody to gather it

var _is_run := false
var _mate: AIPlayer = null
var _foe: AIPlayer = null
var _was_sent := false
var _mate_had_it := false
var _struck_at := -1.0


static func one_two() -> LinkDrill:
	var d := LinkDrill.new()
	d.id = &"one_two"
	d.title = "One-two"
	d.aim = "Hand pass, run past the defender and get it back"
	d.hint = "Tap {pass}, then press {sprint} straight away and keep running forward"
	d.how = [
		"Hand pass to your team-mate, then press {sprint} while the ball is on its way to them.",
		"You stay with your player. Run on past the defender, and your team-mate gives it back once you are ahead of them and free.",
		"If you don't get free you are given your team-mate instead. Without the dash you get them at once, as after any pass, and your player runs on by themselves.",
	]
	return d


static func called_run() -> LinkDrill:
	var d := LinkDrill.new()
	d._is_run = true
	d.id = &"called_run"
	d.title = "Send a runner"
	d.aim = "Send your team-mate on a run, then kick it to them"
	d.hint = "{aim}, press {switch_player} to send them, then kick it ahead of them"
	d.how = [
		"With the ball, {switch_player} sends the team-mate you are aiming at on a run into space. Arrows over them show they are going.",
		"Kick pass ahead of them, to where they will be and not to where they are.",
		"Press it again to send somebody else as well.",
	]
	return d


func set_up() -> void:
	_was_sent = false
	_mate_had_it = false
	_struck_at = -1.0
	ground.field([11, 14], [3])
	_mate = ground.home(14)
	_foe = ground.away(3)
	var side := _either_side()
	var from := _around(Vector2(-60.0, 0.0), Vector2(50.0, 80.0))
	ground.place(ground.trainee, from, Vector2.RIGHT)
	if _is_run:
		ground.place(_mate, from + Vector2(170.0, side * ground.rng.randf_range(20.0, 90.0)))
		ground.place(_foe, _mate.global_position + Vector2(80.0, side * 70.0), Vector2.LEFT)
	else:
		ground.place(_mate, from + Vector2(60.0, side * 95.0))
		ground.place(_foe, from + Vector2(75.0, side * -10.0), Vector2.LEFT)
		ground.hold(_mate)
	ground.give_ball(ground.trainee)


func step(_delta: float) -> void:
	if _is_run and _mate.link.kind == LinkPlay.Kind.CALLED:
		_was_sent = true
	if not _is_run and _mate.is_carrying and _mate.is_human_controlled:
		ground.fail("You were given your team-mate. Press {sprint} as soon as you pass, and get ahead of them")
	elif _struck_at >= 0.0 and elapsed - _struck_at > WAIT:
		ground.fail("Nobody got it")
	elif elapsed > TIME_LIMIT:
		ground.fail("Out of time")


func on_struck(by: AIPlayer, kind: StringName) -> void:
	if by != ground.trainee:
		return
	if ground.is_shot():
		ground.fail("That was a shot. Use {pass}")
	elif _is_run and not _was_sent:
		ground.fail("Send them first, with {switch_player}")
	elif not _is_run and kind == Ball.KICK:
		ground.fail("That was a kick. Use a hand pass")
	else:
		_struck_at = elapsed
		ground.release(_mate)


func on_gathered(by: AIPlayer) -> void:
	if by == _foe:
		ground.fail("The defender got it")
	elif _struck_at < 0.0:
		return
	elif by == _mate:
		_mate_had_it = true
		if _is_run:
			ground.succeed("Great ball!")
	elif not _is_run and _mate_had_it:
		ground.succeed("One-two!")
