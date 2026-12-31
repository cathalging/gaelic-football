class_name TeamPress
extends RefCounted
## TeamPress — the team-mate a person sends at the ball by holding `team_press`, while they cover the pass
## themselves. One for each team.
##
## One team-mate at a time goes: the nearest, who otherwise stands off until the carrier has had the ball a
## while (AIBrain.press_target). They run flat out and tackle as any AI does, with no better odds. It is paid for twice:
## whoever they were marking is left free, and the team only has breath for a few seconds of it. A tired
## player alone was not enough of a cost, as every pass brings a fresh one.

## px/s, quicker than anybody with the ball.
const SPEED := AIPlayer.CHASE_SPEED
## Of a full breath, per second: used while somebody is sent, and got back while nobody is.
const DRAIN  := 0.30
const REFILL := 0.12
## Breath needed to send somebody again after letting go.
const LEAST := 0.25
## Furthest ahead of the carrier they aim, in seconds of the carrier's run.
const MOST_LEAD := 0.5
## px a player is counted as further off for being on the wrong side of the carrier, as they have to catch up first.
const WRONG_SIDE := 60.0

## 1 is rested, 0 is out of breath.
var breath := 1.0
## Whoever is going for the ball now, or null.
var sent: AIPlayer = null

var _carrier: AIPlayer = null   # who they were sent at
var _is_on := false             # since the button was pressed, until it is let go or their breath is gone
var _was_held := false


## Follow the button. Call it every step of play. Returns true on the step their breath runs out.
func hold(is_held: bool, delta: float) -> bool:
	if is_held and not _was_held:
		_is_on = breath >= LEAST
	_was_held = is_held
	_is_on = _is_on and is_held
	breath = clampf(breath + (REFILL if sent == null else -DRAIN) * delta, 0.0, 1.0)
	if not _is_on or breath > 0.0:
		return false
	_is_on = false
	return true


## Who of `free` goes for `carrier`, or null. The same one keeps going until the ball moves on.
func send(free: Array[AIPlayer], carrier: AIPlayer, own_goal: Vector2) -> AIPlayer:
	if not _is_on or free.is_empty():
		call_off()
	elif sent not in free or _carrier != carrier:
		var spots: Array[Vector2] = []
		spots.assign(free.map(func(p: AIPlayer) -> Vector2: return p.global_position))
		sent = free[pick(carrier.global_position, own_goal, spots)]
		_carrier = carrier
	return sent


func call_off() -> void:
	sent = null


## Which of the players at `spots` goes for a carrier at `carrier_pos`, or -1 if there are none.
static func pick(carrier_pos: Vector2, own_goal: Vector2, spots: Array[Vector2]) -> int:
	var best := -1
	var least := INF
	for i in spots.size():
		var gap := spots[i].distance_to(carrier_pos)
		if spots[i].distance_to(own_goal) > carrier_pos.distance_to(own_goal):
			gap += WRONG_SIDE
		if gap < least:
			least = gap
			best = i
	return best


## Where to run to meet a carrier who keeps going.
static func meeting_point(from: Vector2, carrier_pos: Vector2, carrier_velocity: Vector2) -> Vector2:
	return carrier_pos + carrier_velocity * minf(from.distance_to(carrier_pos) / SPEED, MOST_LEAD)
