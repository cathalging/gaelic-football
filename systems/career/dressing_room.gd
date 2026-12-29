class_name DressingRoom
extends RefCounted
## DressingRoom — who the players look up to, who is captain, and who learns from whom. A manager picks
## the captain and the pairs. Where nobody has, which is every club the computer runs, there is no captain
## to speak of and nothing changes.

## How the others take to a captain.
enum Suits { NO, WELL, PERFECTLY }

## The players the rest take their lead from.
const LEADERS := 4
const MOST_PAIRS := 3
const PUPIL_AGE := 21        ## the oldest who can learn from somebody
const TEACHER_AGE := 26      ## the youngest who can teach
const NEW_CAPTAIN := 8       ## morale, for whoever is made captain
const OLD_CAPTAIN := -15     ## … and whoever it is taken from
const _PERFECT := 70         ## of standing()
const _GOOD := 55
## Points higher that everybody's morale settles, for each of Suits.
const _SETTLES: Array[int] = [-3, 2, 4]
## Share of a defeat's blow to morale that the captain takes away.
const _COMFORT: Array[float] = [0.0, 0.34, 0.67]
## How much faster a pupil improves in what their teacher is best at, and in the rest.
const _BEST := 1.5
const _REST := 1.05
const _FROM_PROFESSIONAL := 1.08
## Matches count as experience up to here, and years at a club too.
const _YEARS := 6


# ── Standing ───────────────────────────────────────────────────────────────────

## How much the others look up to a player (0–100): age, ability, years at the club and character.
static func standing(career: Career, club: ClubData, p: PlayerData) -> int:
	var years := career.season - p.joined_season if p.joined_season > 0 else p.age - 19   # before anybody kept count
	var out := 20.0 + clampf((p.age - 20) * 3.0, 0.0, 30.0) + clampi(years, 0, _YEARS) * 2.0 \
			+ clampf((SquadRules.natural_rating(p) - _usual_rating(club)) * 1.5, -12.0, 18.0)
	match Nature.of(p):
		Nature.Kind.LEADER: out += 20.0
		Nature.Kind.PROFESSIONAL: out += 6.0
		Nature.Kind.QUIET: out -= 10.0
		Nature.Kind.EASY_GOING: out -= 4.0
	return clampi(roundi(out), 0, 100)


static func _usual_rating(club: ClubData) -> float:
	var sum := 0.0
	for p in club.squad:
		sum += SquadRules.natural_rating(p)
	return sum / maxi(club.squad.size(), 1)


static func standing_text(level: int) -> String:
	if level >= _PERFECT:
		return "Looked up to"
	return "Respected" if level >= _GOOD else "Finding a place" if level >= 35 else "New face"


## Those the rest take their lead from, the most looked up to first.
static func leaders(career: Career, club: ClubData) -> Array[PlayerData]:
	return by_standing(career, club).slice(0, LEADERS)


static func by_standing(career: Career, club: ClubData) -> Array[PlayerData]:
	var levels := {}
	for p in club.squad:
		levels[p] = standing(career, club, p)
	var out := club.squad.duplicate()
	out.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return levels[a] > levels[b] if levels[a] != levels[b] else a.id < b.id)
	return out


# ── The captain ────────────────────────────────────────────────────────────────

## The captain, or null if there is none, or they have left.
static func captain(club: ClubData) -> PlayerData:
	var place := DecisionRules.place_of(club, club.captain) if club.captain != 0 else -1
	return club.squad[place] if place != -1 else null


## Where the captain is in the team, or -1 if they aren't in it.
static func captain_place(club: ClubData) -> int:
	var place := club.squad.find(captain(club))
	return place if place < SquadRules.STARTERS else -1


static func suits(career: Career, club: ClubData, p: PlayerData) -> Suits:
	var level := standing(career, club, p)
	return Suits.PERFECTLY if level >= _PERFECT else Suits.WELL if level >= _GOOD else Suits.NO


## What a player does for the others as captain, in words.
static func captain_text(how: Suits) -> String:
	if how == Suits.NO:
		return "The others don't look up to them yet. Morale settles %d points lower." % -_SETTLES[how]
	return "%s Morale settles %d points higher, and a defeat hurts the squad %s." % [
			"Everybody looks up to them." if how == Suits.PERFECTLY else "The others respect them.",
			_SETTLES[how], "a third as much" if how == Suits.PERFECTLY else "a third less"]


