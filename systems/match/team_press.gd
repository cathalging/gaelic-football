class_name TeamPress
extends RefCounted
## TeamPress — the team-mate a person sends at the ball by holding `team_press`, while they cover the pass
## themselves.
##
## One team-mate at a time goes: the nearest, who otherwise stands off until the carrier has had the ball a
## while (AIBrain.press_target). They run flat out and tackle as any AI does, with no better odds. It is paid for twice:
## whoever they were marking is left free, and it uses their stamina, so that holding the button all the
## time leaves a tired player jogging after the ball.

## px/s, quicker than anybody with the ball …
const SPEED := AIPlayer.CHASE_SPEED
## … and once they are tired.
const TIRED_SPEED := AIPlayer.PRESS_SPEED
## Of the stamina bar, per second.
const DRAIN := 0.25
## Furthest ahead of the carrier they aim, in seconds of the carrier's run.
const MOST_LEAD := 0.5
## px a player is counted as further off for being on the wrong side of the carrier, as they have to catch up first.
const WRONG_SIDE := 60.0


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


static func speed(stamina: float) -> float:
	return SPEED if stamina > 0.0 else TIRED_SPEED


## Where to run to meet a carrier who keeps going.
static func meeting_point(from: Vector2, carrier_pos: Vector2, carrier_velocity: Vector2) -> Vector2:
	return carrier_pos + carrier_velocity * minf(from.distance_to(carrier_pos) / SPEED, MOST_LEAD)
