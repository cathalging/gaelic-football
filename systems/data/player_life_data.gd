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
## What they said they want from the season (see Ambitions): what, how much of it, how bold it is, and
## whether they have it.
@export var ambition: int = 0
@export var ambition_amount: int = 0
@export var ambition_size: int = 0
@export var has_met_ambition: bool = false
## The season they were last asked.
@export var ambition_season: int = 0
## Times in the team of the week this season.
@export var weeks_in_team: int = 0
## How well known they are (0–100). It brings sponsors, and clubs' attention.
@export var fame: int = 5
## Euro in the bank.
@export var savings: int = 0
## What they have bought: PlayerBelongings.Things.
@export var owned: Array[int] = []
## PlayerData.id of a friend and a rival at the club, 0 = nobody (see PlayerCircle).
@export var friend_id: int = 0
@export var rival_id: int = 0
@export var friendship: int = 0                ## 0-100
## Matches this season in which each of the two did better.
@export var rival_won: int = 0
@export var rival_lost: int = 0
## The last training session they played (see PlayerSession), as season x 100 + week, and its good tries.
@export var session_week: int = 0
@export var session_score: int = 0
## The level of each helper they pay for, in the order of PlayerLife.HELPER_NAMES. 0 = none.
@export var helpers: Array[int] = [0, 0, 0]
## They have asked their club to let them go.
@export var wants_move: bool = false
## The province of Ireland they would play for, if they are Irish (see SeriesRules).
@export var province: String = ""
## The longer story going on (see StoryLines), "" for none: the step it is at, the weeks until that comes, and
## who it is about. And those that have been told.
@export var story: String = ""
@export var story_step: int = 0
@export var story_wait: int = 0
@export var story_about: int = 0
@export var stories_told: Array[String] = []
## What their answers say of them, by Persona.Kind, in hundredths, and which of those they are known as.
@export var persona: Array[int] = []
@export var known_as: int = 0
## The season they were last asked to be captain, or lost it (see Captaincy).
@export var captain_asked: int = 0
## They have finished playing.
@export var has_retired: bool = false
## Weeks until the manager will hear another request for games.
@export var talk_wait: int = 0
## What the week just played changed, a line for each.
@export var last_week: Array[String] = []
## Finished seasons, oldest first.
@export var records: Array[PlayerCareerRecord] = []
## How many trademarks they have been told they can pick (see Trademarks).
@export var trademarks_told: int = 0
## Days they won't forget, oldest first, and their best matches, by PlayerStory.Best.
@export var moments: Array[CareerMoment] = []
@export var bests: Array[MatchMemory] = []
