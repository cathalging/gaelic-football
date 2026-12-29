class_name Trademarks
extends RefCounted
## Trademarks — things the person's own player in a Player Career is better at than their numbers say:
## chosen, up to three, as they get better (see SLOTS_AT). Nobody else has any, and without any nothing
## here changes a thing.
##
## They count in played and simulated matches through the same rules as the attributes. Saves hold places
## in this list, so only ever add to the end of it.

enum Kind { NONE, DEADEYE, LONG_RANGE, BOTH_FEET, RADAR, SLIPPERY, BALL_THIEF, SPRINGS, SECOND_WIND, LONG_ARMS, QUICK_EYES }

const NAMES: Array[String] = ["", "Deadeye", "Long range", "Both feet", "Radar", "Slippery", "Ball thief", "Springs",
		"Second wind", "Long arms", "Quick eyes"]
const HELP: Array[String] = ["",
	"Your shots are straighter, with more green on the power bar.",
	"Distance makes your shots stray half as much. Good for two-pointers.",
	"Shots curl as well off either foot, so you can turn both ways.",
	"Your kick passes are straighter, with more green on the bar.",
	"Tacklers need longer to be ready for you, and you stay on your feet more often.",
	"You are ready to tackle sooner, and have longer to press.",
	"You get up higher for every high ball, so your moment comes sooner.",
	"Your dashes come back a third faster.",
	"You reach further in a dive.",
	"You see sooner which side a shot is going.",
]
const _OUTFIELD: Array[Kind] = [Kind.DEADEYE, Kind.LONG_RANGE, Kind.BOTH_FEET, Kind.RADAR, Kind.SLIPPERY,
		Kind.BALL_THIEF, Kind.SPRINGS, Kind.SECOND_WIND]
const _KEEPER: Array[Kind] = [Kind.LONG_ARMS, Kind.QUICK_EYES, Kind.RADAR, Kind.SPRINGS, Kind.DEADEYE, Kind.SECOND_WIND]

## The rating at which each one can be picked.
const SLOTS_AT: Array[int] = [60, 68, 76]

# How much each is worth, in points of an attribute out of 100 unless it says otherwise.
const _KICKING := 20.0
const _TACKLING := 16.0
const _KEEPING := 12.0
const _JUMP := 18.0
const _FAR := 0.5              ## share of what distance costs that is left
const _REFILL := 1.33          ## times
const _REACH := 6.0            ## px in a dive
const _TELL := 0.07            ## seconds


static func has(p: PlayerData, kind: Kind) -> bool:
	return p != null and not p.trademarks.is_empty() and kind in p.trademarks


## What somebody in a position can pick from.
static func for_position(position: String) -> Array[Kind]:
	return _KEEPER if position == "GK" else _OUTFIELD


# ── What they do ───────────────────────────────────────────────────────────────

## How good a shot or a kick pass of theirs is, before tiredness.
static func kicking(p: PlayerData, is_shot: bool) -> float:
	return (p.shooting if is_shot else p.passing) \
			+ (_KICKING if has(p, Kind.DEADEYE if is_shot else Kind.RADAR) else 0.0)


static func foot(p: PlayerData) -> PlayerData.Foot:
	if p == null:
		return PlayerData.Foot.RIGHT
	return PlayerData.Foot.BOTH if has(p, Kind.BOTH_FEET) else p.foot


## Share of what distance costs a shot that is left.
static func far(p: PlayerData) -> float:
	return _FAR if has(p, Kind.LONG_RANGE) else 1.0


## Added to their tackling when they tackle.
static func tackling(p: PlayerData) -> float:
	return _TACKLING if has(p, Kind.BALL_THIEF) else 0.0


## Added to how well they keep the ball when they are tackled.
static func keeping(p: PlayerData) -> float:
	return _KEEPING if has(p, Kind.SLIPPERY) else 0.0


static func jump(p: PlayerData) -> float:
	return p.jump + (_JUMP if has(p, Kind.SPRINGS) else 0.0)


## How fast dashes come back, against usual.
static func refill(p: PlayerData) -> float:
	return _REFILL if has(p, Kind.SECOND_WIND) else 1.0


## Px further that they reach in a dive.
static func reach(p: PlayerData) -> float:
	return _REACH if has(p, Kind.LONG_ARMS) else 0.0


## Seconds sooner that they are shown the side of a shot.
static func tell(p: PlayerData) -> float:
	return _TELL if has(p, Kind.QUICK_EYES) else 0.0


# ── Picking them ───────────────────────────────────────────────────────────────

static func slots(p: PlayerData) -> int:
	return maxi(SLOTS_AT.filter(func(rating: int) -> bool: return SquadRules.natural_rating(p) >= rating).size(),
			p.trademarks.size())   # age takes the rating, but never these


## Whether one can be picked now.
static func can_pick(p: PlayerData, kind: int) -> bool:
	return kind in for_position(p.position) and kind not in p.trademarks and p.trademarks.size() < slots(p)


static func pick(p: PlayerData, kind: int) -> bool:
	if not can_pick(p, kind):
		return false
	p.trademarks.append(kind)
	return true


## Give one up, to make room for another.
static func drop(p: PlayerData, kind: int) -> bool:
	if kind not in p.trademarks:
		return false
	p.trademarks.erase(kind)
	return true
