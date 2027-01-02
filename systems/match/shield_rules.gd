class_name ShieldRules
extends RefCounted
## ShieldRules — a person holds `jockey` with the ball to shield it: they turn their back on whoever is
## closest, and nobody can tackle them from behind while it lasts.
##
## There is no luck in it. What counts as behind is what it is for any tackle (TackleRules.LOOSE_ONLY_DEGREES), and a
## tackle from anywhere else lands as usual. Three things end it: stamina, which is also what a dash costs, so it is
## one or the other; a second defender, who comes round to the front after a moment; and charging a kick.
## The nearest team-mate comes for a hand pass,
## or there would be nothing to wait for. Turning takes time, so it has to be up before a tackler in front of them gets there. Only people do it, so
## MatchRunner has none of it.

## px/s. Under AIPlayer.STEP_MIN_SPEED, so it uses no steps.
const SPEED := 55.0
## Stamina used a second by somebody of ordinary strength: a full bar lasts about two and a half.
const DRAIN := 0.4
## How much less the strongest use, and more the lightest.
const STRENGTH_WORTH := 0.3
## Stamina needed to start.
const LEAST := 0.2
## Radians a second that they turn.
const TURN := 9.0
## An opponent farther away than this, in px, isn't turned away from.
const NOTICES := 170.0
## px nearer that another opponent has to be before they turn to shield from that one, from right behind to right in front.
const STICKS := 40.0
## How soon after getting the ball, in seconds, the button counts when it was already down.
const ALREADY_HELD := 0.1

## A tackle that was already on its way and meets their back costs this much stamina …
const HOLD_OFF_COST := 0.2
## … and the tackler this many seconds before another.
const HOLD_OFF_WAIT := 0.8
## Seconds before the second defender comes round to the front, and px in front of the carrier that they go to.
const SECOND_MAN_AFTER := 1.0
const SECOND_MAN_AT := 26.0

## Seconds before the nearest team-mate comes for a hand pass, how far off in px they stand for it, and the ways they
## can come from, in degrees off dead ahead of the carrier.
const HELP_AFTER := 0.2
const HELP_AT := 95.0
const HELP_FROM: Array[float] = [-100.0, -70.0, -40.0, 40.0, 70.0, 100.0]
const ROOM := 80.0           # px of room there that is plenty
const FAR_COST := 0.35       # … against each px they have to go for it
const BLOCKED_COST := 60.0


## Whether a tackle from `degrees` off dead ahead (TackleRules.degrees_off) meets the shield.
static func covers(degrees: float) -> bool:
	return TackleRules.is_from_behind(degrees)


## Stamina used a second by somebody with this PlayerStyle.strength_of().
static func drain(strength: float) -> float:
	return DRAIN * (1.0 - clampf((strength - 50.0) / 50.0, -1.0, 1.0) * STRENGTH_WORTH)


## Which of the opponents at `spots` to shield from, or -1 for none near enough. It is the nearest, but the one they
## already have their back to unless another is a good deal nearer, or they would spin between two.
static func shields_from(pos: Vector2, facing: Vector2, spots: Array) -> int:
	var best := -1
	var least := INF
	for i in spots.size():
		var offset: Vector2 = spots[i] - pos
		if offset.length() > NOTICES:
			continue
		var gap := offset.length() + STICKS * (0.5 + 0.5 * facing.dot(offset.normalized()))
		if gap < least:
			least = gap
			best = i
	return best


## Where a team-mate at `from` goes to be free for a hand pass from somebody shielding the ball.
static func help_spot(carrier: Vector2, facing: Vector2, from: Vector2, enemies: Array) -> Vector2:
	var best := from
	var most := -INF
	for degrees in HELP_FROM:
		var spot := carrier + facing.rotated(deg_to_rad(degrees)) * HELP_AT
		var worth := minf(AIBrain.nearest_distance(spot, enemies), ROOM) - from.distance_to(spot) * FAR_COST \
				- (BLOCKED_COST if AIBrain.pass_lane_blocked(carrier, spot, enemies) else 0.0)
		if worth > most:
			most = worth
			best = spot
	return best


## `facing`, turned towards `wanted` for `delta` seconds.
static func turn(facing: Vector2, wanted: Vector2, delta: float) -> Vector2:
	return facing.rotated(clampf(facing.angle_to(wanted), -TURN * delta, TURN * delta))
