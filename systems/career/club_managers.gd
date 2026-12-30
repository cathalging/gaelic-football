class_name ClubManagers
extends RefCounted
## ClubManagers — the manager of the club a person plays for in a Player Career: what they are like, what they
## want from a player, and when they go. Who it is comes from People, and what they are like from the career's
## seed, so only how many managers a club has had is stored (ClubData.manager_terms).
##
## Each kind gives with one hand and takes with the other, so none is better for everybody.

enum Kind { TASKMASTER, YOUTH, OLD_SCHOOL, GAMBLER, PERFECTIONIST, PEOPLE_PERSON, ANALYST }

## Name, what they say about themselves, and what it means for a player.
const KINDS: Array[Array] = [
	["A taskmaster", "I have never seen anybody work too hard.",
			"Extra sessions impress them far more. Taking it easy costs you."],
	["Believes in youth", "If you're good enough, you're old enough.",
			"Players of 22 and under are trusted sooner, those over 28 later."],
	["Old school", "You learn this game by playing it, and that takes years.",
			"Players over 26 are trusted sooner, those of 21 and under later."],
	["A gambler", "Show me something I haven't seen before.",
			"Loves it when you aim higher, and forgives a miss. Playing it safe earns nothing."],
	["A perfectionist", "I ask for one thing. I expect to get it.",
			"Meeting a target is worth half as much again. Missing one costs double."],
	["Good with people", "Everybody has a bad day. My door is open.",
			"A bad match costs half as much trust, but a good one earns less too."],
	["Lives for numbers", "I've watched your last six matches. Twice.",
			"Time spent on match videos impresses them far more. Meeting supporters doesn't."],
]

const YOUNG := 22
const NO_LONGER_YOUNG := 28
const LEARNER := 21
const EXPERIENCED := 27
## Where trust settles for the players a manager believes in, and for the others.
const _BELIEVES := 60
const _DOUBTS := 44
const _MIDDLE := 50

## Weeks when a board looks at how the season is going, and places below its aim before it worries.
const _REVIEWS: Array[int] = [8, 13]
const _PATIENCE := 3
const _PATIENCE_AT_END := 2
const _PER_PLACE := 0.13
const _MOST_LIKELY := 0.7
## Places above the aim before bigger clubs come for a manager, and the chance that one does.
const _WANTED := 3
const _POACHED := 0.25
## Share of what the last manager thought of a player that the next one takes over.
const _REPUTATION_KEPT := 0.3


static func kind_of(career: Career, club: ClubData) -> Kind:
	var seed_of := hash([career.career_seed, club.id, club.manager_terms, "manager's character"])
	return posmod(seed_of, KINDS.size()) as Kind


## What they are like, in a word or two.
static func character(career: Career, club: ClubData) -> String:
	return KINDS[kind_of(career, club)][0]


## What that means for somebody who plays for them.
static func about(career: Career, club: ClubData) -> String:
	return KINDS[kind_of(career, club)][2]


static func name_at(career: Career, club: ClubData) -> String:
	return People.name_of(career, People.MANAGER, club)


# ── What they want from a player ───────────────────────────────────────────────
# All about the person whose turn it is, and the club they play for.

static func _is(career: Career, kind: Kind) -> bool:
	return kind_of(career, career.managed_club) == kind


## Where their trust in the player goes by itself.
static func settles_at(career: Career) -> int:
	var age := career.controlled_player.age
	match kind_of(career, career.managed_club):
		Kind.YOUTH:
			return _BELIEVES if age <= YOUNG else _DOUBTS if age > NO_LONGER_YOUNG else _MIDDLE
		Kind.OLD_SCHOOL:
			return _BELIEVES if age >= EXPERIENCED else _DOUBTS if age <= LEARNER else _MIDDLE
	return _MIDDLE


## Trust for how the week was spent, on top of what any manager gives.
static func extra_for_week(career: Career) -> float:
	var life := career.player_life
	var out := 0.0
	if _is(career, Kind.TASKMASTER):
		out += [-1.2, 0.0, 1.2][life.effort]
	elif _is(career, Kind.ANALYST):
		out += 1.2 if life.free_time == PlayerLife.FreeTime.VIDEO \
				else -0.6 if life.free_time == PlayerLife.FreeTime.SUPPORTERS else 0.0
	return out


