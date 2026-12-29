extends Resource
class_name ManagerSeason
## How one season went for one manager. By name, as clubs inside a county don't last for ever.

@export var season: int = 0
@export var club_name: String = ""
@export var league_name: String = ""
@export var position: int = 0
@export var tipped: int = 0   ## where a newspaper said they would finish, or 0
## How far they got in the championship or the cup, in words. "" = not in one.
@export var cup_run: String = ""
@export var won: int = 0
@export var drawn: int = 0
@export var lost: int = 0
@export var top_scorer: String = ""
@export var best_player: String = ""
