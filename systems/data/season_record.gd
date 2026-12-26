extends Resource
class_name SeasonRecord
## How one finished season went. Pure data, no behaviour.

@export var season: int = 0
## Winners of each division's final, in division order.
@export var champions: Array[ClubData] = []
## Winner of the World Club Cup, in professional careers.
@export var cup_winner: ClubData = null
## The club managed at the end of the season, or null in careers from before this was kept.
@export var managed_club: ClubData = null
## The managed club's division and league position that season.
@export var managed_division: int = 0
@export var managed_position: int = 0