## Returns false, having changed nothing, if they can't be made captain. 0 = nobody.
static func set_captain(club: ClubData, player_id: int) -> bool:
	var place := DecisionRules.place_of(club, player_id)
	if player_id == club.captain or (player_id != 0 and place == -1):
		return false
	var before := captain(club)
	if before != null:
		before.morale = clampi(before.morale + OLD_CAPTAIN, 0, 100)
	if place != -1:
		club.squad[place].morale = clampi(club.squad[place].morale + NEW_CAPTAIN, 0, 100)
	club.captain = player_id
	return true


## Points higher or lower that morale settles for the captain, who has to be in the team to count.
static func settles(career: Career, club: ClubData) -> int:
	return _SETTLES[suits(career, club, captain(club))] if captain_place(club) != -1 else 0


## How much of a defeat's blow to morale is left.
static func blow(career: Career, club: ClubData) -> float:
	return 1.0 - _COMFORT[suits(career, club, captain(club))] if captain_place(club) != -1 else 1.0


# ── Learning from each other ───────────────────────────────────────────────────

## Who a player learns from, or null.
static func teacher_of(club: ClubData, pupil: PlayerData) -> PlayerData:
	if pupil.teacher == 0 or pupil.age > PUPIL_AGE:
		return null
	var place := DecisionRules.place_of(club, pupil.teacher)
	return club.squad[place] if place != -1 else null


static func pupils(club: ClubData) -> Array[PlayerData]:
	return club.squad.filter(func(p: PlayerData) -> bool: return teacher_of(club, p) != null)


## Those who could teach a player: older, in the same line, better, and not teaching anybody else. Whoever does
## already is one of them, though the pupil may be the better player by now.
static func teachers_for(club: ClubData, pupil: PlayerData) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	if pupil.age > PUPIL_AGE:
		return out
	var now := teacher_of(club, pupil)
	for p in club.squad:
		if p == now:
			out.append(p)
		elif p.age >= TEACHER_AGE and p.position == pupil.position \
				and SquadRules.natural_rating(p) > SquadRules.natural_rating(pupil) \
				and not club.squad.any(func(other: PlayerData) -> bool:
					return other != pupil and teacher_of(club, other) == p):
			out.append(p)
	return out


## What a teacher passes on: what they are best at of the things that count in their position.
static func lesson(teacher: PlayerData) -> String:
	var best := ""
	for attribute: StringName in PlayerWords.COUNTS[teacher.position]:
		if best == "" or teacher.get(attribute) > teacher.get(best):
			best = attribute
	return best


## Why a player can't be given a teacher now, or "" if they can.
static func problem(club: ClubData, pupil: PlayerData) -> String:
	if pupil.age > PUPIL_AGE:
		return "Only players of %d and under learn from somebody." % PUPIL_AGE
	if teacher_of(club, pupil) == null and pupils(club).size() >= MOST_PAIRS:
		return "%d pairs are as many as you can keep an eye on." % MOST_PAIRS
	return "" if not teachers_for(club, pupil).is_empty() \
			else "There is nobody of %d or over in their position who is better and free." % TEACHER_AGE


## Have a player learn from another, or 0 for nobody. Returns false, having changed nothing, if that can't be done.
static func set_teacher(club: ClubData, pupil_id: int, teacher_id: int) -> bool:
	var at := DecisionRules.place_of(club, pupil_id)
	if at == -1 or club.squad[at].teacher == teacher_id:
		return false
	var pupil := club.squad[at]
	if teacher_id != 0:
		var from := DecisionRules.place_of(club, teacher_id)
		if from == -1 or problem(club, pupil) != "" or club.squad[from] not in teachers_for(club, pupil):
			return false
	pupil.teacher = teacher_id
	return true


## How fast a pupil improves in something, compared with usual.
static func learning_rate(teacher: PlayerData, attribute: String) -> float:
	if teacher == null:
		return 1.0
	return (_BEST if attribute == lesson(teacher) else _REST) \
			* (_FROM_PROFESSIONAL if Nature.of(teacher) == Nature.Kind.PROFESSIONAL else 1.0)
