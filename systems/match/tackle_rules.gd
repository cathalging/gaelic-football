class_name TackleRules
extends RefCounted
## TackleRules — when a person's tackle is on, and what pressing the button then does.
##
## Play never stops for a tackle. Near the carrier, a ring on them fills at a speed set by the
## defender's angle, from 0 degrees (dead ahead of the carrier) to 180 (right behind): the
## further round, the slower it fills and the shorter the white. It starts just out of reach,
## so against a carrier running at the defender it is full as they arrive. Once it is full
## and they are in reach, the carrier flashes white, which is the moment to press. The white fades to gold, when a
## tackle only knocks the ball loose, and then the ring starts again. From behind it is gold from the
## start, as gold always means a loose ball. Pressing before the ring is full is mistimed and empties it, so
## spamming never pays.
##
## White is a promise: what it offers is settled as it comes on, and a press while it shows wins the ball. So an AI
## can only dash clear while the ring still fills (AI_NOTICE_TIME), and once caught it can't dash or start a pass. Only
## a shot it had already begun can still get away.
##
## An AI fills a slower ring before it can tackle a person, who needs time to react. AI tackles on AI, and the odds of
## every AI tackle, live in Referee.

## What the ring on the carrier shows.
## Sent to guests as numbers, so only add to the end. The two LOOSE ones are from
## behind, and FADING is late: gold, when the ball will only be knocked loose.
enum Phase { NONE, FILLING, WHITE, FADING, FILLING_LOOSE, LOOSE }

## What a tackle would do if it were made now.
enum Chance { NONE, LOOSE, CLEAN }

## How close a person's player must be. Longer than the AI's reach, because the tackle
## lunges across the gap.
const REACH := AIPlayer.TACKLE_ENGAGE_RADIUS * 1.5
## A press with no chance on is a mistimed tackle within this distance of the carrier, and
## ignored beyond it. The ring never starts further out, so no press is free once it shows.
const MISTIME_RANGE := REACH * 1.9
## Once it is on, a tackle stays on this far out, which the lunge covers.
const HOLD_RANGE := REACH * 1.35

# The values below run from dead ahead (AHEAD) to right behind (BEHIND), by difficulty().

## Anywhere within this many degrees of dead ahead is in front of them, and as easy as it gets. An AI swerves
## round a defender by up to about 40, so without it a person who stood in the way was often too slow.
const IN_FRONT_DEGREES := 30.0
## How quickly it gets harder from there. 1 is even; lower narrows the head-on advantage.
const ANGLE_CURVE := 0.75
## Past this many degrees a tackle only ever knocks the ball loose, and a failed tackle
## counts as one from behind.
const LOOSE_ONLY_DEGREES := 100.0

## How close the ring starts to fill.
const FILL_RANGE_AHEAD  := MISTIME_RANGE
const FILL_RANGE_BEHIND := REACH * 1.2
## Seconds to fill the ring.
const FILL_TIME_AHEAD  := 0.20
const FILL_TIME_BEHIND := 0.85
## Seconds the white lasts, scaled by the tackling attribute. People take about a quarter of a second to
## react to it, so it is never less than WHITE_LEAST.
const WHITE_TIME_AHEAD  := 0.42
const WHITE_TIME_BEHIND := 0.35
const WHITE_LEAST       := 0.32
## How long after the white a late press can still knock the ball loose.
const FADE_TIME := 0.12
## How much faster a defender gets their tackle ready while the carrier is charging a kick
## (AIPlayer.tackle_rate). A hand pass never brings this on, which is its advantage.
const CHARGING_RATE := 1.75
## The same for a shot, when the carrier can't turn away either.
const SHOOTING_RATE := 2.1
## …but a person's ring never fills quicker than this, or spamming the button could hit it.
const CHARGING_FILL_MIN := 0.16
## Seconds an AI takes to fill its ring against a person. It must be in reach throughout.
const AI_FILL_TIME_AHEAD  := 0.25
const AI_FILL_TIME_BEHIND := 0.90

const LUNGE_TIME    := 0.14   # longest a lunge lasts before the tackle lands
const LUNGE_SPEED   := DashRules.SPEED * 1.3

const MISTIME_STUN     := 0.45   # short, so one bad press doesn't take a person out of the play
const MISTIME_COOLDOWN := 1.0    # the ring stays empty until this is over

## Warning a person gets before an AI tackle on them lands: time to dash or release the ball.
const AI_WINDUP_TIME := 0.45


## An AI on the ball sees a person's ring filling within HOLD_RANGE, and dashes clear this long after, unless it is
## full by then. So from in front it is too late, and from the side or behind they get away while they have a
## full dash left, which is on show at their feet. Difficulty scales it.
const AI_NOTICE_TIME := 0.3

## Times Referee.AI_TACKLE_CHANCE for one on a person, who is shown it coming and can dash clear.
const AI_EAGERNESS := 1.75

## An AI's tackle on a person wins the ball cleanly from within this many degrees of dead ahead, and knocks it
## loose from anywhere else. It always lands on somebody still in reach.
const AI_CLEAN_DEGREES := 45.0
## …apart from how often it can be a foul, against a tackle that has already failed (Discipline.foul_chance).
const AI_FOUL_SHARE := 0.35


