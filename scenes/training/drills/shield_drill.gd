class_name ShieldDrill
extends Drill
## Keep a defender off with your back to them until a team-mate comes for the ball (see ShieldRules).

const MATE_COMES := 1.3      # seconds until the team-mate comes for it
const LEAST := 0.8           # seconds of shielding that count
const TIME_LIMIT := 7.0

var _foe: AIPlayer = null
var _mate: AIPlayer = null
var _side := 1.0
var _shielded := 0.0
var _gone := false   # the pass is away


func _init() -> void:
	id = &"shield"
	title = "Shield the ball"
	aim = "Hold off the defender until your team-mate comes, then hand pass to them"
	hint = "Hold {jockey} to shield it, and tap {pass} towards your team-mate once they are close"
	how = [
		"Hold {jockey} with the ball and you turn your back on whoever is closest. Nobody can tackle you through the blue arc.",
		"It uses the bar at your feet, the same one a dash does, so a full bar lasts about two and a half seconds.",
		"You can hand pass any way you like from there. Charging a kick drops the shield, and so does a dash.",
		"In a match a second defender comes round to the front after a second or so, so have somewhere to go.",
	]


func set_up() -> void:
	_shielded = 0.0
	_gone = false
	_side = _either_side()
	ground.field([11, 8], [6])
	_foe = ground.away(6)
	_mate = ground.home(8)
	var from := _around(Vector2(40.0, 0.0), Vector2(60.0, 90.0))
	ground.place(ground.trainee, from, Vector2.RIGHT)
	ground.place(_foe, from + Vector2(60.0, 0.0), Vector2.LEFT)
	ground.place(_mate, from + Vector2(-190.0, _side * 190.0), Vector2.RIGHT)
	ground.hold(_mate)
	ground.give_ball(ground.trainee)


func step(delta: float) -> void:
	var me := ground.trainee
	if me.is_shielding():
		_shielded += delta
	if elapsed > MATE_COMES and me.is_carrying:
		_mate.ordered_to = me.global_position + Vector2(-60.0, _side * 75.0)
	if not me.is_carrying and not _gone:
		ground.fail("They got the ball. Hold {jockey} to shield it")
	elif elapsed > TIME_LIMIT:
		ground.fail("Too slow. Hand pass it once your team-mate is close")


func on_struck(by: AIPlayer, kind: StringName) -> void:
	if by != ground.trainee:
		return
	_gone = true
	ground.release(_mate)
	if kind != Ball.HAND_PASS:
		ground.fail("Tap {pass} for a hand pass")


func on_gathered(by: AIPlayer) -> void:
	if not _gone:
		return
	if by != _mate:
		ground.fail("Aim at your team-mate, once they are close")
	elif _shielded < LEAST:
		ground.fail("Hold {jockey} to shield it first")
	else:
		ground.succeed("Held them off!")
