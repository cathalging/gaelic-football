extends Resource
class_name PlayerCareerRecord
## How one season of a Player Career went. Pure data, no behaviour.

@export var season: int = 0
@export var club_name: String = ""      ## the club they finished the season at
@export var league_name: String = ""
@export var league_position: int = 0
@export var rating: int = 0             ## how good they were by the end of it
@export var appearances: int = 0
@export var goals: int = 0
@export var points: int = 0
@export var assists: int = 0
@export var saves: int = 0
@export var clean_sheets: int = 0
@export var caps: int = 0               ## World Series matches, counted in appearances too
@export var targets_met: int = 0        ## times they did what the manager asked
@export var average: float = 0.0        ## match rating
## The same for each club they played for. Empty in seasons from before this was kept.
@export var spells: Array[ClubSpell] = []
@export var honours: Array[String] = [] ## medals and awards
