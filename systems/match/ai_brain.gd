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

# Carrier context-steering — a fan of candidate headings is scored by forward progress
# minus the danger of bodies in that lane, and the best lane is driven, so the carrier
# arcs around defenders toward open ground instead of running into them.
const CARRY_LANES      : Array[float] = [-1.05, -0.7, -0.35, 0.0, 0.35, 0.7, 1.05]
const CARRY_LOOKAHEAD  := 160.0   # px ahead a candidate lane is scanned for blockers
const CARRY_LANE_WIDTH := 42.0    # px either side of a lane within which a body blocks it

const GOAL_MOUTH_RANGE := 380.0   # inside this, funnel the carry toward the goal mouth
const EDGE_MARGIN       := 70.0    # start steering back in once this close to a line
const PASS_LANE_RADIUS  := 36.0    # an opponent this close to the pass line cuts it out

# Team shape — off-ball spacing so players never stack on top of each other.
const SEP_RADIUS   := 64.0   # teammates closer than this gently push apart
const SEP_PUSH_MAX := 90.0   # cap on the separation steering offset

# Shot geometry.
const POST_INSET          := 14.0  # keep a goal-attempt aim point just inside the posts
const GOAL_LANE_CLEARANCE := 30.0  # an opponent nearer than this to the shot line blocks a goal

# Off-ball positioning — the zonal block's slide toward the ball, and the off-ball
# runner's receiving-spot fan.
const SHIFT_X_MAX := 200.0   # how far the zonal block slides toward the ball (x)
const SHIFT_Y_MAX := 110.0   # …and (y)
const RECEIVE_ANGLES : Array[float] = [-1.0, -0.55, -0.25, 0.0, 0.25, 0.55, 1.0]
const RECEIVE_DISTS  : Array[float] = [100.0, 210.0, 320.0]
const MAX_RECEIVE_DIST     := 540.0      # ignore a run needing an unrealistically long pass
const RECEIVE_LANE_PENALTY := 100000.0   # a blocked passing lane all but rules a spot out
const MARKED_RADIUS        := 56.0       # a receiver with an opponent this close is too marked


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
static func pass_lane_blocked(from: Vector2, to: Vector2, enemy_positions: Array) -> bool:
	var seg := to - from
	var len2 := seg.length_squared()
	if len2 < 1.0:
		return false
	for ep in enemy_positions:
		var e: Vector2 = ep
		var t := (e - from).dot(seg) / len2
		if t <= 0.05 or t >= 1.0:
			continue   # only opponents between passer and target block the lane
		if e.distance_to(from + seg * t) < PASS_LANE_RADIUS:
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


## Aim point inside the goal for a goal attempt: a spot near the post on the side away
## from the keeper, so a well-placed shot beats their reach. `keeper_y` is the enemy
## keeper's y, or NAN when there is no keeper to read.
static func goal_aim_point(pos: Vector2, goal_centre: Vector2, keeper_y: float) -> Vector2:
	var side := 1.0 if pos.y <= 0.0 else -1.0
	if not is_nan(keeper_y) and absf(keeper_y) > 1.0:
		side = -signf(keeper_y)   # opposite side to the keeper
	return Vector2(goal_centre.x, side * (PitchGeometry.GOAL_HW - POST_INSET))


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


## Goalside marking spot — stand between the marked man (`mark_target_pos`) and our
## goal (`own_goal`) so he must beat us to receive or shoot. Separation is added by
## the caller.
static func marking_position(mark_target_pos: Vector2, own_goal: Vector2, mark_goalside: float) -> Vector2:
	var to_goal := own_goal - mark_target_pos
	if to_goal.length() > 0.01:
		to_goal = to_goal.normalized()
	return mark_target_pos + to_goal * mark_goalside


