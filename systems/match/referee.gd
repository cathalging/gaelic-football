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

## A card shown for a foul (see Discipline). Sent to guests as numbers, so only add to the end.
enum Card { NONE, YELLOW, RED, BLACK }

# ── Referee geometry (px from the relevant goal/end line) ─────────────────────────
const SMALL_SQ_DEPTH := 58.0     # small rectangle — kickouts & square-ball checks
const SMALL_SQ_HW    := 91.0
const LARGE_SQ_DEPTH := 170.0    # large rectangle (13 m line) — penalty area
const LARGE_SQ_HW    := 124.0
const FORTY_FIVE_X   := PitchGeometry.HALF_LENGTH - 585.0   # |x| of the 45 m line
const ARC_RADIUS     := 520.0    # the 40 m arc, from the middle of the goal: a kick from outside it is worth two
const TWENTY_LINE    := 260.0    # the 20 m line, from the end line
const D_RADIUS       := 169.0    # the D: 13 m from the middle of the 20 m line, on the side away from goal
const ARC_LINE       := 5.0      # px inside it that still counts as on the line
const PENALTY_DIST   := 143.0    # penalty spot, 11 m out from goal
const SET_PIECE_RETREAT := 170.0 # opposition must stand 13 m back from the ball

# ── Scoring ───────────────────────────────────────────────────────────────────--
const SCORE_MARGIN := 4.0   # px past a post's centre that still counts: the drawn post's outer edge

# ── AI tackle odds (shared by the played match and the headless sim) ──────────────
# An in-range eligible AI defender commits with AI_TACKLE_CHANCE per physics frame,
# then one seeded roll decides the outcome: < PERFECT → clean steal; < SUCCESS (and
# ≥ perfect) → ball knocked loose; otherwise a failed tackle, which is occasionally a
# foul (a little more often from behind). The defender's tackling attribute scales the
# success bands at the call site. A person's tackle is timed instead (see TackleRules).
const AI_TACKLE_CHANCE  := 0.032   # per-frame chance an in-range defender commits
const AI_PERFECT_CHANCE := 0.30   # roll < this               → clean steal
const AI_SUCCESS_CHANCE := 0.65   # roll < this (and ≥ above) → knock loose; else fail
const AI_FOUL_FRONT     := 0.06   # chance a failed front/side tackle is a foul
const FOUL_BITE         := 10.0   # how sharply fouls rise with TacticsData.tackle_bite
const AI_FOUL_BEHIND    := 0.20   # chance a failed behind tackle is a foul
# A foul knocks the carrier over and the ball out of their hands, unless they stay on
# their feet and keep it. Nobody rides a tackle from behind.
const STAY_UP_CHANCE    := 0.40
## How much a gap in ability swings an AI tackle: at a gap of 50 between the tackler's
## tackling and the carrier's hold on the ball, the odds change by this fraction.
const TACKLE_CONTEST_SPREAD := 2.0
## The same for how soon a tackle is ready, which is what a person feels. It is never more than
## TACKLE_SPEED_MOST times quicker or slower.
const TACKLE_SPEED_SPREAD := 1.0
const TACKLE_SPEED_MOST   := 1.5
## What a point of strength counts for in a tackle, against a point of tackling.
const STRENGTH_WORTH := 0.4


## Multiplier on the AI tackle odds above, from the tackler's tackling against how well the
## carrier keeps the ball (passing and pace), and which of them is stronger. Evenly matched players give exactly 1. A null
## player counts as 50 for everything.
static func tackle_contest(tackler: PlayerData, carrier: PlayerData,
		tackler_ability: float = 1.0, carrier_ability: float = 1.0) -> float:
	return maxf(1.0 + _tackle_gap(tackler, carrier, tackler_ability, carrier_ability) / 50.0 \
			* TACKLE_CONTEST_SPREAD, 0.1)


## How much sooner `tackler` is ready to tackle `carrier` than for two who are evenly matched: over 1 for
## a good or strong tackler, and under it against somebody strong or who keeps the ball well. Tackling is
## judged by what is usual in their position, or an ordinary forward's ring would never fill before a
## carrier running at them was past.
static func tackle_speed(tackler: PlayerData, carrier: PlayerData,
		tackler_ability: float = 1.0, carrier_ability: float = 1.0) -> float:
	var gap := _tackle_gap(tackler, carrier, tackler_ability, carrier_ability)
	if tackler != null:
		gap -= PlayerFactory.ROLE_BIAS[tackler.position].get("tackling", 0)
	return clampf(1.0 + gap / 50.0 * TACKLE_SPEED_SPREAD, 1.0 / TACKLE_SPEED_MOST, TACKLE_SPEED_MOST)


