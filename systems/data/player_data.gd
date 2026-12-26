extends Resource
class_name PlayerData
## A single player's persistent attributes. Pure data, no behaviour.
##
## Modelled as a Resource: Godot serialises Resources for free, which is what
## makes save/load and (later) network sync straightforward. Keep gameplay
## logic out of here — systems read these values, they don't live here.

## Unique within a career, and never reused. 0 = not part of a career.
@export var id: int = 0
@export var display_name: String = ""
@export var age: int = 18
## Where they are from: a key of PlayerFactory.NAMES. Empty in careers from before this.
@export var nationality: String = ""
@export_enum("GK", "DEF", "MID", "FWD") var position: String = "MID"
## What they look like. Appearance.assign() fills this in; null = worked out from the name.
@export var look: LookData = null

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

# The contract, in professional careers only. PlayerMarket works out what they are worth.
## Euro a week. 0 = an amateur.
@export var wage: int = 0
## The last season it covers.
@export var contract_until: int = 0
