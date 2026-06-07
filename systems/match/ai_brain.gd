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
