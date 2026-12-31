extends Resource
class_name PlayerData
## A single player's persistent attributes. Pure data, no behaviour.
##
## Modelled as a Resource: Godot serialises Resources for free, which is what
## makes save/load and (later) network sync straightforward. Keep gameplay
## logic out of here — systems read these values, they don't live here.

enum Foot { RIGHT, LEFT, BOTH }

## Unique within a career, and never reused. 0 = not part of a career.
@export var id: int = 0
@export var display_name: String = ""
@export var age: int = 18
## Where they are from: a key of PlayerFactory.NAMES. Empty in careers from before this.
@export var nationality: String = ""
@export_enum("GK", "DEF", "MID", "FWD") var position: String = "MID"
## The foot they kick best with (see ShotRules).
@export var foot: Foot = Foot.RIGHT
## How high they jump (0-100), for a high ball. 50 = average. It isn't part of their rating.
@export var jump: int = 50
## What they look like. Appearance.assign() fills this in; null = worked out from the name.
@export var look: LookData = null

## ClubData.id of the club a county player belongs to (see CountyClubs). 0 = none that is known.
@export var home_club: int = 0
## Totals for each season and club they have played for, oldest first.
@export var seasons: Array[PlayerSeasonStats] = []

# Core attributes (0–100). Expand as the gameplay/tactics layer grows.
@export var pace: int = 50
@export var passing: int = 50
@export var shooting: int = 50
@export var tackling: int = 50
@export var stamina: int = 50
## The rating they reach in their position at their best (see PlayerGrowth). Hidden from the
## person playing.
@export var potential: int = 50

## What the person's own player in a Player Career is better at than the numbers say: Trademarks.Kind.
@export var trademarks: Array[int] = []

# How they are at the moment. SquadLife moves these on every week.
## Energy for the next match (1–100). 100 = fully rested.
@export var condition: int = 100
## How well they have been playing lately (0–100). 50 = as usual.
@export var form: int = 50
## How happy they are (0–100). 50 = content.
@export var morale: int = 50
## What is wrong with them, e.g. "a dead leg", and the weeks until they can play again.
@export var injury: String = ""
@export var injury_weeks: int = 0
## Matches they still have to miss for a red card.
@export var ban: int = 0
## What their manager thinks of them beyond their ability (0–100). 50 = nothing either way. Only
## moves in a Player Career, for the person's own player (see PlayerLife).
@export var trust: int = 50
## Their club's matches in a row they were left out of while fit.
@export var weeks_out: int = 0
## Starts the manager still owes them, and the weeks left to give them in.
@export var promised_starts: int = 0
@export var promise_weeks: int = 0
## Weeks until a word from the manager does anything again (see ManManagement).
@export var talk_rest: int = 0
## How much better they play this week for the team talk, in percent. Below 0 is worse.
@export var lift: int = 0
## What they work on by themselves: a place in PlayerFactory.ATTRIBUTES, from 1. 0 = with everyone else.
@export var own_training: int = 0
## How much they hold against their manager (0–100), over what (a FallingOut.Cause, from 1), and whether they have
## stopped speaking to them.
@export var grievance: int = 0
@export var grievance_over: int = 0
@export var is_at_odds: bool = false
## PlayerData.id of the team-mate they aren't speaking to (0 = nobody), and how bitter it still is (0–100).
@export var feud: int = 0
@export var feud_left: int = 0
## PlayerData.id of the older player they learn from (see DressingRoom). 0 = nobody.
@export var teacher: int = 0
## Their rating when the season began, to show how they have come on. 0 = not known.
@export var season_start_rating: int = 0

# The contract, in professional careers only. PlayerMarket works out what they are worth.
## Euro a week. 0 = an amateur.
@export var wage: int = 0
## The last season it covers.
@export var contract_until: int = 0
## Their club would like to sell them.
@export var is_listed: bool = false
## The season they joined their club in. 0 = before anybody kept count.
@export var joined_season: int = 0
## ClubData.id of the club they are on loan from. 0 = not on loan (see LoanRules).
@export var loan_from: int = 0
## ClubData.id of the club they have agreed to join when this season ends, for what wage and
## until when. 0 = none (see EarlyDeals).
@export var next_club: int = 0
@export var next_wage: int = 0
@export var next_until: int = 0
