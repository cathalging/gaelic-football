class_name HighBallDrill
extends Drill
## Catch, or punch, a ball dropping from the sky.

const SERVE_AFTER := 0.9
const SERVE_FROM := 460.0   # px away
const TIME_LIMIT := 5.0

var _punch := false
var _contested := false
var _server: AIPlayer = null
var _served := false


static func catching() -> HighBallDrill:
	var d := HighBallDrill.new()
	d.id = &"catch"
	d.title = "High catch"
	d.aim = "Catch the high ball"
	d.hint = "Get to the arrows on the grass, and press {tackle} once while the ring on you is white"
	d.how = [
		"Four arrows on the grass show where the ball will land. Get there: the rings on you are faint until you are near enough.",
		"A ring closes on your player. Press {tackle} once while it is white. Best of all is green, as it meets the still ring.",
		"You get one press for each ball, so wait for the white. Too early or too late and it breaks loose.",
	]
	return d


static func contest() -> HighBallDrill:
	var d := HighBallDrill.new()
	d._contested = true
	d.id = &"contest"
	d.title = "Win it in the air"
	d.aim = "Catch it with an opponent under it too"
	d.hint = "Get there first, and press {tackle} once as the ring on you meets the still one"
	d.how = [
		"The same catch, against somebody who wants it. Press {tackle} as the ring closes.",
		"Green beats white. If you are both green, it goes to whoever is better placed: near the spot, and in front.",
		"The arrows on the grass are green while that is you, and red while it is them.",
	]
	return d


static func punching() -> HighBallDrill:
	var d := HighBallDrill.new()
	d._punch = true
	d._contested = true
	d.id = &"punch"
	d.title = "Punch it clear"
	d.aim = "Punch the high ball away"
	d.hint = "Get to the arrows on the grass, and press {pass} once as the ring on you closes"
	d.how = [
		"Get under it as for a catch, but press {pass} as the ring on you closes.",
		"A punch is easier to time than a catch. It goes the way you aim, but you don't keep the ball.",
		"Use it when an opponent is in the better place.",
	]
	return d


func set_up() -> void:
	var theirs: Array[int] = [8]
	if _contested:
		theirs.append(6)
	ground.field([11], theirs)
	_server = ground.away(8)
	_served = false
	var spot := _around(Vector2(-100.0, 0.0), Vector2(40.0, 120.0))
	var side := _either_side()
	ground.place(_server, spot + Vector2(SERVE_FROM, 0.0))
	ground.hold(_server)
	# The person starts a little nearer the ball, so that being in front is theirs to keep.
	ground.place(ground.trainee, spot + Vector2(ground.rng.randf_range(-10.0, 50.0), side * ground.rng.randf_range(40.0, 75.0)))
	if _contested:
		ground.place(ground.away(6), spot + Vector2(ground.rng.randf_range(-50.0, 10.0), -side * ground.rng.randf_range(55.0, 80.0)))
		ground.hold(ground.away(6))
	ground.give_ball(_server)


func step(_delta: float) -> void:
	if not _served and elapsed >= SERVE_AFTER:
		_served = true
		if _contested:
			ground.release(ground.away(6))
		ground.kick_in(_server, Vector2.LEFT, SERVE_FROM)
	elif elapsed > TIME_LIMIT:
		ground.fail("It got away")


func on_high_ball(contest: HighBall, outcome: HighBall.Outcome, winner: AIPlayer) -> void:
	var me := ground.trainee
	var button := "{pass}" if _punch else "{tackle}"
	var wanted := HighBall.Outcome.PUNCH if _punch else HighBall.Outcome.CATCH
	if winner == me and outcome == wanted:
		ground.succeed("Punched clear!" if _punch else "What a catch!")
		return
	var mine := ground.index_of(me)
	if not contest.has_pressed(mine):
		if winner == me:
			ground.try_again("You have it, but press %s as the ring closes" % button)
		else:
			ground.fail("Press %s as the ring closes" % button)
	elif winner == me and (outcome == HighBall.Outcome.PUNCH or outcome == HighBall.Outcome.CATCH):
		ground.try_again("Well timed, but press %s this time" % button)
	elif contest.grade(mine) >= HighBall.Grade.GOOD:
		ground.fail("Good, but green beats white" if contest.grade(mine) == HighBall.Grade.GOOD
				else "Perfect, but so were they, and better placed")
	else:
		ground.fail("Too late!" if contest.was_late(mine) else "Too early!")
