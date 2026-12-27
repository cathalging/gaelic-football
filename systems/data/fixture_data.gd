extends Resource
class_name FixtureData
## A scheduled match between two teams on a given calendar day.

@export var home: ClubData
@export var away: ClubData
@export var day: int = 0              ## calendar day index within the career
@export var round_number: int = 0     ## week of the season, 1-based
@export var division: int = 0         ## number of the league, or 0 outside the leagues
@export var is_final: bool = false    ## a knockout match, which must have a winner (see LeagueRules.winner)
@export var match_seed: int = 0       ## seed for MatchEngine, so a result can be reproduced
@export var competition: String = "" ## e.g. "Club Championship", "All-Ireland"
## The championship it is part of: a province, a name in ChampionshipRules,
## or SeriesRules.NAME. Empty = none.
@export var cup: String = ""
## Played because the first match was still level after extra time.
@export var is_replay: bool = false
@export var played: bool = false
@export var result: Dictionary = {}  ## as MatchEngine gives it, without the report
@export var report: MatchReport = null ## kept for the managed club's matches only
