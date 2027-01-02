class_name AIBrain
extends RefCounted
## AIBrain — the on-ball decision *geometry* as pure, node-free logic (the brain seam
## of the "simulation ≠ presentation" split — see CLAUDE.md). Each function takes plain
## values (positions, directions, a list of opponent positions) and returns a heading,
## a distance or a verdict; none of it touches a node, the ball, RNG or input. The
## AIPlayer node builds the perception (its position + opponent positions) and applies
## the result (movement, passes); a headless MatchEngine.simulate() can call the very
## same functions, so a played and a simulated carrier reason identically.
##
## This is the first slice of the AI brain extraction — the carry-steering and spatial
## queries. Higher-level choices (off-ball runs, pass-target selection, shot intent)
## still live on AIPlayer and will move here in later increments.
##
## Fully deterministic: pure geometry, no randomness — pitch extents come from
## PitchGeometry so the field size has one source of truth.

const SWARM_SPEED := 1.0  # extra speed in getting ready to tackle, at a double_up of 1

# Carrier context-steering — a fan of candidate headings is scored by forward progress
# minus the danger of bodies in that lane, and the best lane is driven, so the carrier
# arcs around defenders toward open ground instead of running into them.
const CARRY_LANES      : Array[float] = [-1.05, -0.7, -0.35, 0.0, 0.35, 0.7, 1.05]
const CARRY_LOOKAHEAD  := 160.0   # px ahead a candidate lane is scanned for blockers
const CARRY_LANE_WIDTH := 42.0    # px either side of a lane within which a body blocks it

const DRIVE_STAMINA    := 1.0     # how full the bar has to be to dash with nobody near …
const DRIVE_CLEAR      := 0.15    # … and lane_danger() of the way ahead, at most

const GOAL_MOUTH_RANGE := 380.0   # inside this, funnel the carry toward the goal mouth
const EDGE_MARGIN       := 70.0    # start steering back in once this close to a line
const PASS_LANE_RADIUS  := 36.0    # an opponent this close to the pass line cuts it out

# Team shape — off-ball spacing so players never stack on top of each other.
const SEP_RADIUS   := 64.0   # teammates closer than this gently push apart
const SEP_PUSH_MAX := 90.0   # cap on the separation steering offset

# Marking — how far the ball is from a man when his marker is tightest and loosest.
const MARK_TIGHT_RANGE := 120.0
const MARK_LOOSE_RANGE := 420.0
# Defenders give an opponent time out the field but none in front of goal (see danger).
const COVER_DEPTH           := 110.0  # how far goalside of the carrier the second defender waits
const COVER_DEPTH_NEAR_GOAL := 45.0   # …in front of our own goal
const COVER_WIDTH           := 50.0   # …and how far to one side
const DANGER_START := 620.0   # px from our goal at which they start to close up
const DANGER_FULL  := 380.0   # …and inside which they press at once

## What to do with a chance (see finish()).
enum Choice { POINT, GOAL, RUN_ON }