## The trust a match earned or cost, as this manager sees it.
static func for_match(career: Career, trust: float) -> float:
	if _is(career, Kind.PEOPLE_PERSON):
		return trust * (0.5 if trust < 0.0 else 0.8)
	return trust


## The trust for a target met or missed at a MatchTargets.Level, as this manager sees it.
static func for_target(career: Career, level: MatchTargets.Level, trust: float) -> float:
	match kind_of(career, career.managed_club):
		Kind.GAMBLER:
			if level == MatchTargets.Level.BOLD:
				return trust * 1.4 if trust > 0.0 else 0.0
			return 0.0 if level == MatchTargets.Level.SAFE and trust > 0.0 else trust
		Kind.PERFECTIONIST:
			return trust * (1.5 if trust > 0.0 else 2.0)
	return trust


## What this manager makes of going for a MatchTargets.Level, or "" if they are like any other.
static func aim_help(career: Career, level: MatchTargets.Level) -> String:
	match kind_of(career, career.managed_club):
		Kind.GAMBLER:
			return ["Your manager is a gambler. This earns you nothing.", "",
					"Your manager is a gambler. They love this, and forgive a miss."][level]
		Kind.PERFECTIONIST:
			return "Your manager is a perfectionist. It is worth more, and a miss costs double."
	return ""


# ── Coming and going ───────────────────────────────────────────────────────────

## Once a week, for each club that somebody plays for. Call after their own week.
static func after_week(career: Career) -> void:
	var clubs: Array[ClubData] = []
	Managers.each_playing(career, func() -> void:
		if career.managed_club not in clubs:
			clubs.append(career.managed_club))
	for club in clubs:
		var why := _leaves(career, club)
		if why != "":
			change(career, club, why)


## Why the manager goes this week, or "" if they stay.
static func _leaves(career: Career, club: ClubData) -> String:
	var week := career.current_round
	var is_end := week == LeagueRules.last_round(career)
	if (not is_end and week not in _REVIEWS) or club.aim_position <= 0:
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, week, club.id, "manager's job"])
	var short_by := LeagueRules.position_of(career, club) - club.aim_position
	if short_by >= (_PATIENCE_AT_END if is_end else _PATIENCE) \
			and rng.randf() < minf(short_by * _PER_PLACE, _MOST_LIKELY):
		return "%s are %s, and the board wanted better. {old} has lost the job." % [club.club_name,
				PlayerWords.ordinal(LeagueRules.position_of(career, club))]
	if is_end and -short_by >= _WANTED and rng.randf() < _POACHED:
		return "After a season like that, a bigger club was always going to call. {old} has left %s." % club.club_name
	return ""


## Put a new manager in charge of a club, and introduce them to everyone who plays there.
static func change(career: Career, club: ClubData, why: String) -> void:
	var old := name_at(career, club)
	var before := kind_of(career, club)
	club.manager_terms += 1
	while kind_of(career, club) == before or name_at(career, club) == old:
		club.manager_terms += 1
	ClubStyles.give(club)
	Managers.each_playing(career, func() -> void:
		if career.managed_club == club:
			_introduce(career, why.replace("{old}", old)))


static func _introduce(career: Career, why: String) -> void:
	var p := career.controlled_player
	var club := career.managed_club
	p.trust = roundi(_MIDDLE + (p.trust - _MIDDLE) * _REPUTATION_KEPT)
	career.player_life.talk_wait = 0
	Inbox.post(career, Inbox.NEWS, "New manager at %s" % club.club_name,
			"%s\n\n%s takes over. \"%s\"\n\n%s: %s\n\nThe style of play from now on: %s.\n\nWhat the last manager thought of you hardly counts now. Everybody starts again." % [
			why, name_at(career, club), KINDS[kind_of(career, club)][1], character(career, club),
			about(career, club), TeamStyle.name_of(club.tactics).to_lower()], People.MANAGER)
