class_name PitchGeometry
extends RefCounted
## Single source of truth for the match pitch's flat-plane geometry (world px).
##
## The whole simulation runs on a flat top-down plane (see PitchProjection for how
## that plane is *drawn* in 2.5D). These half-extents and goal dimensions were
## previously copied — by hand, kept in sync via "# must match pitch.gd" comments —
## across pitch.gd, match_scene.gd, ai_player.gd, crowd.gd, goals.gd and
## pitch_projection.gd. That is fragile: a fourth or fifth copy drifts silently.
##
## Every consumer now sources its own constants from here, e.g.
##   const HALF_LENGTH := PitchGeometry.HALF_LENGTH
## so each file keeps the short local name its body already uses while there is
## exactly one place to change the numbers. Const-only and node-free, referenced
## as `PitchGeometry.HALF_LENGTH` without instantiation (the same pattern as
## PitchProjection and Ball.CROSSBAR_HEIGHT).

# Pitch half-extents, centred on origin (~152 m × 86 m at ~13 px/m). A little longer than the
# 145 m the rules allow, for room to run. Everything near a goal is measured from the end line, so a change
# of HALF_LENGTH only adds or takes away ground in the middle.
const HALF_LENGTH := 990.0   # goal-to-goal      (−HALF_LENGTH … HALF_LENGTH)
const HALF_WIDTH  := 560.0   # sideline-to-sideline (−HALF_WIDTH … HALF_WIDTH)
const PX_PER_METRE := 13.0

# GAA goal mouth half-width (post centre to pitch centre). Widened a touch above the
# real 6.5 m so low shots can score in the tilted view — see pitch.gd / match_scene.gd.
const GOAL_HW := 58.0
# How far the net runs back behind the goal line.
const GOAL_DEPTH := 28.0

# Arc height (world px) of the crossbar. A shot crossing the goal line ABOVE this is
# a point (over the bar); AT or BELOW it is a goal. The ball and pitch both draw
# relative to this, and match_scene scores against it.
const CROSSBAR_HEIGHT := 30.0

# Grass between the lines and the advertising boards.
const RUN_OFF := 48.0


## `pos` moved back in front of the advertising boards, for a body of `radius`.
static func inside_boards(pos: Vector2, radius: float) -> Vector2:
	var most := Vector2(HALF_LENGTH, HALF_WIDTH) + Vector2.ONE * (RUN_OFF - radius)
	return pos.clamp(-most, most)


## `pos` moved out of either goal, for a body of `radius`. Players can't enter the goals: not
## over the line, nor through the net from the side or behind.
static func outside_goals(pos: Vector2, radius: float) -> Vector2:
	var past_front := absf(pos.x) - (HALF_LENGTH - radius)
	var past_back  := HALF_LENGTH + GOAL_DEPTH + radius - absf(pos.x)
	var past_side  := GOAL_HW + radius - absf(pos.y)
	if past_front <= 0.0 or past_back <= 0.0 or past_side <= 0.0:
		return pos
	var end_sign := signf(pos.x)
	if past_front <= past_back and past_front <= past_side:
		return Vector2(pos.x - end_sign * past_front, pos.y)
	if past_back <= past_side:
		return Vector2(pos.x + end_sign * past_back, pos.y)
	return Vector2(pos.x, pos.y + (past_side if pos.y >= 0.0 else -past_side))