# Shot geometry.
const SHOT_PRESSURE       := 130.0 # in scoring range, an opponent this close rushes the shot
const SHOT_COMPOSURE      := 0.5   # … but stand up to it for at least this many seconds before taking a point
const SHOT_SETTLE         := 3.2   # … and take this many times longer to settle on the ball
const POST_INSET          := 14.0  # keep a goal-attempt aim point just inside the posts
const PLACING             := 26.0  # an AI on the run puts it up to this much more than what it has to spare nearer the keeper. Fewer makes more goals
const MOST_SPARE          := 30.0
const GOAL_ON             := 0.0   # px to spare past the keeper that make a goal worth going for (see goal_chance)
const CLOSE_IN            := 90.0  # px from goal as near as they run for a better look …
const FINISH_ROOM         := 50.0  # … with nobody this close to them
const GOAL_LANE_CLEARANCE := 30.0  # an opponent nearer than this to the shot line blocks a goal
# Clean through, they run at goal and draw back on the way, to strike it from where the keeper is easiest to beat.
const THROUGH_RANGE := 480.0       # px from goal that it counts from
const THROUGH_WIDTH := 30.0        # an opponent this near the way to goal is in it …
const THROUGH_CONE  := 0.45        # … and this much farther for each px ahead, as they can come across
const BEST_LOOK     := 145.0       # px from goal the keeper covers least from
const GOOD_LOOK     := 8.0         # px to spare that are worth striking it for sooner
const LAST_LOOK     := 1.0         # … and that are still worth a go, from where they can't do any better
const GOES_FOR_IT   := 0.4         # how often they go for goal there, and don't take the sure point (times Difficulty.ambition)
const SURE_POINT    := 230.0       # px from goal that they take that from
const SNATCHED      := 0.72        # share of its charge that a shot needs to be got away early, with a tackle coming
const CUT_IN        := 60.0        # px either side of the middle that they run for the front of goal, from out wide
const CHASED        := 170.0       # px to somebody chasing that has them dash
const LAST_MOMENT   := 60.0        # … and that makes them settle for what there is
# A pass that puts somebody clean through is worth giving at any time.
const SET_UP_GAIN   := 50.0        # px nearer goal than the passer …
const SET_UP_LONGEST := 300.0      # … and the longest pass for it
# Out of reach of a tackle, a pass has to get them somewhere.
const IN_TROUBLE    := 62.0        # px to an opponent that makes any pass a good one
const WORTH_PASSING := 40.0        # px nearer goal that one has to go otherwise
const BRAVE_SHOT_CHANCE := 0.5     # how often a shooter goes low at goal with somebody in the way

## With a person the nearest to them, times how near they have to be to make an AI on the ball look for a pass, and
## times how long it holds on first.
const PERSON_WARY      := 1.3
const PERSON_COMPOSURE := 0.6
## Times CROWDED_RANGE (and then Difficulty.awareness) and IN_TROUBLE, against a team with a person in it: their ring
## starts to fill from farther out than an AI's tackle, and they can take over whoever is nearest.
const PERSON_REACH     := 1.25

# Off-ball positioning — the zonal block's slide toward the ball. Forwards' holding
# spots and runs live in TeamPlanner.
const SHIFT_X_MAX := 200.0   # how far the zonal block slides toward the ball (x)
const SHIFT_Y_MAX := 110.0   # …and (y)
# Choosing a pass. A kick has to be charged, which is when a tackle comes quickest, so with
# an opponent on top of them a carrier favours a hand pass.
const CROWDED_RANGE     := 90.0    # an opponent this close starts to put them off a kick
const CROWDED_KICK_COST := 260.0   # …by this much score, once right on top of them
const KICK_BIAS         := 320.0   # what TacticsData.kick_bias is worth to a kick, by score, at its most
# A pass is worked short by choice. A kick loses score for every px past a hand pass, and a long one,
# which goes high enough to be fought for, needs a receiver in plenty of space.
const KICK_COST_PER_PX  := 1.5
const LONGEST_PASS      := 575.0   # px, the farthest an AI looks for somebody to kick to
const LONG_KICK         := 300.0   # px from which a kick goes high (see HighBall.MIN_PEAK)
const LONG_KICK_COST    := 400.0
const LONG_KICK_OPEN    := 160.0   # px of space round the receiver; half as much for a team told to kick it long
const LONG_KICK_FORCED  := 30.0    # …unless a tackler this close forces it (see should_wait_to_pass)
const CONTESTED_COST    := 2000.0  # score lost without that space, so that any other pass comes first
const KICKOUT_OPEN         := 110.0      # …and one this close rules out a kickout to them
const LAST_RESORT_RANGE    := 45.0       # px to a tackler before a pass that could be cut out is worth a try
const RISKY_PASS_COST      := 400.0      # score lost by a pass that could be cut out
const LOOK_AGAIN           := 0.25       # seconds before trying another pass, after thinking better of a kick
const CHANGE_FREE          := 70.0       # px of space round a team-mate it is worth changing a kick to
const MARKED_RADIUS        := 56.0       # a receiver with an opponent this close is too marked
# A carrier about to be tackled with no such pass on throws a hand pass in hope, which can be cut out,
# rather than be caught with the ball.
const HURRY_RANGE  := 60.0    # px to a tackler that brings it on
const HURRY_LANE   := 12.0    # an opponent this close to the line of it is right in the way
const HURRY_MARKED := 26.0    # …and one this close to the receiver has them covered
const HURRY_BACK   := 110.0   # px backwards it may go


