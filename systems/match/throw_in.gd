class_name ThrowIn
extends RefCounted
## ThrowIn — how each half starts: the referee throws the ball up between one player from each team,
## with one more from each waiting at the sideline on halfway. Pure, and shared by the played match and
## MatchRunner. The contest itself is a HighBall.

const SPEED  := 240.0   # px/s straight up, which gives everyone a second and a half
const HEIGHT := 12.0
const APART  := 15.0    # px each contestant stands from the middle
const EDGE   := 25.0    # px inside the sideline that the other one waits


## The two players of a team who line up on halfway, as places in the team: who contests the ball, then
## who waits. They are the two whose own place is nearest the middle.
static func pick(homes: PackedVector2Array) -> Vector2i:
	var first := -1
	var second := -1
	for i in range(1, homes.size()):
		var d := homes[i].length_squared()
		if first == -1 or d < homes[first].length_squared():
			second = first
			first = i
		elif second == -1 or d < homes[second].length_squared():
			second = i
	return Vector2i(first, second)


static func contest_spot(team: int) -> Vector2:
	return Vector2(signf(Referee.defend_goal_x(team)) * APART, 0.0)


static func wait_spot(team: int) -> Vector2:
	var side := 1.0 if team == 0 else -1.0
	return Vector2(contest_spot(team).x, side * (PitchGeometry.HALF_WIDTH - EDGE))


## The ball's velocity along the ground: into the breeze, so that it comes down in the middle.
static func velocity(wind: Vector2) -> Vector2:
	return -0.5 * wind * BallPhysics.time_of_flight(HEIGHT, SPEED)
