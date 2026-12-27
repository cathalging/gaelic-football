class_name MatchEnding
extends RefCounted
## MatchEnding — how long a match goes on. Two halves of thirty minutes, and then, for a match
## that must have a winner and is level, what the GAA's rules say: two periods of ten minutes of
## extra time, and penalties (see Shootout) or a replay after that. Shared by the played match,
## MatchRunner and MatchSimulator.
##
## A result says how a match ended with two more fields, there only when they apply:
## "extra_time": true, and "penalties": [home, away].

enum Rule {
	DRAW,       ## it can end level
	EXTRA_TIME, ## extra time, and then it can end level: there is a replay
	PENALTIES,  ## extra time and then penalties: it finishes on the day
}

const HALF_MINUTES := 30
const EXTRA_MINUTES := 10
const FULL_TIME := 2     ## the period normal time ends with
const LAST_PERIOD := 4
## Substitutions allowed in extra time, however many were made before it.
const EXTRA_SUBS := 3


## Length of a period (1 to 4) in game-minutes.
static func minutes(period: int) -> int:
	return HALF_MINUTES if period <= FULL_TIME else EXTRA_MINUTES


static func seconds(period: int) -> float:
	return minutes(period) * 60.0


## Game-minutes played before a period starts.
static func minutes_before(period: int) -> int:
	var out := 0
	for earlier in range(1, period):
		out += minutes(earlier)
	return out


## The period that follows `period`, or 0 if play is over.
static func next_period(period: int, is_level: bool, rule: Rule) -> int:
	match period:
		1, 3:
			return period + 1
		FULL_TIME:
			return period + 1 if is_level and rule != Rule.DRAW else 0
	return 0


## Whether a match that is over is still to be settled on penalties.
static func needs_penalties(is_level: bool, rule: Rule) -> bool:
	return is_level and rule == Rule.PENALTIES


## A period for the clock: "H1", or "ET1" in extra time.
static func short_name(period: int) -> String:
	return "H%d" % period if period <= FULL_TIME else "ET%d" % (period - FULL_TIME)


## Write how a match ended into its result. `penalties` is empty if there were none.
static func note(result: Dictionary, last_period: int, penalties: Array[int]) -> Dictionary:
	if last_period > FULL_TIME:
		result["extra_time"] = true
	if not penalties.is_empty():
		result["penalties"] = penalties
	return result


## " after extra time", " (4-2 on penalties)" or "", to follow a score.
static func text(result: Dictionary) -> String:
	if result.has("penalties"):
		return " (%d-%d on penalties)" % [result["penalties"][0], result["penalties"][1]]
	return " after extra time" if result.get("extra_time", false) else ""


## The same for a narrow column: " aet" or " (4-2p)".
static func short_text(result: Dictionary) -> String:
	if result.has("penalties"):
		return " (%d-%dp)" % [result["penalties"][0], result["penalties"][1]]
	return " aet" if result.get("extra_time", false) else ""