## The carrier's desired heading before avoidance: toward the goal mouth when in range
## (so an off-centre carrier converges on a shooting position instead of running along
## the end line), otherwise downfield — steered back infield near a touchline or end
## line so it doesn't dribble out of bounds and force a restart.
static func carry_heading(pos: Vector2, goal_centre: Vector2, attack_dir: Vector2) -> Vector2:
	if pos.distance_to(goal_centre) < GOAL_MOUTH_RANGE:
		var to_goal := goal_centre - pos
		return to_goal.normalized() if to_goal.length() > 0.01 else attack_dir
	var drive := attack_dir
	if absf(pos.y) > PitchGeometry.HALF_WIDTH - EDGE_MARGIN:
		drive.y -= signf(pos.y) * 1.3
	if absf(pos.x) > PitchGeometry.HALF_LENGTH - EDGE_MARGIN:
		drive.x -= signf(pos.x) * 1.3
	return drive.normalized()


## How blocked a candidate carry lane (`dir` from `pos`) is: opponents standing ahead
## within CARRY_LOOKAHEAD and close to the lane add danger, weighted by how central and
## how near they are. 0 = a clear run.
static func lane_danger(pos: Vector2, dir: Vector2, enemy_positions: Array) -> float:
	var danger := 0.0
	for ep in enemy_positions:
		var e: Vector2 = ep
		var rel := e - pos
		var along := rel.dot(dir)
		if along <= 0.0 or along > CARRY_LOOKAHEAD:
			continue   # behind us, or beyond how far we look ahead
		var lateral := (rel - dir * along).length()
		if lateral > CARRY_LANE_WIDTH:
			continue   # not in this lane
		var lat_w  := 1.0 - lateral / CARRY_LANE_WIDTH   # central blockers are worse
		var near_w := 1.0 - along / CARRY_LOOKAHEAD      # closer blockers are worse
		danger += lat_w * near_w
	return danger


## True if a carrier with a full bar should dash into the open ground ahead of them, for a team that runs at
## people (TacticsData.drive_for). That always leaves a dash to get away from a tackler with.
static func drives_on(tactics: TacticsData, possession_age: float, stamina: float, pos: Vector2, dir: Vector2,
		enemy_positions: Array) -> bool:
	return possession_age < tactics.drive_for and stamina >= DRIVE_STAMINA and lane_danger(pos, dir, enemy_positions) < DRIVE_CLEAR


## Context-steering: choose the carry heading that best trades forward progress for a
## clear lane, so the carrier veers around a defender toward open ground rather than
## running into them and stalling. Samples a fan of headings around the goal-seeking
## direction, scores each by progress minus lane danger (× `avoidance`), returns the
## winner. Deterministic — no RNG.
static func carry_steer_dir(pos: Vector2, goal_centre: Vector2, attack_dir: Vector2,
		enemy_positions: Array, avoidance: float) -> Vector2:
	var goal_dir := carry_heading(pos, goal_centre, attack_dir)
	var best_dir := goal_dir
	var best_score := -INF
	for off in CARRY_LANES:
		var cand := goal_dir.rotated(off)
		var progress := cand.dot(goal_dir)   # 1 dead ahead … less to the sides
		var score := progress - lane_danger(pos, cand, enemy_positions) * avoidance
		if score > best_score:
			best_score = score
			best_dir   = cand
	return best_dir


## Distance from `point` to the nearest of `positions` (INF if there are none) — a read
## on how open a spot is, or how pressured the carrier is.
static func nearest_distance(point: Vector2, positions: Array) -> float:
	var best := INF
	for p in positions:
		var d: float = (p as Vector2).distance_to(point)
		if d < best:
			best = d
	return best


