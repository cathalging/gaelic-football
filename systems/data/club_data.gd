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
## For a club inside a county, the county's id (see CountyClubs). 0 = not one.
@export var county_id: int = 0
## What such a club thinks of the county's manager (0–100, see ClubTerms).
@export var goodwill: int = 50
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
## PlayerData.id of the captain a manager picked (see DressingRoom). 0 = nobody.
@export var captain: int = 0
## How often the computer's manager has changed, in a Player Career (see ClubManagers).
@export var manager_terms: int = 0
## Tactics the manager has kept, each with a name in TacticsData.title.
@export var saved_tactics: Array[TacticsData] = []
## How the club trains: a SquadLife.Intensity, and a place in SquadLife.FOCUS_NAMES.
@export var training_intensity: int = 1
@export var training_focus: int = 0
## The level of each job in Backroom.JOBS. Empty where nobody has been hired.
@export var staff: Array[int] = []

# Money and the board (see Finance). Counties have a reputation and a board (see CountyBoard), and no
# money.
## How big the club is (0–100). Income, budgets and who will join follow it.
@export var reputation: int = 0
@export var balance: int = 0
## What is left to spend on fees, and the most the wages may add up to each week.
@export var transfer_budget: int = 0
@export var wage_budget: int = 0
## What has been built, each up to Facilities.MOST: the academy starts at 1 and the others at 0.
@export var academy: int = 1
@export var stand: int = 0
@export var training_ground: int = 0
## The Facilities.Work going on and the weeks until it is done. 0 weeks = nothing is.
@export var building: int = 0
@export var building_weeks: int = 0
## The season each of BoardFavours.FAVOURS was last granted.
@export var favours: Array[int] = []
## Levels in the backroom a county's board pays for because it was asked.
@export var extra_helpers: int = 0
## What the board thinks of the manager (0–100), and the league position it asks for.
@export var board_confidence: int = 60
@export var aim_position: int = 0
## How far a county's board wants to get in the championship: a CountyBoard.Reached.
@export var aim_championship: int = 0
## What the manager's scouts know about players elsewhere (see Scouting).
@export var scouting: Array[ScoutReport] = []
@export var accounts: ClubAccounts = null
@export var last_accounts: ClubAccounts = null
