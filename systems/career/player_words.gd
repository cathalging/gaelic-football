class_name PlayerWords
extends RefCounted
## PlayerWords — puts what is known about a player into words, the same on every screen.

const ROLE_NAMES := {"GK": "Goalkeeper", "DEF": "Back", "MID": "Midfielder", "FWD": "Forward"}
const _AVERAGE_CM := 183.0   # of LookData.height 1
const _LEVELS: Array[int] = [20, 35, 65, 80]
const _FORM: Array[String] = ["Awful", "Poor", "Steady", "Good", "Superb"]
const _MORALE: Array[String] = ["Very low", "Low", "Content", "Good", "Superb"]


static func form(p: PlayerData) -> String:
	return _FORM[_level(p.form)]


static func morale(p: PlayerData) -> String:
	return mood_text(p.morale)


## Morale from 0 to 100, of a player or a whole team, in a word.
static func mood_text(level: int) -> String:
	return _MORALE[_level(level)]


## Why they can't play and for how long, or "" if they can.
static func out_text(p: PlayerData) -> String:
	if p.injury_weeks > 0:
		return "Out for %s with %s" % [SquadLife.weeks_text(p.injury_weeks), p.injury]
	return "Banned for the next match" if p.ban > 0 else ""


## What stands out about them, short enough for a list.
static func status(p: PlayerData) -> String:
	if p.injury_weeks > 0:
		return "Out %d wk" % p.injury_weeks
	if p.ban > 0:
		return "Banned"
	if p.is_at_odds:
		return "At odds"
	if p.loan_from != 0:
		return "On loan"
	if p.next_club != 0:
		return "Leaving"
	if p.is_listed:
		return "For sale"
	if p.promise_weeks > 0:
		return "Promised"
	return ""


static func foot(p: PlayerData) -> String:
	return ["right-footed", "left-footed", "two-footed"][p.foot]


## How tall they are and how they jump, which count under a high ball, and how strong they are, which
## counts in a tackle.
static func in_the_air(p: PlayerData) -> String:
	return "%d cm, %s, %s" % [roundi(_AVERAGE_CM * Appearance.look_of(p).height),
			["light", "average build", "strong"][Appearance.look_of(p).build],
			"a big jump" if p.jump >= 60 else "a poor jump" if p.jump <= 40 else "an average jump"]


## What they are known for, to go before other words about them: "Flyer. " or "".
static func known_for(p: PlayerData) -> String:
	var kind := PlayerStyle.of(p)
	return PlayerStyle.NAMES[kind] + ". " if kind != PlayerStyle.Kind.NONE else ""


## What somebody has done, for a line about a season or a career: "2-14, 5 assists", or for a
## goalkeeper "31 saves, 1 clean sheet".
static func record_text(is_keeper: bool, goals: int, points: int, assists: int, saves: int, clean_sheets: int) -> String:
	if not is_keeper:
		return "%d-%02d, %s" % [goals, points, "1 assist" if assists == 1 else "%d assists" % assists]
	return "%s, %s%s" % ["1 save" if saves == 1 else "%d saves" % saves,
			"1 clean sheet" if clean_sheets == 1 else "%d clean sheets" % clean_sheets,
			", %d-%02d scored" % [goals, points] if goals + points > 0 else ""]


## A few lines about a player, for beside a list.
static func summary(p: PlayerData, season: int) -> String:
	var lines: Array[String] = [
		"%s, age %d, %s, %s" % [ROLE_NAMES[p.position], p.age, p.nationality, foot(p)],
		known_for(p) + in_the_air(p),
		"Pace %d   Passing %d   Shooting %d" % [p.pace, p.passing, p.shooting],
		"Tackling %d   Stamina %d   %s" % [p.tackling, p.stamina, promise(p)],
	]
	if p.wage > 0:
		lines.append("Worth %s, on %s a week to %d" % [
				PlayerMarket.money_text(PlayerMarket.value(p, season)),
				PlayerMarket.money_text(p.wage), p.contract_until])
	if out_text(p) != "":
		lines.append(out_text(p))
	if p.promise_weeks > 0:
		lines.append("Promised %d starts in the next %s" % [p.promised_starts,
				SquadLife.weeks_text(p.promise_weeks)])
	return "\n".join(lines)


