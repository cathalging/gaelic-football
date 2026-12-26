class_name TackleRules
extends RefCounted
## TackleRules — when a person's tackle is on, and what pressing the button then does.
##
## Play never stops for a tackle. Coming within reach of the carrier opens a chance, shown
## by the carrier glowing: at first a tackle wins the ball cleanly, then it only knocks it
## loose, then the carrier shields the ball for a moment before the next chance. Pressing
## with no chance on is mistimed.
##
## AI tackle odds are separate and live in Referee.

## What a tackle would do if it were made now.
enum Chance { NONE, LOOSE, CLEAN }

## How close a person's player must be. Longer than the AI's reach, because the tackle
## lunges across the gap.
const REACH := AIPlayer.TACKLE_ENGAGE_RADIUS * 1.5
## A press with no chance on is a mistimed tackle within this distance of the carrier, and
## ignored beyond it.
const MISTIME_RANGE := REACH * 1.6

const SETTLE_TIME   := 0.08   # seconds in reach before the glow; a tackle this quick only knocks loose
const CLEAN_TIME    := 0.50   # how long a tackle wins the ball outright, scaled by the tackling attribute
const OPEN_TIME     := 1.10   # when the chance closes and the carrier shields the ball
const CYCLE_TIME    := 1.50   # when the next chance starts

const LUNGE_TIME    := 0.14   # longest a lunge lasts before the tackle lands
const LUNGE_SPEED   := AIPlayer.DASH_SPEED * 1.3

const MISTIME_STUN     := 0.45   # short, so one bad press doesn't take a person out of the play
const MISTIME_COOLDOWN := 0.9

## Warning a person gets before an AI tackle on them lands: time to dash or release the ball.
const AI_WINDUP_TIME := 0.45


## The chance open to a defender who has been in reach for `time_in_reach` seconds. From
## behind, the ball can only be knocked loose.
static func chance(time_in_reach: float, from_front: bool, skill: float) -> Chance:
	if time_in_reach <= 0.0:
		return Chance.NONE
	var t := fposmod(time_in_reach, CYCLE_TIME)
	if t >= OPEN_TIME:
		return Chance.NONE
	if from_front and t >= SETTLE_TIME and t < SETTLE_TIME + CLEAN_TIME * skill:
		return Chance.CLEAN
	return Chance.LOOSE


## True once the chance should be shown. The first instant in reach isn't, so that running
## past a carrier doesn't flicker.
static func is_visible(time_in_reach: float) -> bool:
	return fposmod(time_in_reach, CYCLE_TIME) >= SETTLE_TIME