## How often a player who is fouled stays up and keeps the ball.
static func stay_up_chance(tackler: PlayerData, carrier: PlayerData) -> float:
	return clampf(STAY_UP_CHANCE - (strength_gap(tackler, carrier) - Trademarks.keeping(carrier)) / 100.0, 0.1, 0.8)


## How much stronger `tackler` is than `carrier` (see PlayerStyle.strength_of).
static func strength_gap(tackler: PlayerData, carrier: PlayerData) -> float:
	if tackler == null or carrier == null:
		return 0.0
	return PlayerStyle.strength_of(Appearance.look_of(tackler)) - PlayerStyle.strength_of(Appearance.look_of(carrier))


static func _tackle_gap(tackler: PlayerData, carrier: PlayerData,
		tackler_ability: float, carrier_ability: float) -> float:
	var tackling := (tackler.tackling + Trademarks.tackling(tackler)) * tackler_ability if tackler != null else 50.0
	var keeping := ((carrier.passing + carrier.pace) * 0.5 + Trademarks.keeping(carrier)) * carrier_ability if carrier != null else 50.0
	return tackling - keeping + strength_gap(tackler, carrier) * STRENGTH_WORTH


## How often a failed tackle is a foul, against the usual, for a team whose TacticsData.tackle_bite
## is `bite`. Going in harder costs more than it wins.
static func foul_rate(bite: float) -> float:
	return pow(bite, FOUL_BITE)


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


## True if a player at `pos` is on or outside the 40 m arc in front of the goal at `goal_centre`.
static func is_outside_arc(pos: Vector2, goal_centre: Vector2) -> bool:
	return pos.distance_to(goal_centre) >= ARC_RADIUS - ARC_LINE


## `pos`, or the nearest place to it where a player may stand while a penalty is taken at the end
## `end_sign`: outside the 20 m line and the D.
static func clear_of_penalty(pos: Vector2, end_sign: float) -> Vector2:
	var line := PitchGeometry.HALF_LENGTH - TWENTY_LINE
	var middle := Vector2(line * end_sign, 0.0)
	var out := Vector2(minf(pos.x * end_sign, line) * end_sign, pos.y)
	var gap := out - middle
	if gap.length() >= D_RADIUS:
		return out
	return middle + (gap.normalized() if gap.length() > 0.01 else Vector2(-end_sign, 0.0)) * D_RADIUS


## True if a ball crossing an end line at `y` passes between the posts.
static func between_posts(y: float) -> bool:
	return absf(y) <= PitchGeometry.GOAL_HW + SCORE_MARGIN


## True once a ball at `pos` is over a sideline or an end line. Between the posts counts too:
## a score is judged first (scoring_verdict), so a ball in the goal that didn't score is dead.
static func is_out(pos: Vector2) -> bool:
	return absf(pos.y) > PitchGeometry.HALF_WIDTH or absf(pos.x) >= PitchGeometry.HALF_LENGTH


## Judge whether the ball's path between two frames scored. Sweeps the segment
## prev→cur against both goal lines (interpolating the crossing point and arc height),
## so a fast or just-landed shot can't slip through. Returns one of:
##   {scored = false}                     — no goal-line crossing this frame, or wide
##   {scored = true, attacking, is_goal}  — a score: the attacking team id, and goal
##                                          (driven under the bar) vs point (over it).
##                                          Whether it is worth two is up to where it was
##                                          kicked from (is_outside_arc), and never from a 45
## The caller owns the "is this a shot" guards, applying the score, and the square-ball
## check (which needs player positions — see in_small_square). A square ball is only given
## for a shot straight from a set piece, with an attacker other than the taker in there.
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
	if not between_posts(cross_y):
		return {"scored": false}   # wide
	var cross_h := lerpf(prev_h, cur_h, t)
	return {
		"scored": true,
		"attacking": 0 if goal_sign > 0.0 else 1,
		"is_goal": cross_h <= Ball.CROSSBAR_HEIGHT,
	}
