class_name TackleRules
extends RefCounted
## TackleRules — when a person's tackle is on, and what pressing the button then does.
##
## Play never stops for a tackle. Near the carrier, a ring on them fills at a speed set by the
## defender's angle: fastest from in front, slowest from behind. It starts just out of reach,
## so against a carrier running at the defender it is full as they arrive. Once it is full
## and they are in reach, the carrier flashes white, which is the moment to press. The white fades to gold, when a
## tackle only knocks the ball loose, and then the ring starts again. Pressing before the
## white is mistimed and empties the ring, so spamming never pays.
##
## An AI fills a slower ring before it can tackle a person, who needs time to react. AI tackles on AI, and the odds of
## every AI tackle, live in Referee.

## Where the defender stands, by which way the carrier faces.
enum Angle { FRONT, BESIDE, BEHIND }

## What the ring on the carrier shows.
enum Phase { NONE, FILLING, WHITE, FADING }

## What a tackle would do if it were made now.
enum Chance { NONE, LOOSE, CLEAN }

## How close a person's player must be. Longer than the AI's reach, because the tackle
## lunges across the gap.
const REACH := AIPlayer.TACKLE_ENGAGE_RADIUS * 1.5
## How close the ring starts to fill, from each Angle.
const FILL_RANGE: Array[float] = [REACH * 2.0, REACH * 1.3, REACH * 1.2]
## A press with no chance on is a mistimed tackle within this distance of the carrier, and
## ignored beyond it. It covers every FILL_RANGE, so no press is free once a ring shows.
const MISTIME_RANGE := REACH * 2.0

## Seconds to fill the ring, and seconds the white then lasts (scaled by the tackling
## attribute), from each Angle. From behind, even the white only knocks the ball loose.
const FILL_TIME:  Array[float] = [0.20, 0.36, 0.60]
const WHITE_TIME: Array[float] = [0.33, 0.27, 0.20]
const FADE_TIME := 0.30   # how long a late press can still knock the ball loose

## Seconds an AI takes to fill its ring against a person. It must be in reach throughout.
const AI_FILL_TIME: Array[float] = [0.25, 0.50, 0.90]

# Cosine of the angle off the carrier's facing that separates one side from the next.
const FRONT_COS  := 0.5
const BEHIND_COS := -0.25

const LUNGE_TIME    := 0.14   # longest a lunge lasts before the tackle lands
const LUNGE_SPEED   := AIPlayer.DASH_SPEED * 1.3

const MISTIME_STUN     := 0.45   # short, so one bad press doesn't take a person out of the play
const MISTIME_COOLDOWN := 1.0    # the ring stays empty until this is over

## Warning a person gets before an AI tackle on them lands: time to dash or release the ball.
const AI_WINDUP_TIME := 0.45


## The side a defender at `offset` from the carrier is on.
static func angle(carrier_facing: Vector2, offset: Vector2) -> Angle:
	if offset.length() < 0.01:
		return Angle.FRONT
	var along := carrier_facing.dot(offset.normalized())
	if along >= FRONT_COS:
		return Angle.FRONT
	return Angle.BESIDE if along > BEHIND_COS else Angle.BEHIND


## Move a person's ring on by `delta`, at `distance` from the carrier. It runs from 0 to 1
## while filling and waits there until the carrier is in reach. Then it counts seconds past
## full on top of 1, and returns to 0 once the chance has gone.
static func advance(ring: float, delta: float, distance: float, from: Angle, skill: float) -> float:
	if distance > (FILL_RANGE[from] if ring <= 1.0 else REACH):
		return 0.0
	if ring < 1.0:
		return minf(ring + delta / FILL_TIME[from], 1.0)
	if distance > REACH:
		return ring
	ring += delta
	return 0.0 if ring - 1.0 >= WHITE_TIME[from] * skill + FADE_TIME else ring


## Move an AI's ring on. It stays full until the AI commits.
static func advance_ai(ring: float, delta: float, distance: float, from: Angle) -> float:
	return minf(ring + delta / AI_FILL_TIME[from], 1.0) if distance <= REACH else 0.0


static func phase(ring: float, from: Angle, skill: float) -> Phase:
	if ring <= 0.0:
		return Phase.NONE
	if ring <= 1.0:
		return Phase.FILLING
	return Phase.WHITE if ring - 1.0 < WHITE_TIME[from] * skill else Phase.FADING


static func chance(ring_phase: Phase, from: Angle) -> Chance:
	match ring_phase:
		Phase.WHITE:  return Chance.LOOSE if from == Angle.BEHIND else Chance.CLEAN
		Phase.FADING: return Chance.LOOSE
	return Chance.NONE
