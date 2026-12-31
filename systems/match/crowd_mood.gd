class_name CrowdMood
extends RefCounted
## CrowdMood — how much a crowd cares about what comes next, from the occasion, the score and the time
## left. For CrowdAudio and Crowd. Only for show: nothing in a match may depend on it.

## Minutes from the end that a close match starts to grip, and in a derby or a final.
const FROM := 12.0
const BIG_FROM := 20.0
## Minutes left at which it can't grip any harder.
const FULL_AT := 2.0
## A lead of this many points is still one score, and by this many it is as good as over.
const CLOSE := 2.0
const OVER := 7.0
## Extra time grips from its first minute, at least this much.
const EXTRA_TIME := 0.5

const FINAL := 1.0
const DERBY := 0.7

## What it takes for supporters to clap their team on: the grip of the finish, and how often, in minutes.
const URGE_STAKES := 0.2
const URGE_EVERY := 3
const URGE_EVERY_BIG := 7

## From here in, a team's own goal is in danger, in px from halfway.
const DANGER := PitchGeometry.HALF_LENGTH - 420.0
## A free this close to goal, in px, is a shot.
const SHOT_RANGE := 620.0


## What the day means before a ball is kicked, 0 to 1. `occasion` can be null.
static func passion(occasion: MatchOccasion) -> float:
	if occasion == null:
		return 0.0
	return FINAL if occasion.is_final else DERBY if occasion.is_derby else 0.0


## How much hangs on the next score, 0 to 1, with one team `margin` points ahead after `minute` minutes.
static func stakes(margin: int, minute: int, passion_now: float) -> float:
	var from := lerpf(FROM, BIG_FROM, passion_now)
	var late := clampf(inverse_lerp(from, FULL_AT, LateGame.minutes_left(minute)), 0.0, 1.0)
	if minute > MatchEnding.minutes_before(MatchEnding.FULL_TIME + 1):
		late = maxf(late, EXTRA_TIME)
	return late * clampf(inverse_lerp(OVER, CLOSE, absi(margin)), 0.0, 1.0)


## Whether a late score that takes a team from `before` points ahead to `after` levels the match or
## puts them in front.
static func is_turning_point(before: int, after: int, stakes_now: float) -> bool:
	return stakes_now > 0.0 and before <= 0 and after >= 0 and before != after


## The team whose supporters start to clap them on as this minute begins, or -1. `lead` is the home team's.
static func urged(minute: int, lead: int, stakes_now: float, passion_now: float) -> int:
	if stakes_now >= URGE_STAKES and lead != 0:
		return (1 if lead > 0 else 0) if minute % URGE_EVERY == 0 else -1
	if passion_now > 0.0 and minute % URGE_EVERY_BIG == URGE_EVERY:
		return minute / URGE_EVERY_BIG % 2
	return -1
