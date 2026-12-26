extends Resource
class_name Career
## Root save object — everything a single save slot contains.
##
## Because this (and everything it references) is a Resource tree, a whole
## career can be saved, loaded, and serialised for network transfer as one
## unit. CareerManager owns the live instance.

@export var save_name: String = ""
@export var current_day: int = 0
## The year being played, e.g. 2027.
@export var season: int = 0
## Round to play next, 1-based. Past LeagueRules.FINAL_ROUND the season is over.
@export var current_round: int = 1
## Everything random in the career is drawn from this.
@export var career_seed: int = 0
@export var next_player_id: int = 1

@export var clubs: Array[ClubData] = []
@export var fixtures: Array[FixtureData] = []

## The club/county the user controls in Manager Career.
@export var managed_club: ClubData
## The single player the user controls in Player Career.
@export var controlled_player: PlayerData
## Seasons already finished, oldest first.
@export var history: Array[SeasonRecord] = []
