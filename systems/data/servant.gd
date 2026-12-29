extends Resource
class_name Servant
## What a player did for one manager in the seasons that are over (see CareerHistory).

@export var player_id: int = 0
@export var player_name: String = ""
@export var appearances: int = 0
@export var goals: int = 0
@export var points: int = 0


func scored() -> int:
	return goals * 3 + points
