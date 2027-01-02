class_name DashRules
extends RefCounted
## The dash and the stamina it uses, for people, the AI and the simulator alike.
##
## The stamina bar (0..1) holds DASHES full dashes, only goes down when a player dashes or shields the ball (ShieldRules), and
## refills whatever else they do. A player can always dash: with less than a dash left in the
## bar, the burst is slower and shorter. The bar doesn't refill during GAP, so dashing
## non-stop never gets anyone further than waiting for a full dash.

const DASHES := 2.0
const COST   := 1.0 / DASHES   # stamina used by a full dash; a tired one uses what is left
const REFILL := 0.35           # per second, for an average player
const GAP    := 0.7            # seconds from the start of a dash to the refill, or to a tired dash

const SPEED          := 314.0
const SPEED_TIRED    := 208.0  # still clearly quicker than AIPlayer.WALK_SPEED
const DURATION       := 0.24   # enough to beat first pressure
const DURATION_TIRED := 0.17
const ACCEL          := 35.0   # snappy acceleration into the burst

## How long a dash with the ball keeps tackles off.
const SHIELD       := 0.35
const SHIELD_TIRED := 0.18
## How much quicker the lightest player dashes than an average one, and slower the strongest.
const BUILD_WORTH := 0.10
## Below this strength a dash can still beat a tackle, but doesn't empty the tackle rings
## around the carrier. Otherwise tapping dash would keep the ball for ever.
const SHAKE_OFF_STRENGTH := 0.5


## Whether a person can dash now. A second full dash can follow the first at once.
static func can_dash(stamina: float, time_left: float, gap_left: float) -> bool:
	return time_left <= 0.0 and (gap_left <= 0.0 or stamina >= COST)


## How strong a dash from this much stamina is: 0 (tired) to 1 (full).
static func strength(stamina: float) -> float:
	return clampf(stamina / COST, 0.0, 1.0)


static func speed(dash_strength: float) -> float:
	return lerpf(SPEED_TIRED, SPEED, dash_strength)


## Multiplier on a dash for how somebody is built (PlayerStyle.strength_of): 50 is 1.
static func build_speed(body_strength: float) -> float:
	return 1.0 - (body_strength - 50.0) / 50.0 * BUILD_WORTH


static func duration(dash_strength: float) -> float:
	return lerpf(DURATION_TIRED, DURATION, dash_strength)


static func shield(dash_strength: float) -> float:
	return lerpf(SHIELD_TIRED, SHIELD, dash_strength)


static func spend(stamina: float) -> float:
	return maxf(0.0, stamina - COST)


## Refill the bar over `delta`. `endurance` is 1.0 for an average player.
static func refill(stamina: float, delta: float, endurance: float) -> float:
	return minf(1.0, stamina + REFILL * endurance * delta)
