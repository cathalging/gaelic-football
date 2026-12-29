class_name Nature
extends RefCounted
## Nature — what a player is like as a person: how they train, take defeat, sit on a bench and listen. It
## follows from their id and never changes, so it is worked out and never stored. The same rules count at
## every club, and across everybody they come out level.

enum Kind { ORDINARY, LEADER, PROFESSIONAL, AMBITIOUS, EASY_GOING, FIERY, QUIET, JOKER }

## Name, and what it means for a manager.
const KINDS: Array[Array] = [
	["Steady", "Takes things as they come."],
	["Leader", "The others listen. Makes a fine captain, sooner than most."],
	["Professional", "Improves 8% faster in training. A good one to learn from."],
	["Ambitious", "Improves 8% faster in training, but won't sit on the bench for long."],
	["Easy-going", "Happy to wait for a chance, but improves 8% slower in training."],
	["Hot-headed", "Up after a win and down after a defeat, more than others. Answers a hard word on the pitch."],
	["Quiet", "Takes everything you say to heart, good and bad."],
	["Joker", "Good for the mood of the whole squad."],
]
## How common each is, out of 20. Those who train faster are as common as those who train slower.
const _SHARES: Array[int] = [5, 2, 2, 2, 4, 2, 2, 1]
const _TRAINING := 0.08
const _WEEKS_ON_BENCH := {Kind.AMBITIOUS: 2, Kind.EASY_GOING: 8}
## How much more than others a hot-headed player's morale moves with a result.
const _TEMPER := 1.7
## Points higher that morale settles in a squad with a joker in it.
const _FUN := 2


static func of(p: PlayerData) -> Kind:
	var n := (p.id * 13 + 7 + p.id / 20 * 3) % 20
	for kind in _SHARES.size():
		n -= _SHARES[kind]
		if n < 0:
			return kind as Kind
	return Kind.ORDINARY


static func name_of(p: PlayerData) -> String:
	return KINDS[of(p)][0]


static func about(p: PlayerData) -> String:
	return KINDS[of(p)][1]


## How fast they improve, compared with usual.
static func training_rate(p: PlayerData) -> float:
	match of(p):
		Kind.PROFESSIONAL, Kind.AMBITIOUS:
			return 1.0 + _TRAINING
		Kind.EASY_GOING:
			return 1.0 - _TRAINING
	return 1.0


## Weeks they will be left out before they mind, where most mind after `usual`.
static func patience(p: PlayerData, usual: int) -> int:
	return _WEEKS_ON_BENCH.get(of(p), usual)


## How much a result moves their morale, compared with usual.
static func temper(p: PlayerData) -> float:
	return _TEMPER if of(p) == Kind.FIERY else 1.0


## What the characters in a squad add to where everybody's morale settles.
static func fun(squad: Array[PlayerData]) -> int:
	return _FUN if squad.any(func(p: PlayerData) -> bool: return of(p) == Kind.JOKER) else 0