## True if any of `enemy_positions` stands close enough to the line from→to to cut out
## a pass (only opponents *between* passer and target count).
static func pass_lane_blocked(from: Vector2, to: Vector2, enemy_positions: Array,
		radius: float = PASS_LANE_RADIUS) -> bool:
	var seg := to - from
	var len2 := seg.length_squared()
	if len2 < 1.0:
		return false
	for ep in enemy_positions:
		var e: Vector2 = ep
		var t := (e - from).dot(seg) / len2
		if t <= 0.05 or t >= 1.0:
			continue   # only opponents between passer and target block the lane
		if e.distance_to(from + seg * t) < radius:
			return true
	return false


## Off-ball spacing nudge: steer away from any team-mate who has crept within
## SEP_RADIUS, so players spread into distinct lanes instead of stacking. `pos` is the
## mover; `teammate_positions` may include `pos` itself (it is skipped by distance).
static func separation(pos: Vector2, teammate_positions: Array) -> Vector2:
	var push := Vector2.ZERO
	for tp in teammate_positions:
		var m: Vector2 = tp
		var off := pos - m
		var d := off.length()
		if d > 0.01 and d < SEP_RADIUS:
			push += off / d * (SEP_RADIUS - d)
	return push.limit_length(SEP_PUSH_MAX)


## Aim point inside the goal for a goal attempt: near whichever post the keeper, at `keeper`, is less able to cover.
## INF when there is no keeper to read.
static func goal_aim_point(pos: Vector2, goal_centre: Vector2, keeper: Vector2) -> Vector2:
	var inside := Vector2(0.0, PitchGeometry.GOAL_HW - POST_INSET)
	var first := goal_centre + (inside if pos.y <= 0.0 else -inside)
	var other := goal_centre * 2.0 - first
	if not keeper.is_finite():
		return first
	return first if goal_chance(pos, first, keeper) >= goal_chance(pos, other, keeper) else other


## px to spare past the keeper with a goal attempt from `pos` at `aim`. Below 0 they get there.
static func goal_chance(pos: Vector2, aim: Vector2, keeper: Vector2) -> float:
	return Goalkeeping.beaten_by(keeper, pos, aim, BallPhysics.goal_speed(AIPlayer.AI_GOAL_POWER)) if keeper.is_finite() else INF


## What a shooter close to goal does, with `spare` from goal_chance(): goes for it if the keeper can be beaten, runs on for
## a better look if nobody is near, and otherwise taps over the point. `is_clear` is whether nobody is in the way, or they
## don't mind (see shoots_through). `all_in` is for a team that needs a goal, who never settle for the point.
static func finish(spare: float, dist_goal: float, is_clear: bool, room: float, all_in: bool) -> Choice:
	if is_clear and spare >= GOAL_ON:
		return Choice.GOAL
	if is_clear and dist_goal > CLOSE_IN and room > FINISH_ROOM:
		return Choice.RUN_ON
	return Choice.GOAL if all_in else Choice.POINT


## True if nobody but the keeper is between `pos` and the goal, or could get across in time. Somebody chasing doesn't count.
static func is_through(pos: Vector2, goal_centre: Vector2, outfield_enemy_positions: Array) -> bool:
	var dist := pos.distance_to(goal_centre)
	if dist > THROUGH_RANGE or dist < 1.0:
		return false
	var dir := (goal_centre - pos) / dist
	for ep in outfield_enemy_positions:
		var rel: Vector2 = ep - pos
		var along := rel.dot(dir)
		if along > 0.0 and along < dist and (rel - dir * along).length() < THROUGH_WIDTH + along * THROUGH_CONE:
			return false
	return true


## The way somebody clean through at `pos` runs: in front of goal, where there is most to aim at.
static func way_through(pos: Vector2, goal_centre: Vector2) -> Vector2:
	var front := Vector2(goal_centre.x - signf(goal_centre.x) * BEST_LOOK * 0.75, clampf(pos.y, -CUT_IN, CUT_IN))
	return pos.direction_to(front if absf(goal_centre.x - pos.x) > BEST_LOOK * 0.75 else goal_centre)


