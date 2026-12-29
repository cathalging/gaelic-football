extends Resource
class_name ClubAccounts
## A club's money in and out over one season, in euro. Finance fills it in.

@export var season: int = 0
@export var sponsors: int = 0
@export var gates: int = 0
@export var prizes: int = 0
@export var sales: int = 0
@export var owners: int = 0      ## put in when a manager asked (see BoardFavours)
@export var wages: int = 0
@export var upkeep: int = 0      ## the ground, staff and academy
@export var building: int = 0    ## see Facilities
@export var fees: int = 0        ## paid for players
@export var dividends: int = 0   ## taken by the owners
@export var payoffs: int = 0     ## paid to players released early


func total_in() -> int:
	return sponsors + gates + prizes + sales + owners


func total_out() -> int:
	return wages + upkeep + building + fees + payoffs + dividends
