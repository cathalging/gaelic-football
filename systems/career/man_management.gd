class_name ManManagement
extends RefCounted
## ManManagement — what a manager says to a player on their own, and to the team before a match. What works
## depends on how things are, which is what the manager has to judge. There is no chance in it, so that a
## screen can say what came of it.

const Effect := MailEvents.Effect

enum Talk { PRAISE, WARN, REASSURE }

## What each is called, and when it does good.
const TALKS: Array[Array] = [
	["Well done", "For somebody in good form."],
	["Not good enough", "For somebody in poor form. It hurts, but wakes them up."],
	["Put an arm around them", "For somebody who is down, or left out."],
]
## Weeks before the same player will listen again.
const REST := 3
## How much more a quiet player makes of what is said to them.
const _TO_HEART := 1.5
## What an arm around them takes off a grievance.
const _KIND_WORD := 12
## A change in the morale of a leader that the others notice, and what it does to them.
const _WORTH_TELLING := 9
const _WORD_GETS_ROUND := 2
const _DOWN := 42
const _UP := 58

## What a team can be told, and what it is for.
const TEAM_TALKS: Array[Array] = [
	["Nobody gives us a chance", "Takes the pressure off against a stronger team. Sounds like an excuse against a weaker one."],
	["I expect a win today", "Wakes up a team that is better than the other one. Weighs on a team that isn't."],
	["Go out and enjoy it", "Good for a happy team. Not much use to an unhappy one."],
	["You owe them for last week", "Gets an answer after a defeat. An insult after a win."],
]
## Rating points that make one team the stronger.
const _GAP := 3


# ── One player ─────────────────────────────────────────────────────────────────

## What a talk would do now: its changes, as MailEvents effects, and how the player took it. It depends on what
## they are like, and the others hear about it if they are one of those they look up to.
static func reaction(career: Career, p: PlayerData, talk: Talk) -> Array:
	var out := _usual_reaction(p, talk)
	var changes: Dictionary = out[0]
	match Nature.of(p):
		Nature.Kind.FIERY when talk == Talk.WARN and p.form >= _DOWN and p.form < _UP:
			changes[Effect.PLAYER_FORM] = 9
			changes[Effect.PLAYER] = -3
			out[1] = "%s was raging, and took it out on everybody at training." % p.display_name.get_slice(" ", 1)
		Nature.Kind.QUIET:
			changes[Effect.PLAYER] = roundi(changes[Effect.PLAYER] * _TO_HEART)
	if absi(changes[Effect.PLAYER]) >= _WORTH_TELLING and p in DressingRoom.leaders(career, career.managed_club):
		changes[Effect.SQUAD] = _WORD_GETS_ROUND * signi(changes[Effect.PLAYER])
		out[1] += " The others heard about it."
	return out


static func _usual_reaction(p: PlayerData, talk: Talk) -> Array:
	var surname := p.display_name.get_slice(" ", 1)
	match talk:
		Talk.PRAISE:
			if p.form >= _UP:
				return [{Effect.PLAYER: 10, Effect.PLAYER_FORM: 2}, "%s left with a big smile." % surname]
			if p.form >= _DOWN:
				return [{Effect.PLAYER: 4}, "%s nodded, and was glad you noticed." % surname]
			return [{Effect.PLAYER: -3}, "%s knows well it hasn't been good, and thinks you weren't watching." % surname]
		Talk.WARN:
			if p.form < _DOWN:
				return [{Effect.PLAYER_FORM: 12, Effect.PLAYER: -4}, "%s took it on the chin, and trained like a demon." % surname]
			if p.form < _UP:
				return [{Effect.PLAYER_FORM: 3, Effect.PLAYER: -7}, "%s thought that was harsh." % surname]
			return [{Effect.PLAYER: -13}, "%s has been one of your best players, and told everybody what you said." % surname]
	if p.morale < _DOWN:
		return [{Effect.PLAYER: 14}, "%s needed that." % surname]
	if p.weeks_out >= 2:
		return [{Effect.PLAYER: 9}, "%s still wants to play, but understands." % surname]
	return [{Effect.PLAYER: 2}, "%s is grand, and wondered what that was about." % surname]


