class_name LateGame
extends RefCounted
## LateGame — how a team the computer runs changes with the score near the end. One that is behind
## pushes up, presses and goes for the scores it needs; one that is ahead keeps the ball for a while
## before it attacks. For the played match and MatchRunner, through MatchSquad.
##
## A team with a person in charge never changes by itself (MatchSquad.reacts).

enum Stance {
	USUAL,
	CHASE,   ## behind: press high and push up
	TWOS,    ## … and points won't do, so look for two-pointers
	GOALS,   ## … and only goals will do
	PROTECT, ## ahead: keep the ball
	POINT,   ## level or one behind, with no time for more: any point will do
}

## Minutes from the end that a team starts to think of the score.
const FROM := 12
## A team that needs more than this many points for each minute left does something about it.
const CHASE_NEED := 0.12
const TWOS_NEED := 0.35
const GOALS_NEED := 0.6
## Minutes from the end that a team who are level, or one behind, play for a point.
const POINT_FROM := 3
## Further ahead than this, it is won.
const SAFE_LEAD := 9

## Seconds of each possession a team that is ahead spends keeping the ball. A person has to be able to
## win it back, and nobody should have to wait long.
const KEEP_FOR := 8.0
## How fast they carry it meanwhile.
const KEEP_PACE := 0.85
## They look to give it to somebody else this many times sooner than the tactics say.
const KEEP_WARY := 1.5
## The longest pass they give, and how far back it may go, in px.
const KEEP_PASS := 260.0
const KEEP_BACK := 150.0
## Close enough to goal, a chance is a chance.
const KEEP_OUTSIDE := 430.0


## What a team `margin` points ahead does with this many minutes to go.
static func stance(margin: int, minutes_left: int) -> Stance:
	if minutes_left <= POINT_FROM and (margin == 0 or margin == -1):
		return Stance.POINT
	if minutes_left > FROM or margin == 0 or margin > SAFE_LEAD:
		return Stance.USUAL
	var need := absf(margin) / maxf(minutes_left, 1.0)
	if need < CHASE_NEED:
		return Stance.USUAL
	if margin > 0:
		return Stance.PROTECT
	if margin <= -3 and need >= GOALS_NEED:
		return Stance.GOALS
	return Stance.TWOS if margin <= -2 and need >= TWOS_NEED else Stance.CHASE


## Whole minutes to the end of normal time, or of extra time once that has started.
static func minutes_left(minute: int) -> int:
	var full_time := MatchEnding.minutes_before(MatchEnding.FULL_TIME + 1)
	return (full_time if minute <= full_time else MatchEnding.minutes_before(MatchEnding.LAST_PERIOD + 1)) - minute


## Change `t`, which must be a copy, to suit.
static func apply(t: TacticsData, now: Stance) -> void:
	if now == Stance.USUAL:
		return
	if now == Stance.PROTECT:
		t.hold_ball    = KEEP_FOR
		t.hold_within  = TacticsData.new().hold_within
		t.two_appetite = 0.3
		t.track_back   = maxf(t.track_back, 200.0)
		return
	t.wants_point      = now == Stance.POINT
	t.hold_ball        = 0.0
	t.press_patience   = minf(t.press_patience, 0.9)
	t.contain_distance = minf(t.contain_distance, 65.0)
	t.double_up        = maxf(t.double_up, 0.7)
	t.track_back       = minf(t.track_back, -150.0)
	t.runner_count     = 5
	if now == Stance.TWOS:
		t.two_appetite = 2.5
	elif now == Stance.GOALS:
		t.two_appetite  = 2.5
		t.goal_appetite = 1.0


## What everybody is told, under the team's name.
static func words(now: Stance) -> String:
	match now:
		Stance.CHASE:   return "Pushing up"
		Stance.TWOS:    return "Looking for two-pointers"
		Stance.GOALS:   return "Going for a goal"
		Stance.POINT:   return "Looking for a point"
		Stance.PROTECT: return "Keeping the ball"
	return ""


## True while a carrier `dist_goal` from goal should keep the ball rather than attack.
static func is_keeping(t: TacticsData, possession_age: float, dist_goal: float) -> bool:
	return possession_age < t.hold_ball and dist_goal > KEEP_OUTSIDE and dist_goal < t.hold_within


## Score a team-mate at `candidate` for a pass that only has to keep the ball, or -INF if it isn't safe.
static func keep_pass_score(candidate: Vector2, from: Vector2, attack_dir: Vector2, enemy_positions: Array,
		expected_read: float = PassCut.EXPECTED_READ) -> float:
	var openness := AIBrain.nearest_distance(candidate, enemy_positions)
	if from.distance_to(candidate) > KEEP_PASS or (candidate - from).dot(attack_dir) < -KEEP_BACK \
			or openness < AIBrain.CHANGE_FREE \
			or not AIBrain.is_lane_safe(from, candidate, enemy_positions, expected_read):
		return -INF
	return openness - from.distance_to(candidate) * 0.3