## The zonal slot for a player whose formation home is `home_position`, with the whole
## block sliding toward the ball so each player keeps their lane instead of converging.
## `width` scales the lane's spread off centre. Separation is added by the caller.
static func tactical_position(home_position: Vector2, ball_pos: Vector2, width: float) -> Vector2:
	var shift_x := clampf(ball_pos.x * 0.40, -SHIFT_X_MAX, SHIFT_X_MAX)
	var shift_y := clampf(ball_pos.y * 0.30, -SHIFT_Y_MAX, SHIFT_Y_MAX)
	var tx := clampf(home_position.x + shift_x, -860.0, 860.0)
	var ty := clampf(home_position.y * width + shift_y, -540.0, 540.0)
	return Vector2(tx, ty)


## Score a candidate receiving spot for a runner: reward open space and getting
## goalside of the carrier; all but rule out a spot whose passing lane from the carrier
## is cut, or one so far the pass would be unrealistic. `enemy_positions` are all opponents.
static func receive_spot_score(spot: Vector2, carrier_pos: Vector2, goal_centre: Vector2,
		w_goal: float, enemy_positions: Array) -> float:
	var openness := nearest_distance(spot, enemy_positions)
	var goal_gain := carrier_pos.distance_to(goal_centre) - spot.distance_to(goal_centre)
	var score := openness + maxf(0.0, goal_gain) * w_goal
	if pass_lane_blocked(carrier_pos, spot, enemy_positions):
		score -= RECEIVE_LANE_PENALTY
	if carrier_pos.distance_to(spot) > MAX_RECEIVE_DIST:
		score -= RECEIVE_LANE_PENALTY
	return score


## Pick a spot for an off-ball runner at `pos` to break onto: sample a fan of points
## goalside of itself and choose the most open one in a clear passing lane from the
## carrier, biased toward getting in behind (stronger with `directness`). Deterministic
## — geometric scoring, no RNG. Separation is added by the caller.
static func run_into_space(pos: Vector2, goal_centre: Vector2, attack_dir: Vector2,
		carrier_pos: Vector2, directness: float, enemy_positions: Array) -> Vector2:
	var goal_dir := goal_centre - pos
	goal_dir = goal_dir.normalized() if goal_dir.length() > 0.01 else attack_dir
	var w_goal := 0.4 + directness * 0.6   # direct sides favour the run in behind
	var best := pos
	var best_score := -INF
	for ang in RECEIVE_ANGLES:
		var dir := goal_dir.rotated(ang)
		for dist in RECEIVE_DISTS:
			var spot := pos + dir * dist
			if absf(spot.x) > PitchGeometry.HALF_LENGTH - EDGE_MARGIN \
					or absf(spot.y) > PitchGeometry.HALF_WIDTH - EDGE_MARGIN:
				continue   # would run off the pitch
			var score := receive_spot_score(spot, carrier_pos, goal_centre, w_goal, enemy_positions)
			if score > best_score:
				best_score = score
				best       = spot
	return best


## Score a team-mate at `candidate` as a pass option for a carrier at `from`: rewards
## forward progress (along `attack_dir`), an open receiver, and a through ball nearer
## goal. Returns -INF for an ineligible option — a pass too far backwards, a lane an
## opponent would cut out, or a too-tightly-marked receiver — so the caller skips it.
static func pass_target_score(candidate: Vector2, from: Vector2, goal_centre: Vector2,
		attack_dir: Vector2, enemy_positions: Array) -> float:
	var advance := (candidate - from).dot(attack_dir)
	if advance < -60.0:
		return -INF   # don't pass deep backwards into our own danger zone
	if pass_lane_blocked(from, candidate, enemy_positions):
		return -INF   # an opponent would cut it out
	var openness := nearest_distance(candidate, enemy_positions)
	if openness < MARKED_RADIUS:
		return -INF   # too tightly marked — the receiver gets tackled at once
	# Reward forwards who have run closer to goal than the carrier — the through ball to
	# a runner in behind, not the safe square pass.
	var goal_gain := from.distance_to(goal_centre) - candidate.distance_to(goal_centre)
	return advance + openness * 0.4 + maxf(0.0, goal_gain) * 0.5
