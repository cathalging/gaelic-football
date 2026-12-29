class_name BlockRules
extends RefCounted
## BlockRules — charging down a kick: who can, when, and whether they got there. Pure and node-free,
## shared by the played match and MatchRunner.
##
## A kick goes past anybody who is only standing there. To block it, a player in front of the kicker
## throws up their arms, which lasts ACTIVE seconds, and the ball has to be struck and reach them in
## that time. Too soon and the arms are down again; too late and it has gone. A block that stops
## nothing leaves them off balance for RECOVERY, so it is a gamble, and a kicker who holds on until
## the blocker has gone is past them. Nothing is rolled for but how well an AI times it.
##
## Closer is better: a shot for a point has climbed over their hands (HEIGHT) a few metres out, where
## a low one can still be stopped.

const RANGE    := 95.0    # px from the kicker that a player can go for a block …
const DEGREES  := 60.0    # … and this far at most from the way the kicker faces
const ACTIVE   := 0.30    # seconds the arms are up
const REACH    := 26.0    # px either side of them that they cover
const HEIGHT   := 45.0    # arc px that they can get up to
const AIR_TIME := 0.24    # seconds after a kick that it can be charged down
const LUNGE    := 90.0    # px/s towards the kicker as they go
const RECOVERY := 0.45    # seconds off balance after stopping nothing
const COOLDOWN := 1.0     # … and before they can tackle or block again
const SPILL_SPEED  := 290.0   # px/s of a blocked ball …
const SPILL_SPREAD := 1.0     # … radians either side of straight back
const KICKER_STUN  := 0.5     # seconds the kicker is off balance, so the ball is there to be won
const SKID_TIME    := 0.18    # … and seconds before anyone can gather it

# How an AI times it. It goes AI_LEAD before it expects the kick, give or take up to AI_SPREAD, which
# Difficulty.catch_timing scales. It can't know when a person will let go, and expects AI_GUESS.
const AI_GOES   := 0.55   # how often one who could go for a kick does
const AI_LEAD   := 0.15
const AI_SPREAD := 0.30
const AI_GUESS  := 0.65   # power
const AI_REACT  := 0.12   # seconds an AI needs at the least from seeing the leg go back

## Who has made up their mind about the kick being charged: the seconds until they go, by their
## number. INF for not at all.
var _plans: Dictionary[int, float] = {}


## True if somebody at `pos` is placed to block a kick by a player at `kicker` who faces `facing`.
static func is_placed(kicker: Vector2, facing: Vector2, pos: Vector2) -> bool:
	var offset := pos - kicker
	return offset.length() <= RANGE and absf(facing.angle_to(offset)) <= deg_to_rad(DEGREES)


## True if arms up at `pos` stop a ball going `from` → `to` at `height`, `air_time` after it was struck.
static func stops(pos: Vector2, from: Vector2, to: Vector2, height: float, air_time: float) -> bool:
	return air_time <= AIR_TIME and height <= HEIGHT and PassCut.distance_to_path(pos, from, to) <= REACH \
			and (pos - from).dot(to - from) >= 0.0


## Where a ball blocked by somebody at `pos` goes, from a kick going along `direction`.
static func spill(direction: Vector2, rng: RandomNumberGenerator) -> Vector2:
	return -direction.normalized().rotated(rng.randf_range(-SPILL_SPREAD, SPILL_SPREAD)) * SPILL_SPEED


## Nobody is charging a kick.
func forget() -> void:
	_plans.clear()


## Which of the AI players who are placed to block (`able`, by number) go for it now. `time_left` is how
## long they expect the kick to take yet, and `rate` how much readier than usual they are to go. Call it each step while a kick is charging.
func ai_goes(able: PackedInt32Array, time_left: float, timing: float, rng: RandomNumberGenerator,
		delta: float, rate := 1.0) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in _plans:
		_plans[i] -= delta
	for i in able:
		if not _plans.has(i):
			var wait := time_left - AI_LEAD + rng.randf_range(-AI_SPREAD, AI_SPREAD) * timing
			_plans[i] = maxf(wait, AI_REACT) if rng.randf() < AI_GOES * rate else INF
		if _plans[i] <= 0.0:
			_plans[i] = INF
			out.append(i)
	return out
