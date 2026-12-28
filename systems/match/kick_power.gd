class_name KickPower
extends RefCounted
## KickPower — the stages of the power bar and what each costs in accuracy. Pure and
## node-free, so the played match, its power bar, the kick preview and MatchRunner agree.
##
## Kick passes and shots share it. In the green a kick goes where it is aimed (a shot still
## has its own difficulty, see AIPlayer._shot_spread). In the amber it starts to stray, and
## in the red it can go well wide.

enum Stage { SAFE, RISKY, WILD }

## Seconds the button is held for full power. The AI takes the same time over its kicks. Slow
## enough that a kick with somebody close is a risk, which a hand pass isn't.
const FULL_CHARGE_TIME := 1.1

## Power (0..1) at which the amber and the red begin.
const RISKY_FROM := 0.70
const WILD_FROM  := 0.88

## Aim error in radians either way, at the end of the amber and at full power.
const RISKY_SPREAD := 0.05
const WILD_SPREAD  := 0.16


## How much longer the green is for a kicker with 100 for this kind of kick, and shorter for one with 0.
const SKILL_GREEN := 0.22


## The power at which the amber begins for somebody with this much `skill` (0–100): passing for a kick
## pass and shooting for a shot.
static func risky_from(skill := 50.0) -> float:
	return minf(RISKY_FROM + (clampf(skill, 0.0, 100.0) - 50.0) / 50.0 * SKILL_GREEN, WILD_FROM - 0.03)


static func stage(power: float, skill := 50.0) -> Stage:
	if power <= risky_from(skill):
		return Stage.SAFE
	return Stage.RISKY if power <= WILD_FROM else Stage.WILD


## Aim error in radians either way from charging to `power`. Rises steadily, with no jump
## between stages.
static func spread(power: float, skill := 50.0) -> float:
	if power <= WILD_FROM:
		return RISKY_SPREAD * clampf(inverse_lerp(risky_from(skill), WILD_FROM, power), 0.0, 1.0)
	return lerpf(RISKY_SPREAD, WILD_SPREAD, clampf(inverse_lerp(WILD_FROM, 1.0, power), 0.0, 1.0))


## Seconds it takes to charge a kick to `power`.
static func charge_time(power: float) -> float:
	return power * FULL_CHARGE_TIME