# A ball knocked loose. It skids away from the tackler, too fast to gather at first, while
# the tackler finds their balance, so that either side can win the race for it.
const SPILL_SPEED  := 400.0   # px/s
const SPILL_SPREAD := 1.0     # radians either side of straight away from the tackler, at most
const SKID_TIME    := 0.35    # seconds before anyone can gather it
const OFF_BALANCE_TIME := 0.40 # how long the tackler is stunned, less than the carrier is


## Degrees between the way the carrier faces and a defender at `offset` from them: 0 dead
## ahead, 180 right behind.
static func degrees_off(carrier_facing: Vector2, offset: Vector2) -> float:
	return rad_to_deg(absf(carrier_facing.angle_to(offset)))


## How hard a tackle is from `degrees` off dead ahead: 0 is easiest, 1 hardest.
static func difficulty(degrees: float) -> float:
	return pow(clampf((degrees - IN_FRONT_DEGREES) / (180.0 - IN_FRONT_DEGREES), 0.0, 1.0), ANGLE_CURVE)


static func fill_range(degrees: float) -> float:
	return lerpf(FILL_RANGE_AHEAD, FILL_RANGE_BEHIND, difficulty(degrees))


static func fill_time(degrees: float, rate := 1.0) -> float:
	var seconds := lerpf(FILL_TIME_AHEAD, FILL_TIME_BEHIND, difficulty(degrees))
	return maxf(seconds / rate, CHARGING_FILL_MIN)


static func white_time(degrees: float, skill: float) -> float:
	return maxf(lerpf(WHITE_TIME_AHEAD, WHITE_TIME_BEHIND, difficulty(degrees)) * skill, WHITE_LEAST)


static func is_from_behind(degrees: float) -> bool:
	return degrees > LOOSE_ONLY_DEGREES


## Move a person's ring on by `delta`, at `distance` from the carrier. It runs from 0 to 1
## while filling and waits there until the carrier is in reach. Then it counts seconds past
## full on top of 1, and returns to 0 once the chance has gone. `rate` is how much faster it fills
## for what the carrier is doing (AIPlayer.tackle_rate) and who the two are (Referee.tackle_speed).
static func advance(ring: float, delta: float, distance: float, degrees: float, skill: float,
		rate := 1.0) -> float:
	if distance > (fill_range(degrees) if ring <= 1.0 else HOLD_RANGE):
		return 0.0
	if ring < 1.0:
		return minf(ring + delta / fill_time(degrees, rate), 1.0)
	if ring <= 1.0 and distance > REACH:
		return ring
	ring += delta
	return 0.0 if ring - 1.0 >= white_time(degrees, skill) + FADE_TIME else ring


## Move an AI's ring on. It stays full until the AI commits. `time_scale` stretches the time it
## takes to fill (see Difficulty).
static func advance_ai(ring: float, delta: float, distance: float, degrees: float,
		time_scale := 1.0, rate := 1.0) -> float:
	if distance > REACH:
		return 0.0
	var full := lerpf(AI_FILL_TIME_AHEAD, AI_FILL_TIME_BEHIND, difficulty(degrees)) * time_scale
	return minf(ring + delta * rate / full, 1.0)


## How much faster a tackle on somebody charging this kind of kick (see KickForecast) gets ready.
## Empty for no kick.
static func charging_rate(kind: StringName) -> float:
	if kind == &"":
		return 1.0
	return CHARGING_RATE if kind == KickForecast.KICK_PASS else SHOOTING_RATE


static func phase(ring: float, degrees: float, skill: float) -> Phase:
	if ring <= 0.0:
		return Phase.NONE
	if ring <= 1.0:
		return Phase.FILLING_LOOSE if is_from_behind(degrees) else Phase.FILLING
	if ring - 1.0 >= white_time(degrees, skill):
		return Phase.FADING
	return Phase.LOOSE if is_from_behind(degrees) else Phase.WHITE


static func chance(ring_phase: Phase) -> Chance:
	match ring_phase:
		Phase.WHITE: return Chance.CLEAN
		Phase.FADING, Phase.LOOSE: return Chance.LOOSE
	return Chance.NONE


## What an AI's tackle on a person does, from `degrees` off dead ahead of them.
static func ai_chance(degrees: float) -> Chance:
	return Chance.CLEAN if degrees <= AI_CLEAN_DEGREES else Chance.LOOSE


## Which way a tackle involving a person knocks the ball: away from the tackler, turned towards the way they
## `push`, but never back past SPILL_SPREAD, or it wouldn't be a race.
static func spill_towards(tackler: Vector2, carrier: Vector2, push := Vector2.ZERO) -> Vector2:
	var away := (carrier - tackler).normalized() if carrier.distance_to(tackler) > 0.01 else Vector2.RIGHT
	return away if push.length() < 0.2 else away.rotated(clampf(away.angle_to(push), -SPILL_SPREAD, SPILL_SPREAD))


## Which way one between two AI players goes, with some seeded scatter.
static func spill_direction(tackler: Vector2, carrier: Vector2, rng: RandomNumberGenerator) -> Vector2:
	var away := (carrier - tackler).normalized() if carrier.distance_to(tackler) > 0.01 else Vector2.RIGHT
	return away.rotated(rng.randf_range(-SPILL_SPREAD, SPILL_SPREAD))
