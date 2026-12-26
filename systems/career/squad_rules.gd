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


## How well a player can be expected to do in a role this week, tiredness and mood included.
static func rating_today(p: PlayerData, role: String) -> float:
	return rating(p, role) * SquadLife.match_factor(p)


## Reorder the squad so that the best fifteen for the next match start. Goalkeepers are only
## picked in goal and nobody else is, and injured players are left out, unless there are too
## few others.
static func pick_best(club: ClubData) -> void:
	var left := club.squad.duplicate()
	var picked: Array[PlayerData] = []
	for role in LINE_UP:
		var best := _best_for(role, left)
		picked.append(best)
		left.erase(best)
	left.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return a.position < b.position if a.position != b.position \
				else natural_rating(a) > natural_rating(b))
	picked.append_array(left)
	club.squad.assign(picked)


## Take a player out of the squad. If they were in the team, the best substitute takes their
## place, so that everyone else keeps theirs.
static func remove(club: ClubData, p: PlayerData) -> void:
	var place := club.squad.find(p)
	if place < STARTERS and club.squad.size() > STARTERS:
		var best := _best_for(LINE_UP[place], club.squad.slice(STARTERS))
		club.squad[club.squad.find(best)] = p
		club.squad[place] = best
	club.squad.erase(p)


## Swap each injured starter for the best substitute. Returns [who went out, who came in] for
## each.
static func replace_unavailable(club: ClubData) -> Array[Array]:
	var changes: Array[Array] = []
	for i in STARTERS:
		if SquadLife.is_available(club.squad[i]):
			continue
		var best := _best_for(LINE_UP[i], club.squad.slice(STARTERS))
		if best == null or not SquadLife.is_available(best):
			continue
		var out := club.squad[i]
		club.squad[club.squad.find(best)] = out
		club.squad[i] = best
		changes.append([out, best])
	return changes


## The most suitable of some players: fit before injured, then a keeper for goal and an
## outfielder for elsewhere, then someone from the right line, then the better player.
static func _best_for(role: String, players: Array[PlayerData]) -> PlayerData:
	var best: PlayerData = null
	var best_score := -INF
	for p in players:
		var score := rating_today(p, role)
		score += 1000.0 if p.position == role else 0.0
		score += 10000.0 if (p.position == "GK") == (role == "GK") else 0.0
		score += 100000.0 if SquadLife.is_available(p) else 0.0
		if score > best_score:
			best = p
			best_score = score
	return best
