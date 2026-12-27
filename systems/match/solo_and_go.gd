class_name SoloAndGo
extends RefCounted
## SoloAndGo — taking a free by playing the ball to yourself and running on, instead of kicking it.
## Pure, and shared by the played match and MatchRunner.
##
## The opposition have been moved back for the free, so it is a head start and not a certain score.

const CLOSEST := 260.0   # px from the end line attacked: not inside the opposition's 20 m line
const ROOM    := 260.0   # an AI goes only with nobody this near …
const AHEAD   := 0.75    # … within about 40 degrees of the way to goal (a cosine)
const CHANCE  := 0.6     # … and then this often, so that it can't be counted on
const AI_WAIT := 0.5     # seconds an AI takes to get going


## True if a free to `team` at `spot` may be taken this way.
static func is_allowed(team: int, spot: Vector2) -> bool:
	return absf(Referee.attack_goal_x(team) - spot.x) > CLOSEST


## True if an AI would like to: allowed, and the way ahead is open.
static func is_on(team: int, spot: Vector2, opponents: Array) -> bool:
	if not is_allowed(team, spot):
		return false
	var ahead := spot.direction_to(Vector2(Referee.attack_goal_x(team), 0.0))
	for at: Vector2 in opponents:
		var off := at - spot
		if off.length() < ROOM and off.normalized().dot(ahead) > AHEAD:
			return false
	return true
