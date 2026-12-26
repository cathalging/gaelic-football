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

@export var clubs: Array[ClubData] = []
@export var fixtures: Array[FixtureData] = []

## The club the career follows: the one the user manages, or in a Player Career the one their
## player is at. Ask run_by_person() before treating it as managed.
@export var managed_club: ClubData
## The single player the user controls in Player Career, and what is kept about them. null in a
## Manager Career.
@export var controlled_player: PlayerData
@export var player_life: PlayerLifeData
## Seasons already finished, oldest first.
@export var history: Array[SeasonRecord] = []
## What the manager has decided this season, oldest first.
@export var decisions: Array[ManagerDecision] = []
## Messages to the manager, newest first.
@export var inbox: Array[InboxMessage] = []
@export var next_message_id: int = 1
## Players without a club, in a professional career.
@export var free_agents: Array[PlayerData] = []
## How highly the manager is thought of (see JobRules). 0 = as highly as the club.
@export var manager_standing: int = 0
## Whether the board may sack the manager, and that it has. A sacked manager has to pick a new
## club before the next match.
@export var can_be_sacked: bool = true
@export var is_sacked: bool = false
## The manager's dealings this window.
@export var talks: Array[TransferTalk] = []


## True if the user is a player, and the AI manages every club.
func is_player_career() -> bool:
	return controlled_player != null


## The club a person manages, or null in a Player Career.
func run_by_person() -> ClubData:
	return null if is_player_career() else managed_club
