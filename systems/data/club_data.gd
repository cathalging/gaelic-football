extends Resource
class_name ClubData
## A club or county team and its squad. Pure data, no behaviour.

## Unique within a career, and never reused. 0 = not part of a career.
@export var id: int = 0
@export var club_name: String = ""
## County teams are assembled from club players; flagged here so the call-up
## logic in Player Career can treat them differently.
@export var is_county: bool = false
## What the team plays in. Appearance.assign() fills these in; null = worked out from the name.
@export var home_kit: KitData = null
@export var away_kit: KitData = null
## The panel. The first 15 are the starting line-up, in the order of the formation arrays
## (0 = goalkeeper, 1–6 backs, 7–8 midfield, 9–14 forwards); the rest are substitutes.
@export var squad: Array[PlayerData] = []
## Three-letter name for tight spaces, e.g. "KER".
@export var short_name: String = ""
## Roughly how good the squad is (0–100). Used to generate players, not in matches.
@export var strength: int = 50
## A key of PlayerFactory.NAMES.
@export var country: String = "Ireland"
## Number of the league it plays in this season, see LeagueData. 0 = none.
@export var division: int = 0
## How the team plays. null = the baseline default.
@export var tactics: TacticsData
## Tactics the manager has kept, each with a name in TacticsData.title.
@export var saved_tactics: Array[TacticsData] = []
## How the club trains: a SquadLife.Intensity, and a place in SquadLife.FOCUS_NAMES.
@export var training_intensity: int = 1
@export var training_focus: int = 0