## What counts in a role, most important first, with what it does in a match.
const COUNTS := {
	"GK": [&"tackling", &"passing", &"pace"],
	"DEF": [&"tackling", &"pace", &"stamina"],
	"MID": [&"passing", &"stamina", &"pace", &"tackling", &"shooting"],
	"FWD": [&"shooting", &"pace", &"passing"],
}
const WHAT_FOR := {
	&"tackling": "wins the ball", &"pace": "runs and dashes faster", &"stamina": "dashes more, tires less",
	&"passing": "straighter kicks, keeps the ball", &"shooting": "straighter shots",
}
## What an attribute is called for a player in this position: a goalkeeper's tackling is their hands.
static func attribute_name(attribute: String, position: String) -> String:
	return "Saving" if position == "GK" and attribute == "tackling" else attribute.capitalize()


const _PLACE_NAMES := {"GK": "In goal", "DEF": "In defence", "MID": "In midfield", "FWD": "In attack"}


## How a player would do in a role: what counts there, how they are at it, and where else they fit.
static func in_role(p: PlayerData, role: String) -> String:
	var parts: Array[String] = []
	for attribute: StringName in COUNTS[role]:
		var use: String = "stops shots" if role == "GK" and attribute == &"tackling" else WHAT_FOR[attribute]
		parts.append("%s %d (%s)" % [str(attribute).capitalize(), p.get(attribute), use] if parts.size() < 3 \
				else "%s %d" % [str(attribute).capitalize(), p.get(attribute)])
	var elsewhere: Array[String] = []
	for other: String in SquadRules.ROLES:
		if other != role and (other != "GK" or p.position == "GK"):
			elsewhere.append("%s %d" % [_PLACE_NAMES[other].to_lower(), SquadRules.rating(p, other)])
	return "%s they rate %d: %s.\nElsewhere: %s." % [_PLACE_NAMES[role],
			SquadRules.rating(p, role), ", ".join(parts), ", ".join(elsewhere)]


## The same about a player elsewhere, with only what the manager knows.
static func scouted_summary(career: Career, p: PlayerData, home: ClubData) -> String:
	var known := Scouting.knowledge(career, p, home)
	var words: Array[String] = []
	for attribute: String in ["pace", "passing", "shooting", "tackling", "stamina"]:
		words.append("%s %s" % [attribute.capitalize(), Scouting.range_text(
				Scouting.estimate(career, p, known, attribute, p.get(attribute)))])
	words.append(promise(p) if Scouting.knows_potential(known) else "Promise unknown")
	var last := "Paid %s a week until %d" % [PlayerMarket.money_text(p.wage), p.contract_until] \
			if p.wage > 0 else ("Plays for %s" % home.club_name if home != null else "Without a club")
	if p.injury_weeks > 0:
		last += ", out %d wk" % p.injury_weeks
	return "%s, age %d, %s, %s\n%s\n%s   %s\n%s   %s\n%s   %s\n%s" % ([ROLE_NAMES[p.position], p.age,
			p.nationality, foot(p), in_the_air(p)] + words + [last])


## Where somebody from elsewhere would stand among the manager's own in their position, as far as the scouts can tell:
## "Would be your best forward", "About 3rd of your 9 forwards".
static func place_in_squad(career: Career, p: PlayerData, home: ClubData) -> String:
	var seems := Scouting.rating(career, p, home)
	var middle := (seems.x + seems.y) / 2.0
	var better := 0
	var others := 0
	for q in career.managed_club.squad:
		if q.position == p.position and q != p:
			others += 1
			better += int(SquadRules.natural_rating(q) >= middle)
	var role: String = ROLE_NAMES[p.position].to_lower()
	if better == 0:
		return "%s your best %s" % ["Would be" if seems.x == seems.y else "Could be", role]
	return "About %s of your %d %ss" % [PlayerWords.ordinal(better + 1), others + 1, role]


## How much better they could get. Never say the number.
static func promise(p: PlayerData) -> String:
	var gap := p.potential - SquadRules.natural_rating(p)
	if p.age >= PlayerLife.LAST_LEARNS and gap >= 2:   # they have been better, and won't be again
		return "Past their best"
	for step: Array in [[2, "At their best"], [6, "Nearly there"], [12, "Room to improve"],
			[19, "Much to come"]]:
		if gap < step[0]:
			return step[1]
	return "Huge promise"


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
