extends Resource
class_name ScoutReport
## What a club's scouts know about a player elsewhere. Pure data: Scouting says what it means.

@export var player_id: int = 0
## How well they know the player (0–100). 100 = as well as their own.
@export var knowledge: int = 0
## A scout is watching the player at the moment.
@export var is_watched: bool = false
