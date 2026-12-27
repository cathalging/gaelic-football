class_name KickoutRules
extends RefCounted
## KickoutRules — where a kickout is taken from and how far it has to go. Pure, and shared by the
## played match and MatchRunner.
##
## A kickout is kicked from the middle of the 20 m line and must leave the 40 m arc before a
## team-mate of the kicker may play it. Nobody has to think about that: a person's kick always has
## the power to get outside (see least_power), and until it is out the kicking team can't gather it.

const SPOT_X := PitchGeometry.HALF_LENGTH - 260.0   # the 20 m line
const CLEARS := 30.0         # px past the arc that the shortest kickout comes down
const LEAST_FORWARD := 0.12  # of the direction: a kickout can't go sideways or back


static func spot(team: int) -> Vector2:
	return Vector2(signf(Referee.defend_goal_x(team)) * SPOT_X, 0.0)


## True once a ball or a player at `pos` is outside the arc in front of the goal `team` defends.
static func is_out(team: int, pos: Vector2) -> bool:
	return Referee.is_outside_arc(pos, Vector2(Referee.defend_goal_x(team), 0.0))


## True if a kickout by `team` caught at `pos` is a mark: on or past the nearer 45.
static func is_mark(team: int, pos: Vector2) -> bool:
	return pos.x * signf(Referee.attack_goal_x(team)) >= -Referee.FORTY_FIVE_X


## `dir` as a kickout by `team` may go: forward, however little.
static func aim(team: int, dir: Vector2) -> Vector2:
	var way := signf(Referee.attack_goal_x(team))
	if dir.x * way >= LEAST_FORWARD:
		return dir.normalized()
	var across := signf(dir.y) if dir.y != 0.0 else 1.0
	return Vector2(way * LEAST_FORWARD, across * sqrt(1.0 - LEAST_FORWARD * LEAST_FORWARD))


## The power that brings a kick pass from the spot along `dir` down just outside the arc.
static func least_power(team: int, dir: Vector2) -> float:
	var goal_to_spot := spot(team) - Vector2(Referee.defend_goal_x(team), 0.0)
	var along := goal_to_spot.dot(dir)
	var reach := Referee.ARC_RADIUS + CLEARS
	var distance := sqrt(along * along + reach * reach - goal_to_spot.length_squared()) - along
	return BallPhysics.kick_pass_power_for_distance(distance)


## `pos`, or the place straight up the pitch from it where `team` can take their own kickout.
static func outside(team: int, pos: Vector2) -> Vector2:
	var goal := Vector2(Referee.defend_goal_x(team), 0.0)
	var reach := Referee.ARC_RADIUS + CLEARS
	if pos.distance_to(goal) >= reach:
		return pos
	var far := sqrt(maxf(reach * reach - pos.y * pos.y, 0.0))
	return Vector2(goal.x - signf(goal.x) * far, pos.y)
