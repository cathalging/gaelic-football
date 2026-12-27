extends Resource
class_name SeasonRecord
## How one finished season went. Pure data, no behaviour.

@export var season: int = 0
## Winners of each division's final, in division order.
@export var champions: Array[ClubData] = []
## Winner of the World Club Cup or, in county careers, of the All-Ireland.
@export var cup_winner: ClubData = null
## Winner of the Tailteann Cup, who play in the next All-Ireland series.
@export var second_cup_winner: ClubData = null
## Winners of each province, in the order of CountyWorld.PROVINCES.
@export var provincial_champions: Array[ClubData] = []
## Who won the club championship of the managed county, by name because clubs don't last for ever.
@export var club_champions: String = ""
## The club managed at the end of the season, or null in careers from before this was kept.
@export var managed_club: ClubData = null
## The managed club's division and league position that season.
@export var managed_division: int = 0
@export var managed_position: int = 0
## How far the managed county got in the championship: a CountyBoard.Reached.
@export var managed_championship: int = 0
