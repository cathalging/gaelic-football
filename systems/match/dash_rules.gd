class_name DashRules
extends RefCounted
## The dash and the stamina it uses, for people, the AI and the simulator alike.
##
## The stamina bar (0..1) holds DASHES dashes and only goes down when a player dashes or shields the ball (ShieldRules).
## It refills all the rest of the time, whatever they are doing. Each dash takes a whole block of it, and without one
## there is no dash, so that what the bar shows is always true.

const DASHES := 2.0
const COST   := 1.0 / DASHES   # stamina a dash uses, and needs
const REFILL := 0.25           # per second, for an average player: a block every two seconds
const GAP    := 0.7            # seconds an AI leaves between the starts of two dashes

const SPEED    := 314.0
const DURATION := 0.24   # enough to beat first pressure
const ACCEL    := 35.0   # snappy acceleration into the burst

## How long a dash with the ball keeps tackles off.
const SHIELD := 0.35
## How much quicker the lightest player dashes than an average one, and slower the strongest.
const BUILD_WORTH := 0.10
## Seconds the bar flashes for when somebody asks for a dash they don't have.
const REFUSED_TIME := 0.3


## Whether there is a whole block in the bar.
static func has_dash(stamina: float) -> bool:
	return stamina >= COST


## Multiplier on a dash for how somebody is built (PlayerStyle.strength_of): 50 is 1.
static func build_speed(body_strength: float) -> float:
	return 1.0 - (body_strength - 50.0) / 50.0 * BUILD_WORTH


static func spend(stamina: float) -> float:
	return maxf(0.0, stamina - COST)


## Refill the bar over `delta`. `endurance` is 1.0 for an average player.
static func refill(stamina: float, delta: float, endurance: float) -> float:
	return minf(1.0, stamina + REFILL * endurance * delta)
