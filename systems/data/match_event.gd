extends Resource
class_name MatchEvent
## Something worth remembering in a match, for its timeline.

## Saves hold these as numbers, so only add to the end.
enum Kind { GOAL, POINT, SUBSTITUTION, TWO_POINTS, YELLOW_CARD, BLACK_CARD, RED_CARD, INJURY }

@export var minute: int = 0
## 0 = home, 1 = away.
@export var team: int = 0
@export var kind: Kind = Kind.POINT
## PlayerData.id of the scorer, of the substitute coming on, or of who was booked or hurt. 0 outside a career.
@export var player_id: int = 0
@export var player_name: String = ""
## Who set up the score, or who went off. Empty if nobody.
@export var other_id: int = 0
@export var other_name: String = ""


func is_score() -> bool:
	return kind in [Kind.GOAL, Kind.POINT, Kind.TWO_POINTS]
