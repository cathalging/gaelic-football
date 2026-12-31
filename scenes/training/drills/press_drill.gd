class_name PressDrill
extends Drill
## Two against two: send your team-mate at the ball and cut off the pass yourself (see TeamPress).

const TIME_LIMIT := 14.0

var _foe: AIPlayer = null
var _other: AIPlayer = null
var _was_sent := false


func _init() -> void:
	id = &"team_press"
	title = "Press together"
	aim = "Send your team-mate at the ball, and stop the pass yourself"
	hint = "Hold {team_press} to send them, and stay close to the player who wants the pass"
	how = [
		"Hold {team_press} and a team-mate goes straight at the player with the ball. Arrows over them show they are going.",
		"They will look to pass, so stand where it has to go. A low pass that reaches you is yours, with no button.",
		"Your team only has the breath for about three seconds of it, and it leaves a player free, so let go when it isn't working.",
	]


func set_up() -> void:
	_was_sent = false
	ground.field([6, 7], [11, 14])
	_foe = ground.away(11)
	_other = ground.away(14)
	var side := _either_side()
	var from := _around(Vector2(200.0, side * -50.0), Vector2(50.0, 30.0))
	ground.place(_foe, from)
	ground.place(_other, from + Vector2(-70.0, side * 140.0))
	ground.place(ground.home(7), from + Vector2(-150.0, side * -20.0), Vector2.RIGHT)
	ground.place(ground.trainee, from + Vector2(-60.0, side * 85.0), Vector2.RIGHT)
	ground.give_ball(_foe)


func step(_delta: float) -> void:
	if ground.home(7).is_sent_to_press:
		_was_sent = true
	if elapsed > TIME_LIMIT:
		ground.fail("They held on to it")


func on_gathered(by: AIPlayer) -> void:
	if by.team != ground.trainee.team:
		return
	if _was_sent:
		ground.succeed("Your ball!")
	else:
		ground.fail("Well won, but hold {team_press} to send your team-mate")


func on_score(_by_us: bool, _is_goal: bool) -> void:
	ground.fail("They scored")


func on_out() -> void:
	ground.try_again("Out of play. Go again")
