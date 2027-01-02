class_name MatchTargets
extends RefCounted
## MatchTargets — what the manager asks of the person's own player in the next match of a Player
## Career. The manager says what for, and the player how much of it to go for.
##
## The target follows from the week, so it is worked out and never stored. The amounts were set
## from what players in each position do in simulated matches: about four in five manage the
## first, half the second and a quarter the third. A goalkeeper's are from played matches, by a script that
## dives 0.4 to 0.5 s late: about 2 saves, 1.4 goals let in and 9 of 14 kickouts kept.

enum Kind { NONE = -1, SCORE, ASSISTS, WIN_BALL, CATCHES, PASSES, SAVES, KICKOUTS, LET_IN, HAND, CUT_OUT }
enum Level { SAFE, ASKED, BOLD }

const LEVEL_NAMES: Array[String] = ["Play it safe", "As asked", "Aim higher"]
const LEVEL_HELP: Array[String] = [
	"Little to gain, and it looks bad to miss it.",
	"This is what the manager asked you for.",
	"Worth twice as much, but a miss is showing off.",
]

## Position → what the manager may ask for, and how much of it at each Level. Nobody is asked for
## CATCHES, as half of the players win none in a match, or for ASSISTS, as three in ten midfielders set up two.
const _ASKS: Dictionary[String, Array] = {
	"DEF": [[Kind.WIN_BALL, [2, 3, 5]], [Kind.PASSES, [4, 7, 12]], [Kind.CUT_OUT, [1, 2, 4]]],
	"MID": [[Kind.HAND, [1, 2, 3]], [Kind.PASSES, [12, 15, 19]], [Kind.WIN_BALL, [4, 7, 10]], [Kind.CUT_OUT, [3, 5, 7]]],
	"FWD": [[Kind.SCORE, [1, 2, 4]], [Kind.PASSES, [1, 3, 6]], [Kind.HAND, [1, 3, 4]], [Kind.SCORE, [1, 2, 4]],
			[Kind.WIN_BALL, [1, 2, 3]]],
	"GK": [[Kind.SAVES, [1, 2, 4]], [Kind.KICKOUTS, [7, 9, 11]], [Kind.LET_IN, [3, 2, 1]]],
}
## Kind → one of it, and several.
const _TEXTS: Dictionary[Kind, Array] = {
	Kind.SCORE: ["Score a point", "Score %d points (a goal is 3)"],
	Kind.ASSISTS: ["Set up a score", "Set up %d scores"],
	Kind.WIN_BALL: ["Win the ball once", "Win the ball %d times"],
	Kind.CATCHES: ["Win a high ball", "Win %d high balls"],
	Kind.PASSES: ["Find a team-mate once", "Find a team-mate %d times"],
	Kind.SAVES: ["Make a save", "Make %d saves"],
	Kind.KICKOUTS: ["Keep a kickout", "Keep %d kickouts"],
	Kind.HAND: ["Score, or set up a score", "Score or set up %d scores"],
	Kind.CUT_OUT: ["Cut out a pass", "Cut out %d passes"],
	Kind.LET_IN: ["Let in no more than one goal", "Let in no more than %d goals"],
}
const _UNITS: Dictionary[Kind, Array] = {
	Kind.SCORE: ["point", "points"],
	Kind.ASSISTS: ["score set up", "scores set up"],
	Kind.WIN_BALL: ["ball won", "balls won"],
	Kind.CATCHES: ["high ball won", "high balls won"],
	Kind.PASSES: ["pass found a team-mate", "passes found a team-mate"],
	Kind.SAVES: ["save", "saves"],
	Kind.KICKOUTS: ["kickout kept", "kickouts kept"],
	Kind.HAND: ["score", "scores"],
	Kind.CUT_OUT: ["pass cut out", "passes cut out"],
	Kind.LET_IN: ["goal let in", "goals let in"],
}
## What counts, where the words above don't say.
const _HELP: Dictionary[Kind, String] = {
	Kind.WIN_BALL: "Tackles, blocks, passes cut out and high balls won all count.",
	Kind.CATCHES: "Catches and punches both count.",
	Kind.PASSES: "Hand passes and kick passes both count.",
	Kind.HAND: "A point and a goal count the same here.",
	Kind.CUT_OUT: "Blocked shots count too.",
	Kind.KICKOUTS: "It counts when one of your own team gets the ball first.",
}

const _TRUST_MET: Array[float] = [1.5, 3.5, 7.0]
const _TRUST_MISSED: Array[float] = [-3.0, -1.5, -3.0]
const _FORM_MET: Array[int] = [1, 3, 5]
const _POTENTIAL_MET: Array[float] = [0.0, 0.08, 0.2]
## Minutes on the pitch before a miss is held against anyone.
const _FAIR_CHANCE := 40


