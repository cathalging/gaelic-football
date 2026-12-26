class_name TeamPlanner
extends RefCounted
## TeamPlanner — pure, shared phase and movement targets for a side. Individual
## players still steer and avoid bodies themselves; this class supplies the reason
## for several of them to move together after a turnover instead of orbiting their
## formation homes independently. It is used by both the played match and MatchRunner.

enum Phase { SETTLED_ATTACK, COUNTER_ATTACK, SETTLED_DEFENCE, RECOVERY }


## A team attacks quickly for a short window after it wins a live ball. The side
## which lost it uses the same window to recover centrally before settling into marks.
static func phase_for(team: int, possession_team: int, possession_age: float,
		counter_window: float) -> Phase:
	if possession_team == team:
		return Phase.COUNTER_ATTACK if possession_age < counter_window else Phase.SETTLED_ATTACK
	if possession_team != -1:
		return Phase.RECOVERY if possession_age < counter_window else Phase.SETTLED_DEFENCE
	return Phase.SETTLED_DEFENCE


## Three deep outfielders form rest-defence. They remain available to stop a direct
## counter while the midfield/forward unit makes the attack fluid.
static func is_rest_defender(jersey: int) -> bool:
	return jersey >= 2 and jersey <= 4


## The three inside forwards stay high as immediate long-pass outlets.
static func is_high_outlet(jersey: int) -> bool:
	return jersey >= 13


## Counterattack destination. High outlets stretch the last line; line-breakers
## (the remaining mids/forwards) run beyond or diagonally off the ball carrier.
static func counter_target(pos: Vector2, home: Vector2, carrier_pos: Vector2,
		goal_centre: Vector2, attack_dir: Vector2, jersey: int, width: float) -> Vector2:
	if is_rest_defender(jersey):
		return home
	var lateral_sign := -1.0 if jersey % 2 == 0 else 1.0
	if is_high_outlet(jersey):
		var high := home + attack_dir * 110.0
		high.y = clampf(high.y * width, -PitchGeometry.HALF_WIDTH + 70.0,
			PitchGeometry.HALF_WIDTH - 70.0)
		return _inside_pitch(high)
	var ahead := 210.0 if jersey >= 8 else 135.0
	var run := carrier_pos + attack_dir * ahead + Vector2(0.0, lateral_sign * 145.0 * width)
	# Do not ask a runner already near goal to run through the end line.
	if run.distance_to(goal_centre) < 150.0:
		run = run.lerp(pos, 0.35)
	return _inside_pitch(run)


## Initial recovery targets favour the central corridor and own-goal side of the
## ball. This buys time against a counter without ordering every defender to pile in.
static func recovery_target(home: Vector2, ball_pos: Vector2, own_goal: Vector2) -> Vector2:
	var screen_x := lerpf(home.x, ball_pos.x, 0.28)
	var goal_side := signf(own_goal.x - ball_pos.x)
	screen_x = ball_pos.x + goal_side * absf(screen_x - ball_pos.x)
	return _inside_pitch(Vector2(screen_x, home.y * 0.62 + ball_pos.y * 0.18))


static func _inside_pitch(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, -PitchGeometry.HALF_LENGTH + 45.0, PitchGeometry.HALF_LENGTH - 45.0),
		clampf(pos.y, -PitchGeometry.HALF_WIDTH + 45.0, PitchGeometry.HALF_WIDTH - 45.0))