## px to spare past the keeper for a goal attempt from `at`, once the keeper has moved to cover it.
static func look_from(at: Vector2, goal_centre: Vector2) -> float:
	var keeper := Goalkeeping.guard_spot(at, goal_centre.x)
	return goal_chance(at, goal_aim_point(at, goal_centre, keeper), keeper)


## True if somebody clean through goes for goal rather than a point. `roll` is 0 to 1, made once in each run with the
## ball. A team that only needs a point takes one, and one that needs a goal always goes for it.
static func goes_for_goal(roll: float, tactics: TacticsData, ambition := 1.0) -> bool:
	return not tactics.wants_point and roll < lerpf(GOES_FOR_IT * ambition, 1.0, tactics.goal_appetite)


## px from goal that somebody running at `speed` draws back from to take the sure point.
static func sure_point_from(speed: float) -> float:
	return SURE_POINT + speed * KickPower.charge_time(point_power(SURE_POINT))


## The way a player lining up a shot for two runs: across the front of the arc, towards the side of the `foot` they like,
## which curls it well and keeps them outside.
static func way_across(pos: Vector2, goal_centre: Vector2, foot: PlayerData.Foot) -> Vector2:
	var left := pos.direction_to(goal_centre).orthogonal()
	return left if foot == PlayerData.Foot.LEFT else -left


## Whether somebody clean through should draw back now, if that has them strike the ball at `at`.
static func is_time_to_strike(at: Vector2, goal_centre: Vector2) -> bool:
	return at.distance_to(goal_centre) <= BEST_LOOK or look_from(at, goal_centre) >= GOOD_LOOK


## Where an AI on the run really goes for, having picked `aim`: not always as near the post as they would like.
static func placed(aim: Vector2, spare: float, rng: RandomNumberGenerator, care := 1.0) -> Vector2:
	return Vector2(aim.x, aim.y - signf(aim.y) * rng.randf() * (clampf(spare, 0.0, MOST_SPARE) + PLACING) * care)


## True if the lane from `pos` to `aim` is clear enough to drive a goal shot through —
## no outfield opponent sits across its first stretch. Pass only OUTFIELD opponents;
## the keeper is ignored here (beating them is the save roll's job). Blocked → take the point.
static func goal_lane_clear(pos: Vector2, aim: Vector2, outfield_enemy_positions: Array) -> bool:
	var to_goal := aim - pos
	var dist := to_goal.length()
	if dist < 1.0:
		return true
	var dir := to_goal / dist
	for ep in outfield_enemy_positions:
		var e: Vector2 = ep
		var rel := e - pos
		var along := rel.dot(dir)
		if along <= 0.0 or along > dist:
			continue   # behind the shooter or beyond the goal
		var lateral := (rel - dir * along).length()
		if lateral < GOAL_LANE_CLEARANCE:
			return false
	return true


## True if a shooter close to goal goes for it even with somebody in the way, rather than tapping
## over a point. `roll` is 0 to 1, made once as they draw back, so that they don't change their
## mind. It is what makes getting in front of a shot worth it: a low ball is the easiest to block.
static func shoots_through(roll: float, goal_appetite: float = 0.0) -> bool:
	return roll < lerpf(BRAVE_SHOT_CHANCE, 1.0, goal_appetite)


## Goalside marking spot — stand between the marked man (`mark_target_pos`) and our
## goal (`own_goal`) so he must beat us to receive or shoot. Separation is added by
## the caller.
static func marking_position(mark_target_pos: Vector2, own_goal: Vector2, mark_goalside: float) -> Vector2:
	var to_goal := own_goal - mark_target_pos
	if to_goal.length() > 0.01:
		to_goal = to_goal.normalized()
	return mark_target_pos + to_goal * mark_goalside


