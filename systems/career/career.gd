extends Resource
class_name Career
## Root save object — everything a single save slot contains.
##
## Because this (and everything it references) is a Resource tree, a whole
## career can be saved, loaded, and serialised for network transfer as one
## unit. CareerManager owns the live instance.

## The two kinds of career (see docs/career-design.md): the counties, and a made-up
## professional world.
const COUNTY := "county"
const PRO := "pro"

@export var save_name: String = ""
@export var world: String = COUNTY
@export var current_day: int = 0
## Only the summer's championship is played, one county all the way through (see QuickChampionship).
@export var is_championship_only: bool = false
## Such a championship, before it starts: friends can still join and change their county.
@export var is_gathering: bool = false
## The year being played, e.g. 2027.
@export var season: int = 0
## Week to play next, 1-based. Past LeagueRules.last_round() the season is over.
@export var current_round: int = 1
## Everything random in the career is drawn from this.
@export var career_seed: int = 0
@export var next_player_id: int = 1
@export var next_club_id: int = 1

## A club's league number (ClubData.division) is the league's place here, counting from 1.
@export var leagues: Array[LeagueData] = []

## The people running clubs (see Managers), and whose turn it is, as a place in the list. Both have
## to stay above everything below that belongs to a manager, for saves to load in the right order.
@export var managers: Array[ManagerData] = [ManagerData.new()]
@export var seat: int = 0

@export var clubs: Array[ClubData] = []
@export var fixtures: Array[FixtureData] = []

## The teams of the World Series (see SeriesRules), whose players are at clubs too. Empty in a
## Manager Career.
@export var series_teams: Array[ClubData] = []
## The clubs inside the counties that people manage (see CountyClubs), whose best players are in the
## county's squad too. Empty in a professional career.
@export var county_clubs: Array[ClubData] = []
## Seasons already finished, oldest first.
@export var history: Array[SeasonRecord] = []
## Who won what (see SeasonAwards), oldest first.
@export var awards: Array[AwardRecord] = []
## What the manager has decided this season, oldest first.
@export var decisions: Array[ManagerDecision] = []
@export var next_message_id: int = 1
## Players without a club, in a professional career.
@export var free_agents: Array[PlayerData] = []

# What belongs to the person whose turn it is. These read and write their ManagerData. They are
# exported because careers from before there could be several managers have them here.

## The club/county they control in Manager Career.
@export var managed_club: ClubData:
	get: return managers[seat].club
	set(value): managers[seat].club = value
## Messages to them, newest first.
@export var inbox: Array[InboxMessage]:
	get: return managers[seat].inbox
	set(value): managers[seat].inbox = value
## Their dealings this window.
@export var talks: Array[TransferTalk]:
	get: return managers[seat].talks
	set(value): managers[seat].talks = value
## The player they control in a Player Career, and what is kept about them. null in a Manager
## Career.
@export var controlled_player: PlayerData:
	get: return managers[seat].player
	set(value): managers[seat].player = value
@export var player_life: PlayerLifeData:
	get: return managers[seat].life
	set(value): managers[seat].life = value
@export var manager_standing: int:
	get: return managers[seat].standing
	set(value): managers[seat].standing = value
@export var can_be_sacked: bool:
	get: return managers[seat].can_be_sacked
	set(value): managers[seat].can_be_sacked = value
@export var is_sacked: bool:
	get: return managers[seat].is_sacked
	set(value): managers[seat].is_sacked = value


## True if the people here are players, and the AI manages every club. `managed_club` is then the
## club the player is at.
func is_player_career() -> bool:
	return managers[0].player != null