## Have a word with a player. Returns false, having changed nothing, if they have had one lately.
static func talk_to(career: Career, p: PlayerData, talk: int) -> bool:
	if talk not in Talk.values() or p.talk_rest > 0:
		return false
	var changes: Dictionary = reaction(career, p, talk)[0]
	for effect: Effect in changes:
		Mail.change(career, effect, changes[effect], p)
	p.talk_rest = REST
	if talk == Talk.WARN and p.form >= _UP:
		FallingOut.upset(p, FallingOut.Cause.HARSH)
	elif talk == Talk.REASSURE:
		FallingOut.soothe(p, _KIND_WORD)
	return true


# ── The team ───────────────────────────────────────────────────────────────────

## What a team talk would do before this week's match: how much better or worse they would play, in
## percent, and how it went down.
static func team_reaction(career: Career, talk: int) -> Array:
	var club := career.managed_club
	var gap := SquadRules.team_rating(rival_of(career)) - SquadRules.team_rating(club)
	var mood := team_morale(club)
	var last := Press.last_match(career)
	var last_outcome := LeagueRules.outcome(last, club) if last != null else 0
	match talk:
		0:
			if gap >= _GAP:
				return [3, "You could see the shoulders drop. They can't wait to get out there."]
			return [1, "A few nods."] if gap > -_GAP else [-2, "They looked at each other. Everybody gives them a chance."]
		1:
			if gap <= -_GAP:
				return [3, "Nobody spoke, and then everybody did. They are ready."]
			return [1, "They took it well."] if gap < _GAP else [-2, "It went very quiet."]
		2:
			if mood >= _UP:
				return [3, "They were laughing on the way out. Watch them go."]
			return [1, "They'll try."] if mood >= _DOWN else [-1, "Nobody is enjoying much at the moment."]
	if last_outcome < 0:
		return [3, "They have been waiting all week to put it right."]
	return [0, "They weren't sure what you meant."] if last_outcome == 0 else [-2, "They won last week. They thought they had done well."]


## Talk to the team, once before each match. Returns false, having changed nothing, if that can't be done.
static func talk_to_team(career: Career, talk: int) -> bool:
	if not can_talk_to_team(career) or talk < 0 or talk >= TEAM_TALKS.size():
		return false
	say(career, talk, team_reaction(career, talk)[0])
	return true


## The talk that would work best this week.
static func best_talk(career: Career) -> int:
	var best := 0
	for talk in TEAM_TALKS.size():
		if team_reaction(career, talk)[0] > team_reaction(career, best)[0]:
			best = talk
	return best


## The team is told something, and plays `lift` percent better for it.
static func say(career: Career, talk: int, lift: int) -> void:
	var manager := career.managers[career.seat]
	manager.team_talk = talk
	manager.team_talk_did = lift
	for p in career.managed_club.squad:
		p.lift = lift


static func can_talk_to_team(career: Career) -> bool:
	return career.managers[career.seat].team_talk == -1 and rival_of(career) != null


static func rival_of(career: Career) -> ClubData:
	var f := LeagueRules.club_fixture(career, career.managed_club, career.current_round)
	return Press.other_side(f, career.managed_club) if f != null and not f.played else null


## The average of the starting fifteen.
static func team_morale(club: ClubData) -> int:
	var sum := 0
	for p in club.squad.slice(0, SquadRules.STARTERS):
		sum += p.morale
	return roundi(float(sum) / SquadRules.STARTERS)


## The week is over, and what was said is forgotten.
static func new_week(career: Career) -> void:
	var manager := career.managers[career.seat]
	manager.team_talk = -1
	manager.team_talk_did = 0
