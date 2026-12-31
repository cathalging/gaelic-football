class_name SquadRules
extends RefCounted
## SquadRules — what makes a player good in each role, and picking the best fifteen.

const STARTERS := 15
## Rating points a manager's full trust is worth when the team is picked.
const TRUST_WORTH := 0.1
## … and in goal, where a manager sticks with somebody they believe in.
const TRUST_WORTH_KEEPER := 0.2
## … and a start somebody was promised, so that an assistant doesn't break the manager's word.
const PROMISE_WORTH := 12.0
const ROLES: Array[String] = ["GK", "DEF", "MID", "FWD"]


## The role that suits each place in a club's formation, in the order of ClubData.squad.
static func line_up(club: ClubData) -> Array[String]:
	return Formation.roles_of(club.tactics if club != null and club.tactics != null \
			else TacticsData.new())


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
	var roles := line_up(club)
	for i in STARTERS:
		sum += rating(club.squad[i], roles[i])
	return roundi(float(sum) / STARTERS)


## How well a player can be expected to do in a role this week, tiredness and mood included.
static func rating_today(p: PlayerData, role: String) -> float:
	return rating(p, role) * SquadLife.match_factor(p)


## The rating of the team as it can be expected to play this week, in goal, defence, midfield and
## attack, in the order of ROLES. 0 for a line with nobody in it.
static func line_ratings(club: ClubData) -> Array[int]:
	var sums: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var counts: Array[int] = [0, 0, 0, 0]
	var roles := line_up(club)
	for i in STARTERS:
		var line := ROLES.find(roles[i])
		sums[line] += rating_today(club.squad[i], roles[i])
		counts[line] += 1
	var out: Array[int] = []
	for i in ROLES.size():
		out.append(roundi(sums[i] / counts[i]) if counts[i] > 0 else 0)
	return out


## What the ratings of the starting fifteen add up to, this week.
static func strength_today(club: ClubData) -> float:
	var sum := 0.0
	var roles := line_up(club)
	for i in STARTERS:
		sum += rating_today(club.squad[i], roles[i])
	return sum


## How many rating points the team would gain, or lose, if two places in the squad were swapped.
static func swap_change(club: ClubData, a: int, b: int) -> int:
	var roles := line_up(club)
	var change := 0.0
	for swap: Vector2i in [Vector2i(a, b), Vector2i(b, a)]:
		if swap.x < STARTERS:
			change += rating_today(club.squad[swap.y], roles[swap.x]) \
					- rating_today(club.squad[swap.x], roles[swap.x])
	return roundi(change)


## How many rating points the best team for this week would gain.
static func best_change(club: ClubData) -> int:
	var other := ClubData.new()
	other.tactics = club.tactics
	other.squad = club.squad.duplicate()
	pick_best(other)
	return maxi(roundi(strength_today(other) - strength_today(club)), 0)   # keeping a promise can cost some


## Reorder the squad so that the best fifteen for the next match start. Goalkeepers are only
## picked in goal and nobody else is, and injured players are left out, unless there are too
## few others.
static func pick_best(club: ClubData) -> void:
	var left := club.squad.duplicate()
	var picked: Array[PlayerData] = []
	for role in line_up(club):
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
	FallingOut.forget(club, p)
	var place := club.squad.find(p)
	if place < STARTERS and club.squad.size() > STARTERS:
		var best := _best_for(line_up(club)[place], club.squad.slice(STARTERS))
		club.squad[club.squad.find(best)] = p
		club.squad[place] = best
	club.squad.erase(p)


## Swap each injured starter for the best substitute. Returns [who went out, who came in] for
## each.
static func replace_unavailable(club: ClubData) -> Array[Array]:
	var changes: Array[Array] = []
	var roles := line_up(club)
	for i in STARTERS:
		if SquadLife.is_available(club.squad[i]):
			continue
		var best := _best_for(roles[i], club.squad.slice(STARTERS))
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
		var score := rating_today(p, role) + (p.trust - 50) * (TRUST_WORTH_KEEPER if role == "GK" else TRUST_WORTH) \
				+ (PROMISE_WORTH if p.promise_weeks > 0 and p.promised_starts > 0 else 0.0)
		score += 1000.0 if p.position == role else 0.0
		score += 10000.0 if (p.position == "GK") == (role == "GK") else 0.0
		score += 100000.0 if SquadLife.is_available(p) else 0.0
		if score > best_score:
			best = p
			best_score = score
	return best
