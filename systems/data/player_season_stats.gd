extends Resource
class_name PlayerSeasonStats
## A player's totals for one season at one club. SeasonStats adds to it after each match.

@export var season: int = 0
@export var club: ClubData = null
@export var appearances: int = 0
@export var minutes: int = 0
@export var goals: int = 0
@export var points: int = 0
@export var two_pointers: int = 0   ## each two of `points`
@export var assists: int = 0
@export var saves: int = 0
@export var clean_sheets: int = 0   ## whole matches in goal without letting in a goal
@export var rating_total: float = 0.0
@export var best_on_pitch: int = 0   ## times player of the match


func average_rating() -> float:
	return rating_total / appearances if appearances > 0 else 0.0


## Total scored, a goal counting as three.
func scored() -> int:
	return goals * 3 + points