## How far goalside to mark a man: tight when the ball is near him, looser the further
## away it is, so a pass across the pitch finds a receiver with time to turn.
static func mark_gap(mark_target_pos: Vector2, ball_pos: Vector2, own_goal: Vector2,
		tight: float, loose: float) -> float:
	var room := smoothstep(MARK_TIGHT_RANGE, MARK_LOOSE_RANGE, mark_target_pos.distance_to(ball_pos))
	return lerpf(tight, loose, room * (1.0 - danger(mark_target_pos, own_goal)))


## How urgently a defender must deal with an opponent at `pos`: 0 out the field, rising to
## 1 in front of goal, where nobody can be given time.
static func danger(pos: Vector2, own_goal: Vector2) -> float:
	return 1.0 - smoothstep(DANGER_FULL, DANGER_START, pos.distance_to(own_goal))


## Seconds a carrier at `carrier_pos` is given before the presser goes in.
static func patience_at(carrier_pos: Vector2, own_goal: Vector2, patience: float) -> float:
	return patience * (1.0 - danger(carrier_pos, own_goal))


## How close an opponent must be for a carrier `dist_goal` from goal to feel pressured.
## In scoring range they react sooner, and take the point rather than carry on to the goal.
static func pressure_range(dist_goal: float, point_range: float, trigger: float) -> float:
	return maxf(trigger, SHOT_PRESSURE) if dist_goal < point_range else trigger


## How long a carrier `dist_goal` from goal stays under pressure before giving the ball up. With goal in
## reach nobody hurries, at any difficulty, or they would tap over every chance of a goal.
static func composure_at(dist_goal: float, composure: float) -> float:
	return maxf(composure, SHOT_COMPOSURE) if dist_goal < AIPlayer.POINT_RANGE else composure


## How long a player who has just got the ball `dist_goal` from goal takes to settle on it, for the same reason.
## `haste` is Difficulty.settle, which a better side has less of: but with goal in reach they take their time too. Hurrying
## there as well left All-Ireland teams without one goal in 24 halves against a person.
static func settle_time(dist_goal: float, haste := 1.0) -> float:
	return AIPlayer.DECISION_DELAY * (SHOT_SETTLE * maxf(haste, 1.0) if dist_goal < AIPlayer.POINT_RANGE else haste)


## Where the presser goes: holding off goalside of the carrier at first, then onto the ball
## once the carrier has had it for `patience` seconds. Near our goal there is no waiting.
static func press_target(carrier_pos: Vector2, own_goal: Vector2, held_for: float,
		patience: float, contain_distance: float) -> Vector2:
	if held_for >= patience_at(carrier_pos, own_goal, patience):
		return carrier_pos
	return marking_position(carrier_pos, own_goal, contain_distance)


## Where the second defender covers: goalside of the carrier and to one side (`side` ±1),
## shutting the way through. In front of goal they step in and stand in the way. `double_up` is
## how much of the way to the ball they go instead (see TacticsData).
static func cover_position(carrier_pos: Vector2, own_goal: Vector2, side: float,
		double_up: float = 0.0) -> Vector2:
	var goalside := (own_goal - carrier_pos).normalized()
	var near := danger(carrier_pos, own_goal)
	var stay := 1.0 - double_up
	return carrier_pos + goalside * lerpf(COVER_DEPTH, COVER_DEPTH_NEAR_GOAL, near) * stay \
			+ Vector2(-goalside.y, goalside.x) * side * lerpf(COVER_WIDTH, 0.0, near) * stay


## How much faster an AI is ready to tackle another AI when their team sends a second player in
## (TacticsData.double_up): there is less room to turn away into. 1 for teams that don't.
static func swarm_rate(double_up: float) -> float:
	return 1.0 + double_up * SWARM_SPEED


