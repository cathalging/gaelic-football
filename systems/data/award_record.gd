extends Resource
class_name AwardRecord
## One thing somebody won: an award at the end of a season, a place in a team of the season or the week, or
## manager of the month. By name, because players retire and are forgotten.

enum Kind { AWARD, TEAM, WEEK, MONTH }

@export var kind: Kind = Kind.AWARD
@export var season: int = 0
@export var week: int = 0
## The league it is for, as ClubData.division. 0 = every county.
@export var league: int = 0
## What it is for, e.g. "Young player of the season".
@export var title: String = ""
@export var winner: String = ""
@export var club_id: int = 0
@export var club_name: String = ""
## What earned it, e.g. "7.42" or "4-61".
@export var note: String = ""
## The place on the field in a team, in the order of the line-up.
@export var place: int = 0
