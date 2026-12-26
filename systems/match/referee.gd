class_name Referee
extends RefCounted
## Referee — the GAA match rules as pure, node-free logic (the rules half of the
## "simulation ≠ presentation" split — see CLAUDE.md). Every function takes plain
## values (positions, teams, ball path) and returns a verdict or a geometric value;
## none of it touches a node, the HUD, RNG or play state. The match scene reads these
## verdicts and *applies* them (moving the ball, transitioning play, awarding set
## pieces) — that mutation stays in the scene. Headless code (MatchEngine.simulate)
## can reuse the same rules, so a played and a simulated fixture judge plays the same.
##
## Geometry is in pixels from the relevant goal/end line (~13 px/m); the pitch extents
## come from PitchGeometry so the field size has one source of truth.

## A card shown for a foul.
enum Card { NONE, YELLOW, RED }

# ── Referee geometry (px from the relevant goal/end line) ─────────────────────────
const SMALL_SQ_DEPTH := 58.0     # small rectangle — kickouts & square-ball checks
const SMALL_SQ_HW    := 91.0
const LARGE_SQ_DEPTH := 170.0    # large rectangle (13 m line) — penalty area
const LARGE_SQ_HW    := 124.0
const FORTY_FIVE_X   := 315.0    # |x| of the 45 m line (900 − 585; see pitch.gd)
const PENALTY_DIST   := 143.0    # penalty spot, 11 m out from goal
const SET_PIECE_RETREAT := 170.0 # opposition must stand 13 m back from the ball

# ── Scoring ───────────────────────────────────────────────────────────────────--
const SCORE_MARGIN := 8.0   # px of leeway outside the posts that still counts a score

# ── Goalkeeper save odds (resolved against the keeper-to-ball gap) ────────────────
const KEEPER_SAVE_SPAN := 95.0   # keeper-to-ball gap over which save odds fall to the floor
const KEEPER_SAVE_MAX  := 0.85   # best save chance (shot right at the keeper)
const KEEPER_SAVE_MIN  := 0.08   # floor save chance (perfectly placed corner)

# ── AI tackle odds (shared by the played match and the headless sim) ──────────────
# An in-range eligible AI defender commits with AI_TACKLE_CHANCE per physics frame,
# then one seeded roll decides the outcome: < PERFECT → clean steal; < SUCCESS (and
# ≥ perfect) → ball knocked loose; otherwise a failed tackle, which is occasionally a
# foul (a little more often from behind). The defender's tackling attribute scales the
# success bands at the call site. A person's tackle is timed instead (see TackleRules).
const AI_TACKLE_CHANCE  := 0.05   # per-frame chance an in-range defender commits
const AI_PERFECT_CHANCE := 0.30   # roll < this               → clean steal
const AI_SUCCESS_CHANCE := 0.65   # roll < this (and ≥ above) → knock loose; else fail
const AI_FOUL_FRONT     := 0.06   # chance a failed front/side tackle is a foul
const AI_FOUL_BEHIND    := 0.20   # chance a failed behind tackle is a foul
# A foul knocks the carrier over and the ball out of their hands, unless they stay on
# their feet and keep it. Nobody rides a tackle from behind.
const STAY_UP_CHANCE    := 0.40


## The opposing team id (0 ↔ 1).
static func other_team(team: int) -> int:
	return 0 if team == 1 else 1


## Goal x-coordinate the given team attacks.
static func attack_goal_x(team: int) -> float:
	return PitchGeometry.HALF_LENGTH if team == 0 else -PitchGeometry.HALF_LENGTH


## Goal x-coordinate the given team defends.
static func defend_goal_x(team: int) -> float:
	return -PitchGeometry.HALF_LENGTH if team == 0 else PitchGeometry.HALF_LENGTH


## Clamp a point to just inside the pitch (used to place set pieces in-bounds).
static func clamp_to_pitch(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, -PitchGeometry.HALF_LENGTH + 20.0, PitchGeometry.HALF_LENGTH - 20.0),
		clampf(pos.y, -PitchGeometry.HALF_WIDTH + 20.0, PitchGeometry.HALF_WIDTH - 20.0)
	)


## True if `pos` is inside the small square at the goal on `goal_sign`'s side.
static func in_small_square(pos: Vector2, goal_sign: float) -> bool:
	return pos.x * goal_sign >= PitchGeometry.HALF_LENGTH - SMALL_SQ_DEPTH \
			and absf(pos.y) <= SMALL_SQ_HW


## True if `pos` is inside the large square (penalty area) on `goal_sign`'s side.
static func in_large_square(pos: Vector2, goal_sign: float) -> bool:
	return pos.x * goal_sign >= PitchGeometry.HALF_LENGTH - LARGE_SQ_DEPTH \
			and absf(pos.y) <= LARGE_SQ_HW


## Keeper save chance for a shot crossing `gap` px from the keeper: a shot straight at
## them is nearly always saved, one placed into the far corner usually beats them. The
## caller rolls this against its own seeded RNG so the outcome stays deterministic.
static func keeper_save_chance(gap: float) -> float:
	var closeness := clampf(1.0 - gap / KEEPER_SAVE_SPAN, 0.0, 1.0)
	return lerpf(KEEPER_SAVE_MIN, KEEPER_SAVE_MAX, closeness)


## Judge whether the ball's path between two frames scored. Sweeps the segment
## prev→cur against both goal lines (interpolating the crossing point and arc height),
## so a fast or just-landed shot can't slip through. Returns one of:
##   {scored = false}                     — no goal-line crossing this frame, or wide
##   {scored = true, attacking, is_goal}  — a score: the attacking team id, and goal
##                                          (driven under the bar) vs point (over it)
## The caller owns the "is this a shot" guards, applying the score, and the square-ball
## check (which needs player positions — see in_small_square).
static func scoring_verdict(prev: Vector2, prev_h: float, cur: Vector2, cur_h: float) -> Dictionary:
	var hl := PitchGeometry.HALF_LENGTH
	var goal_sign := 0.0
	if prev.x < hl and cur.x >= hl:
		goal_sign = 1.0
	elif prev.x > -hl and cur.x <= -hl:
		goal_sign = -1.0
	else:
		return {"scored": false}
	var line_x := goal_sign * hl
	var denom := cur.x - prev.x
	var t := clampf((line_x - prev.x) / denom, 0.0, 1.0) if absf(denom) > 0.001 else 1.0
	var cross_y := lerpf(prev.y, cur.y, t)
	if absf(cross_y) > PitchGeometry.GOAL_HW + SCORE_MARGIN:
		return {"scored": false}   # wide
	var cross_h := lerpf(prev_h, cur_h, t)
	return {
		"scored": true,
		"attacking": 0 if goal_sign > 0.0 else 1,
		"is_goal": cross_h <= Ball.CROSSBAR_HEIGHT,
	}
