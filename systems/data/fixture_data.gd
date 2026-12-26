extends Resource
class_name FixtureData
## A scheduled match between two teams on a given calendar day.

@export var home: ClubData
@export var away: ClubData
@export var day: int = 0              ## calendar day index within the career
@export var round_number: int = 0     ## 1-based round of the season
@export var division: int = 0         ## league division, or 0 outside the league
@export var is_final: bool = false    ## a final must have a winner (see LeagueRules.winner)
@export var match_seed: int = 0       ## seed for MatchEngine, so a result can be reproduced
@export var competition: String = "" ## e.g. "Club Championship", "All-Ireland"
@export var played: bool = false
@export var result: Dictionary = {}  ## home_score and away_score, as MatchEngine gives them
@export var report: MatchReport = null ## kept for the managed club's matches only