## The zonal slot for a player whose formation home is `home_position`, with the whole
## block sliding toward the ball so each player keeps their lane instead of converging.
## `width` scales the lane's spread off centre. Separation is added by the caller.
static func tactical_position(home_position: Vector2, ball_pos: Vector2, width: float) -> Vector2:
	var shift_x := clampf(ball_pos.x * 0.40, -SHIFT_X_MAX, SHIFT_X_MAX)
	var shift_y := clampf(ball_pos.y * 0.30, -SHIFT_Y_MAX, SHIFT_Y_MAX)
	var tx := clampf(home_position.x + shift_x, 40.0 - PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_LENGTH - 40.0)
	var ty := clampf(home_position.y * width + shift_y, -540.0, 540.0)
	return Vector2(tx, ty)


## Score a team-mate at `candidate` as a pass option for a carrier at `from`: rewards
## forward progress (along `attack_dir`), an open receiver, and a through ball nearer
## goal. Returns -INF for an ineligible option — a pass too far backwards, a lane an
## opponent would cut out, a too-tightly-marked receiver, or a kick so long it would be
## wild — so the caller skips it. One an opponent could step into, if they read it in
## `expected_read` seconds, scores badly (see should_wait_to_pass).
static func pass_target_score(candidate: Vector2, from: Vector2, goal_centre: Vector2,
		attack_dir: Vector2, enemy_positions: Array, kick_bias: float = 0.0,
		expected_read: float = PassCut.EXPECTED_READ, crowded := CROWDED_RANGE) -> float:
	var advance := (candidate - from).dot(attack_dir)
	if advance < -60.0:
		return -INF   # don't pass deep backwards into our own danger zone
	if pass_lane_blocked(from, candidate, enemy_positions):
		return -INF   # an opponent would cut it out
	var openness := nearest_distance(candidate, enemy_positions)
	if openness < MARKED_RADIUS:
		return -INF   # too tightly marked — the receiver gets tackled at once
	var kick_cost := 0.0
	var dist := from.distance_to(candidate)
	if dist > AIPlayer.HAND_PASS_RANGE:
		if dist > LONGEST_PASS:
			return -INF   # needs a charge into the red
		var pressure := nearest_distance(from, enemy_positions)
		kick_cost = CROWDED_KICK_COST * maxf(0.0, 1.0 - pressure / crowded) \
				- kick_bias * KICK_BIAS + (dist - AIPlayer.HAND_PASS_RANGE) * KICK_COST_PER_PX
		if dist > LONG_KICK:
			kick_cost += LONG_KICK_COST
			if is_contested_kick(from, candidate, enemy_positions, kick_bias):
				kick_cost += CONTESTED_COST
	# Reward forwards who have run closer to goal than the carrier — the through ball to
	# a runner in behind, not the safe square pass.
	var goal_gain := from.distance_to(goal_centre) - candidate.distance_to(goal_centre)
	var risk := RISKY_PASS_COST if PassCut.is_risky(from, candidate, enemy_positions, expected_read) else 0.0
	return advance + openness * 0.4 + maxf(0.0, goal_gain) * 0.5 - kick_cost - risk


## True if a pass from `from` to `spot` puts somebody clean through.
static func sets_up(from: Vector2, spot: Vector2, goal_centre: Vector2, outfield_enemy_positions: Array,
		expected_read: float = PassCut.EXPECTED_READ) -> bool:
	return from.distance_to(spot) <= SET_UP_LONGEST \
			and from.distance_to(goal_centre) - spot.distance_to(goal_centre) >= SET_UP_GAIN \
			and is_through(spot, goal_centre, outfield_enemy_positions) \
			and nearest_distance(spot, outfield_enemy_positions) > MARKED_RADIUS \
			and is_lane_safe(from, spot, outfield_enemy_positions, expected_read)


## True if a carrier at `from` should give a pass to `spot` with the nearest opponent `nearest` px away: to get out of
## trouble, or to get somewhere.
static func is_worth_passing(from: Vector2, spot: Vector2, goal_centre: Vector2, nearest: float,
		trouble := IN_TROUBLE) -> bool:
	return nearest <= trouble or from.distance_to(goal_centre) - spot.distance_to(goal_centre) >= WORTH_PASSING


