extends Resource
class_name PlayerMatchStats
## What one player did in one match.

@export var player_id: int = 0        ## PlayerData.id, or 0 outside a career
@export var player_name: String = ""
@export var team: int = 0             ## 0 = home, 1 = away
@export var shirt: int = 0
@export var role: String = ""         ## the role they played, as in SquadRules.ROLES
@export var came_on: int = 0          ## minute they came on; 0 for a starter
@export var went_off: int = 0         ## minute they were taken off; 0 if they weren't
@export var minutes: int = 0          ## minutes played

@export var goals: int = 0
@export var points: int = 0
@export var two_pointers: int = 0     ## points kicked from outside the arc, each two of `points`
@export var shots: int = 0
@export var assists: int = 0
@export var passes: int = 0
@export var passes_completed: int = 0
@export var tackles: int = 0          ## tackles that won the ball or knocked it loose
@export var interceptions: int = 0    ## opposition passes cut out, and shots blocked
@export var catches: int = 0          ## high balls won
@export var saves: int = 0
@export var kickouts: int = 0         ## taken, and gathered by somebody
@export var kickouts_kept: int = 0    ## … on their own team
@export var conceded: int = 0         ## goals let in, for a goalkeeper
@export var fouls: int = 0            ## given away
@export var times_tackled: int = 0
## Every card shown to them, in order: Referee.Card.
@export var cards: Array[int] = []
## What they were hurt with during the match, and the weeks it will keep them out.
@export var injury: String = ""
@export var injury_weeks: int = 0
## Whether the match itself said who got hurt. If not, SquadLife decides afterwards.
@export var is_injury_known: bool = false
## Out of ten, worked out at the end by MatchRatings.
@export var rating: float = 0.0
## Off the pitch for a card at the moment. Only for use during the match.
var is_away := false


## How many times they scored, whatever each was worth.
func scores() -> int:
	return goals + points - two_pointers


## A red card that wasn't for a second offence, which costs the next match too.
func has_straight_red() -> bool:
	# After an earlier yellow it is the second card. Two yellows are kept as yellow, yellow, red.
	return not cards.is_empty() and cards.size() <= 2 and cards[-1] == Referee.Card.RED
