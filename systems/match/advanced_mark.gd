class_name AdvancedMark
extends RefCounted
## AdvancedMark — watches each kick for a mark up front: a pass kicked in play from outside the
## opposition's 45 and caught by a team-mate on or inside their 20 m line, without a bounce. Pure rules,
## for the played match and MatchRunner, which report what happens to the ball.

const KICKED_FROM := Referee.FORTY_FIVE_X                  # how far up the pitch the kicker may be …
const CAUGHT_AT   := PitchGeometry.HALF_LENGTH - 260.0     # … and the catcher has to be
const CLEAN       := 0.08   # seconds after landing that a ball at someone's feet still counts as caught

var _team := -1
var _on_ground := 0.0


## A pass was kicked in play, from `spot`.
func kicked(team: int, spot: Vector2) -> void:
	_team = team if spot.x * signf(Referee.attack_goal_x(team)) <= KICKED_FROM else -1
	_on_ground = 0.0


## The ball was struck some other way, or is dead.
func cancel() -> void:
	_team = -1


## Call every step that nobody has the ball.
func advance(delta: float, is_on_ground: bool) -> void:
	if is_on_ground:
		_on_ground += delta


## Somebody has the ball. True if it is a mark. Only the first to gather a kick can have one.
func gathered(team: int, spot: Vector2) -> bool:
	var is_mark := team == _team and _on_ground <= CLEAN \
			and spot.x * signf(Referee.attack_goal_x(team)) >= CAUGHT_AT
	_team = -1
	return is_mark