## Score a team-mate at `candidate` for a hand pass by a carrier at `from` who is about to be tackled and has
## nobody better, or -INF. It only has to have a chance of getting there.
static func hurried_pass_score(candidate: Vector2, from: Vector2, attack_dir: Vector2, enemy_positions: Array) -> float:
	var advance := (candidate - from).dot(attack_dir)
	var openness := nearest_distance(candidate, enemy_positions)
	if from.distance_to(candidate) > AIPlayer.HAND_PASS_RANGE or advance < -HURRY_BACK or openness < HURRY_MARKED \
			or pass_lane_blocked(from, candidate, enemy_positions, HURRY_LANE):
		return -INF
	return advance * 0.5 + openness


## True if a kick from `from` would go high and come down to a fight for it.
static func is_contested_kick(from: Vector2, spot: Vector2, enemy_positions: Array, kick_bias: float) -> bool:
	return from.distance_to(spot) > LONG_KICK \
			and nearest_distance(spot, enemy_positions) < LONG_KICK_OPEN * (1.0 - 0.5 * kick_bias)


## True if a carrier at `from` had better keep the ball than pass to `spot`: an opponent could
## cut it out or fight for it, and there is no tackler right there to force it.
static func should_wait_to_pass(from: Vector2, spot: Vector2, enemy_positions: Array, kick_bias: float = 0.0,
		expected_read: float = PassCut.EXPECTED_READ) -> bool:
	var pressure := nearest_distance(from, enemy_positions)
	return (pressure > LAST_RESORT_RANGE and PassCut.is_risky(from, spot, enemy_positions, expected_read)) \
			or (pressure > LONG_KICK_FORCED and is_contested_kick(from, spot, enemy_positions, kick_bias))


## True if nobody could cut out a pass from `from` to `spot`, reading it in `expected_read` seconds.
static func is_lane_safe(from: Vector2, spot: Vector2, enemy_positions: Array,
		expected_read: float = PassCut.EXPECTED_READ) -> bool:
	return not pass_lane_blocked(from, spot, enemy_positions) \
			and not PassCut.is_risky(from, spot, enemy_positions, expected_read)


## True if a carrier who has just found the way to `planned` shut can kick to `spot` instead: safe, forward,
## to somebody free, and no longer than the kick they have charged.
static func can_change_to(from: Vector2, spot: Vector2, planned: Vector2, attack_dir: Vector2, enemy_positions: Array,
		expected_read: float = PassCut.EXPECTED_READ) -> bool:
	var dist := from.distance_to(spot)
	return dist <= from.distance_to(planned) and dist <= LONG_KICK and (spot - from).dot(attack_dir) > 0.0 \
			and nearest_distance(spot, enemy_positions) > CHANGE_FREE and is_lane_safe(from, spot, enemy_positions, expected_read)


## True if a kickout can go to a team-mate the ball would meet at `candidate`. They must be
## clearly free: losing a short kickout gives away a chance at goal.
static func is_kickout_option(candidate: Vector2, from: Vector2, enemy_positions: Array) -> bool:
	return from.distance_to(candidate) <= LONGEST_PASS \
			and nearest_distance(candidate, enemy_positions) >= KICKOUT_OPEN \
			and not pass_lane_blocked(from, candidate, enemy_positions)


## How far from goal a carrier taps over a simple point, unless the way to goal is open.
static func easy_point_range(tactics: TacticsData) -> float:
	return AIPlayer.EASY_POINT_RANGE * tactics.shot_range * (1.0 - tactics.goal_appetite)


## How far from goal a carrier under pressure with no pass on takes a point. A team told to
## work the ball closer won't shoot from right out here.
static func hurried_point_range(tactics: TacticsData) -> float:
	return AIPlayer.POINT_RANGE * minf(tactics.shot_range, 1.0) * (1.0 - tactics.goal_appetite)


## Power for an AI's point attempt from `dist_goal`: more from further out, never past the green.
static func point_power(dist_goal: float) -> float:
	return clampf(dist_goal / AIPlayer.POINT_RANGE, 0.45, KickPower.RISKY_FROM)
