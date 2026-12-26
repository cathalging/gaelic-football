class_name PlayerWords
extends RefCounted
## PlayerWords — puts what is known about a player into words, the same on every screen.

const ROLE_NAMES := {"GK": "Goalkeeper", "DEF": "Back", "MID": "Midfielder", "FWD": "Forward"}
const _LEVELS: Array[int] = [20, 35, 65, 80]
const _FORM: Array[String] = ["Awful", "Poor", "Steady", "Good", "Superb"]
const _MORALE: Array[String] = ["Very low", "Low", "Content", "Good", "Superb"]


static func form(p: PlayerData) -> String:
	return _FORM[_level(p.form)]


static func morale(p: PlayerData) -> String:
	return _MORALE[_level(p.morale)]


## What stands out about them, short enough for a list.
static func status(p: PlayerData) -> String:
	if p.injury_weeks > 0:
		return "Out %d wk" % p.injury_weeks
	if p.is_listed:
		return "For sale"
	if p.promise_weeks > 0:
		return "Promised"
	return ""


## A few lines about a player, for beside a list.
static func summary(p: PlayerData, season: int) -> String:
	var lines: Array[String] = [
		"%s, age %d, %s" % [ROLE_NAMES[p.position], p.age, p.nationality],
		"Pace %d   Passing %d   Shooting %d" % [p.pace, p.passing, p.shooting],
		"Tackling %d   Stamina %d" % [p.tackling, p.stamina],
	]
	if p.wage > 0:
		lines.append("Worth %s, paid %s a week until %d" % [
				PlayerMarket.money_text(PlayerMarket.value(p, season)),
				PlayerMarket.money_text(p.wage), p.contract_until])
	if p.injury_weeks > 0:
		lines.append("Out for %s with %s" % [SquadLife.weeks_text(p.injury_weeks), p.injury])
	if p.promise_weeks > 0:
		lines.append("Promised %d starts in the next %s" % [p.promised_starts,
				SquadLife.weeks_text(p.promise_weeks)])
	return "\n".join(lines)


static func _level(value: int) -> int:
	var level := 0
	while level < _LEVELS.size() and value >= _LEVELS[level]:
		level += 1
	return level


## "1st", "2nd", "11th".
static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return str(n) + ({1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th") as String)