## What the manager asks for this week, or NONE without a match to play in.
static func kind(career: Career) -> Kind:
	var row := _row(career)
	return row[0] if not row.is_empty() else Kind.NONE


## How much of it `level` is.
static func amount(career: Career, level: Level) -> int:
	return _row(career)[1][level]


## Write what the person whose player has a seat at the match is to do on that seat.
static func fill_in(career: Career, slot: MatchPlayerSlot) -> void:
	var p := TransferRules.player_by_id(career, slot.player_id)
	if Managers.owner_of(career, p) == null:
		return
	Managers.as_owner_of(career, p, func() -> void:
		slot.target = kind(career)
		if slot.target != Kind.NONE:
			slot.target_amount = amount(career, career.player_life.aim))


static func text(what: Kind, how_much: int) -> String:
	return _TEXTS[what][0] if how_much == 1 else _TEXTS[what][1] % how_much


## What counts towards it, or "" if that is plain.
static func help(what: Kind) -> String:
	return _HELP.get(what, "")


## How much of it somebody has done so far.
static func done(what: Kind, stats: PlayerMatchStats) -> int:
	match what:
		Kind.SCORE:    return stats.goals * 3 + stats.points
		Kind.ASSISTS:  return stats.assists
		Kind.WIN_BALL: return stats.tackles + stats.interceptions + stats.catches
		Kind.CATCHES:  return stats.catches
		Kind.PASSES:   return stats.passes_completed
		Kind.SAVES:    return stats.saves
		Kind.KICKOUTS: return stats.kickouts_kept
		Kind.LET_IN:   return stats.conceded
		Kind.HAND:     return stats.scores() + stats.assists
		Kind.CUT_OUT:  return stats.interceptions
	return 0


## Whether `did` is what was wanted. LET_IN is the one to stay under, so it is only sure at the end.
static func is_met(what: Kind, wanted: int, did: int) -> bool:
	return did <= wanted if what == Kind.LET_IN else did >= wanted


## How it is going during a match.
static func progress(what: Kind, wanted: int, did: int) -> String:
	if what == Kind.LET_IN and did > wanted:
		return "missed, %d let in" % did
	return "done!" if is_won(what, wanted, did) else "%d so far" % did


## Whether it is met already, whatever happens in the rest of the match.
static func is_won(what: Kind, wanted: int, did: int) -> bool:
	return what != Kind.LET_IN and is_met(what, wanted, did)


## After the match: what the manager makes of it. Returns a line about it, or "".
static func judge(career: Career, stats: PlayerMatchStats, rng: RandomNumberGenerator) -> String:
	var what := kind(career)
	if what == Kind.NONE or stats == null:
		return ""
	# An instant result has only scores, so nothing else can be held for or against anyone.
	if what not in [Kind.SCORE, Kind.LET_IN] and stats.passes == 0:
		return ""
	var p := career.controlled_player
	var life := career.player_life
	var level := life.aim
	var wanted := amount(career, level)
	var did := done(what, stats)
	if what == Kind.LET_IN and stats.minutes < _FAIR_CHANCE:
		return ""
	if is_met(what, wanted, did):
		life.targets_met += 1
		p.trust = clampi(p.trust + PlayerLife.roll(ClubManagers.for_target(career, level, _TRUST_MET[level]), rng), 0, 100)
		p.form = mini(p.form + _FORM_MET[level], 100)
		if p.age < PlayerLife.LAST_LEARNS:
			p.potential = mini(p.potential + PlayerLife.roll(_POTENTIAL_MET[level], rng), PlayerLife.TOP)
		return "Target met: %d %s." % [did, _UNITS[what][int(did != 1)]]
	if stats.minutes < _FAIR_CHANCE:
		return ""
	p.trust = clampi(p.trust + PlayerLife.roll(ClubManagers.for_target(career, level, _TRUST_MISSED[level]), rng), 0, 100)
	return "Target missed: %d %s." % [did, _UNITS[what][int(did != 1)]] if what == Kind.LET_IN \
			else "Target missed: %d of %d %s." % [did, wanted, _UNITS[what][int(wanted != 1)]]


static func _row(career: Career) -> Array:
	var p := career.controlled_player
	if p == null or not SquadLife.is_available(p) or not _ASKS.has(p.position) or not PlayerLife.is_in_squad(career) \
			or LeagueRules.club_fixture(career, SeriesRules.team_of(career), career.current_round) == null:
		return []
	var rows: Array = _ASKS[p.position]
	# In turn from a start of their own, so that the same one doesn't come up week after week.
	return rows[posmod(PlayerLife.seed_for_season(career, "target") + career.current_round, rows.size())]
