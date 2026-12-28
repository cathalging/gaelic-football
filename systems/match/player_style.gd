class_name PlayerStyle
extends RefCounted
## PlayerStyle — what one player is known for: the thing about them that most stands out from what is
## usual in their position. Screens put it in words and the match shows it as a badge.
##
## It is always worked out, never stored, and changes nothing itself: what makes the player different
## is the attribute behind it.

enum Kind { NONE, FLYER, POWERHOUSE, SHARPSHOOTER, PLAYMAKER, BALL_WINNER, ENGINE, HIGH_FIELDER }

const NAMES: Array[String] = ["", "Flyer", "Powerhouse", "Sharpshooter", "Playmaker", "Ball winner",
	"Engine", "High fielder"]
## What it means for somebody playing as them, or against them.
const WHAT_FOR: Array[String] = ["", "runs and dashes faster", "hard to tackle, and tackles quicker",
	"straighter shots, and more green on the bar", "straighter kick passes, and more green on the bar",
	"gets tackles ready quicker", "dashes again sooner", "gets up higher for a high ball"]
## The attribute behind each. Strength and reach in the air aren't attributes (see strength_of).
const ATTRIBUTES: Array[StringName] = [&"", &"pace", &"", &"shooting", &"passing", &"tackling", &"stamina", &""]

## How far an attribute has to be above what is usual for somebody in their position as good as they are.
const STANDS_OUT := 8.0
# What counts as standing out just as much for the other two.
const STRONG_FROM := 15.0   # strength_of() above 50
const REACH_FROM  := 0.75   # HighBall.reach_of()

## Strength of each LookData.Build, and what being the tallest adds.
const BUILD_STRENGTH: Array[float] = [32.0, 50.0, 68.0]
const HEIGHT_STRENGTH := 6.0


## How strong somebody is (0–100), which is how they are built: 50 is average. It counts in every
## tackle (Referee.strength_gap), and costs a little in a dash (DashRules.build_speed).
static func strength_of(look: LookData) -> float:
	return BUILD_STRENGTH[look.build] + clampf((look.height - 1.0) / HighBall.HEIGHT_RANGE, -1.0, 1.0) * HEIGHT_STRENGTH


## What a player is known for. Goalkeepers do another job, and all-rounders aren't known for one thing.
static func of(p: PlayerData) -> Kind:
	if p.position == "GK":
		return Kind.NONE
	var bias: Dictionary = PlayerFactory.ROLE_BIAS[p.position]
	var level := SquadRules.natural_rating(p) - PlayerFactory.role_bonus(p.position)
	var best := Kind.NONE
	var most := 1.0
	for kind: Kind in Kind.values():
		var above := 0.0
		if ATTRIBUTES[kind] != &"":
			if String(ATTRIBUTES[kind]) not in PlayerFactory.STANDOUTS[p.position]:
				continue   # a back who shoots well for a back is no sharpshooter
			above = (p.get(ATTRIBUTES[kind]) - level - int(bias.get(String(ATTRIBUTES[kind]), 0))) / STANDS_OUT
		elif kind == Kind.POWERHOUSE:
			above = (strength_of(Appearance.look_of(p)) - 50.0) / STRONG_FROM
		elif kind == Kind.HIGH_FIELDER:
			above = HighBall.reach_of(Appearance.look_of(p).height, p.jump) / REACH_FROM
		if above >= most:
			most = above
			best = kind
	return best


## The same in a match between these players, for its badge: nobody is a flyer there if half of the
## others are quicker.
static func among(p: PlayerData, everyone: Array[PlayerData]) -> Kind:
	var kind := of(p)
	if ATTRIBUTES[kind] == &"":
		return kind
	var better := 0
	for other in everyone:
		better += int(other.get(ATTRIBUTES[kind]) > p.get(ATTRIBUTES[kind]))
	return kind if better * 3 < everyone.size() else Kind.NONE


## "Flyer: runs and dashes faster", or "" for nobody in particular.
static func text(p: PlayerData) -> String:
	var kind := of(p)
	return "%s: %s" % [NAMES[kind], WHAT_FOR[kind]] if kind != Kind.NONE else ""
