class_name SquadRules
extends RefCounted
## SquadRules — what makes a player good in each role, and picking the best fifteen.

const STARTERS := 15
const ROLES: Array[String] = ["GK", "DEF", "MID", "FWD"]
## Role of each place in the line-up, in the order of ClubData.squad.
const LINE_UP: Array[String] = [
	"GK", "DEF", "DEF", "DEF", "DEF", "DEF", "DEF", "MID", "MID",
	"FWD", "FWD", "FWD", "FWD", "FWD", "FWD",
]
const PLACE_NAMES: Array[String] = [
	"Goalkeeper", "Left corner back", "Full back", "Right corner back", "Left half back",
	"Centre back", "Right half back", "Midfield", "Midfield", "Left half forward",
	"Centre forward", "Right half forward", "Left corner forward", "Full forward",
	"Right corner forward",
]


## How good a player is in a role (0–100).
static func rating(p: PlayerData, role: String) -> int:
	var value := 0.0
	match role:
		"GK":
			value = p.tackling * 0.4 + p.passing * 0.4 + p.pace * 0.2
		"DEF":
			value = p.tackling * 0.45 + p.pace * 0.3 + p.stamina * 0.25
		"MID":
			value = p.passing * 0.3 + p.stamina * 0.3 + p.pace * 0.2 + p.tackling * 0.1 \
					+ p.shooting * 0.1
		_:
			value = p.shooting * 0.5 + p.pace * 0.35 + p.passing * 0.15
	return roundi(value)


## A player's rating in the position they are listed at.
static func natural_rating(p: PlayerData) -> int:
	return rating(p, p.position)


## Average rating of the starting fifteen, each in the place they are picked.
static func team_rating(club: ClubData) -> int:
	var sum := 0
	for i in STARTERS:
		sum += rating(club.squad[i], LINE_UP[i])
	return roundi(float(sum) / STARTERS)


## Reorder the squad so that the best player for each place starts. Goalkeepers are only
## picked in goal, and nobody else is.
static func pick_best(club: ClubData) -> void:
	var left := club.squad.duplicate()
	var picked: Array[PlayerData] = []
	for role in LINE_UP:
		var best: PlayerData = null
		for p in left:
			if (p.position == "GK") != (role == "GK"):
				continue
			if best == null or _suits_better(p, best, role):
				best = p
		picked.append(best)
		left.erase(best)
	left.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return a.position < b.position if a.position != b.position \
				else natural_rating(a) > natural_rating(b))
	picked.append_array(left)
	club.squad.assign(picked)


## Someone listed at the position comes before a better player from another line.
static func _suits_better(p: PlayerData, best: PlayerData, role: String) -> bool:
	if (p.position == role) != (best.position == role):
		return p.position == role
	return rating(p, role) > rating(best, role)
