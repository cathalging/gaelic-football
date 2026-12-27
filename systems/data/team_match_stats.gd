extends Resource
class_name TeamMatchStats
## What one team did in one match that no single player did, to show how its tactics worked.
## MatchRecorder counts them for a match that is played, watched or simulated by MatchRunner.

@export var hand_passes: int = 0
@export var kick_passes: int = 0
@export var kickouts: int = 0          ## its own kickouts that somebody gathered
@export var kickouts_won: int = 0      ## …and that it kept
@export var long_kickouts: int = 0     ## …and that came down near midfield or beyond
@export var long_kickouts_won: int = 0
@export var balls_won: int = 0         ## times it took the ball off the other team in open play
@export var balls_won_high: int = 0    ## …in the other team's half
@export var quick_scores: int = 0      ## scores within MatchRecorder.QUICK_SCORE of winning the ball, in points
@export var shot_metres: int = 0       ## how far out its shots were taken from, added up
@export var energy: int = 100       ## what the team on the field had left, 0 to 100

@export var formation: String = ""     ## what it was using at the end
@export var instructions: Array[int] = []   ## the option of each of TacticsChoices.CHOICES, too


## The share of a team's kickouts that it kept, 0 to 100.
func kickouts_kept() -> int:
	return roundi(100.0 * kickouts_won / kickouts) if kickouts > 0 else 0
