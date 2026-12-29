extends Resource
class_name ClubSpell
## What a player did for one club in one season of a Player Career.

@export var club_id: int = 0
@export var club_name: String = ""
@export var appearances: int = 0
@export var goals: int = 0
@export var points: int = 0
@export var clean_sheets: int = 0


func scored() -> int:
	return goals * 3 + points
