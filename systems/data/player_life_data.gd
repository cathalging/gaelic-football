extends Resource
class_name PlayerLifeData
## What a Player Career keeps about the person's own player, beyond PlayerData. Pure data, no
## behaviour: PlayerLife, PlayerDeals and PlayerEvents change it.

## How the week is spent: places in PlayerLife.FOCUS_NAMES, EFFORT_NAMES and FREE_TIME_NAMES.
@export var focus: int = 0
@export var effort: int = 1
@export var free_time: int = 0
## How much of the manager's target to go for: a MatchTargets.Level.
@export var aim: int = 1
## Targets met this season.
@export var targets_met: int = 0
## How well known they are (0–100). It brings sponsors, and clubs' attention.
@export var fame: int = 5
## Euro in the bank.
@export var savings: int = 0
## The level of each helper they pay for, in the order of PlayerLife.HELPER_NAMES. 0 = none.
@export var helpers: Array[int] = [0, 0, 0]
## They have asked their club to let them go.
@export var wants_move: bool = false
## The province of Ireland they would play for, if they are Irish (see SeriesRules).
@export var province: String = ""
## They have finished playing.
@export var has_retired: bool = false
## Weeks until the manager will hear another request for games.
@export var talk_wait: int = 0
## What the week just played changed, a line for each.
@export var last_week: Array[String] = []
## Finished seasons, oldest first.
@export var records: Array[PlayerCareerRecord] = []
