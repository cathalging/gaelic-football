extends Resource
class_name MatchReport
## Everything recorded about a match: who scored and when, and what every player did. Arrives
## as "report" in a match result, whether the match was played, watched or simulated.

@export var events: Array[MatchEvent] = []
## Everyone who appeared, the starting teams first (home, then away), each in the order of the
## line-up, and then the substitutes as they came on.
@export var players: Array[PlayerMatchStats] = []
## What the managers ordered during the match, in order.
@export var orders: Array[ManagerDecision] = []
## What each team did, [home, away]. Empty for an instantly simulated match.
@export var teams: Array[TeamMatchStats] = []
## Share of the time on the ball that was the home team's, 0 to 100.
@export var home_possession: int = 50


func of_team(team: int) -> Array[PlayerMatchStats]:
	var out: Array[PlayerMatchStats] = []
	for s in players:
		if s.team == team:
			out.append(s)
	return out


## A team's total of one of the numbers in PlayerMatchStats.
func total(team: int, field: StringName) -> int:
	var sum := 0
	for s in players:
		if s.team == team:
			sum += int(s.get(field))
	return sum


## How many times a team scored, whatever each was worth.
func scores(team: int) -> int:
	return total(team, &"goals") + total(team, &"points") - total(team, &"two_pointers")


## The highest rated player, or null if nobody was rated.
func player_of_the_match() -> PlayerMatchStats:
	var best: PlayerMatchStats = null
	for s in players:
		if best == null or s.rating > best.rating:
			best = s
	return best


## True if two match results are the same in every detail.
static func same_result(a: Dictionary, b: Dictionary) -> bool:
	return a["home_score"] == b["home_score"] and a["away_score"] == b["away_score"] \
			and var_to_str(a["report"]) == var_to_str(b["report"])
