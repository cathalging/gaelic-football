class_name PenaltyDuel
extends RefCounted
## PenaltyDuel — an AI's penalty against a keeper who is a person, in a shoot-out or a drill.
##
## The ball is there in a quarter of a second, too soon for anyone to react to. So the taker turns
## towards the corner they have picked just before the kick, and from then on can't change their
## mind. A person who reads it and dives gets there; one who dives sooner is sent the wrong way.
## AI keepers go by Goalkeeping instead.

const READY      := 1.6    # seconds before the earliest kick …
const VARIES     := 0.9    # … and how much later it can be, so that it can't be counted
const TELL       := 0.36   # the taker turns this long before the kick, times Difficulty.tackle_warning
const DOWN_MIDDLE := 0.15  # chance of no corner at all, and nothing to read
const STRAYED    := 10.0   # px off the middle of the goal that leaves a side open …
const TAKES_GAP  := 0.7    # … and the chance that the taker goes for it

## When the kick is, and when the taker makes up their mind, in seconds from the start.
var kick_at := 0.0
var turns_at := 0.0
## Where it is going: -1 or 1 for a corner, 0 for the middle. Settled at `turns_at`.
var side := 0.0
var has_turned := false

var _rng: RandomNumberGenerator = null


## `lag` is how late the keeper sees it, and is heard, if they are at another computer.
func _init(rng: RandomNumberGenerator, difficulty: Difficulty, lag := 0.0) -> void:
	_rng = rng
	kick_at = READY + rng.randf() * VARIES
	turns_at = kick_at - TELL * difficulty.tackle_warning - lag
	if rng.randf() >= DOWN_MIDDLE:
		side = 1.0 if rng.randf() < 0.5 else -1.0


## Call every step until the kick. The keeper is `keeper_y` px from the middle of the goal, and
## `dive` is the way they have already gone (-1 or 1), or 0. Returns true when the taker turns.
func turns(time: float, keeper_y: float, dive: float) -> bool:
	if has_turned or time < turns_at:
		return false
	has_turned = true
	if dive != 0.0:
		side = -dive
	elif absf(keeper_y) > STRAYED and _rng.randf() < TAKES_GAP:
		side = -signf(keeper_y)
	return true


## The way the taker looks once they have turned, kicking towards `end` (1 or -1). It is further
## round than the kick, so that it can be seen.
func look(end: float) -> Vector2:
	return Vector2(end, side).normalized()


## Where the kick is aimed.
func target(goal_x: float) -> Vector2:
	return Vector2(goal_x, side * (PitchGeometry.GOAL_HW - AIBrain.POST_INSET))
