class_name PlayerStory
extends RefCounted
## PlayerStory — what the person's own player can look back on in a Player Career: first times, round
## numbers, medals, and their best matches. It keeps CareerMoments and MatchMemorys on PlayerLifeData.

enum Best { RATING, SCORED, WIN }
const BESTS: Array[String] = ["Best rating", "Most scored in a match", "Biggest win"]

const _FAME := 1
const _MORALE := 4
## What is counted, the numbers worth stopping for, and what to call the first and the rest.
enum Count { MATCHES, GOALS, SCORED, CLEAN_SHEETS, SAVES, CAPS }
const _MILESTONES: Dictionary[Count, Array] = {
	Count.MATCHES: [[1, 50, 100, 150, 200, 250, 300, 350, 400], "First match", "%d matches",
			"Your name was on the team sheet, and you got on. That can never be taken back."],
	Count.GOALS: [[1, 10, 25, 50, 75, 100], "First goal", "%d goals",
			"You will be able to describe it to anybody who asks, and to some who don't."],
	Count.SCORED: [[100, 250, 500, 750, 1000, 1500], "", "%d points in all", ""],
	Count.CLEAN_SHEETS: [[1, 10, 25, 50, 75, 100], "First clean sheet", "%d clean sheets",
			"A whole match, and nothing past you but points."],
	Count.SAVES: [[50, 100, 250, 500, 750], "", "%d saves", ""],
	Count.CAPS: [[1, 10, 25, 50], "First cap", "%d caps",
			"You stood for the anthem with the best there are, and then you played with them."],
}
const _KEEPERS: Array[Count] = [Count.CLEAN_SHEETS, Count.SAVES]


static func remember(career: Career, title: String, text: String) -> void:
	var m := CareerMoment.new()
	m.season = career.season
	m.week = career.current_round
	m.title = title
	m.text = text
	career.player_life.moments.append(m)


static func has(career: Career, title: String) -> bool:
	return career.player_life.moments.any(func(m: CareerMoment) -> bool: return m.title == title)


## This week's match, or null `stats` without one.
static func after_week(career: Career, stats: PlayerMatchStats) -> void:
	if stats == null:
		return
	_milestones(career, stats)
	_bests(career, stats)


# ── First times and round numbers ──────────────────────────────────────────────

## How many of something they have, over the whole career.
static func count(career: Career, what: Count) -> int:
	if what == Count.CAPS:
		return PlayerLife.caps(career)
	var totals := PlayerLife.totals(career)
	match what:
		Count.MATCHES: return totals.appearances
		Count.GOALS: return totals.goals
		Count.SCORED: return totals.scored()
		Count.CLEAN_SHEETS: return totals.clean_sheets
		Count.SAVES: return totals.saves
	return 0


## What this match added to it.
static func _added(career: Career, what: Count, stats: PlayerMatchStats) -> int:
	match what:
		Count.MATCHES: return 1
		Count.GOALS: return stats.goals
		Count.SCORED: return stats.goals * 3 + stats.points
		Count.CLEAN_SHEETS: return int(stats.role == "GK" and stats.conceded == 0 \
				and stats.minutes >= MatchRatings.FULL_MATCH)
		Count.SAVES: return stats.saves
		Count.CAPS: return int(SeriesRules.team_of(career) != career.managed_club)
	return 0


static func _counts_for(career: Career) -> Array[Count]:
	var is_keeper := career.controlled_player.position == "GK"
	var out: Array[Count] = []
	for what: Count in _MILESTONES:
		if what in [Count.MATCHES, Count.CAPS] or (what in _KEEPERS) == is_keeper:
			out.append(what)
	return out


static func _milestones(career: Career, stats: PlayerMatchStats) -> void:
	var p := career.controlled_player
	var titles: Array[String] = []
	var lines: Array[String] = []
	for what in _counts_for(career):
		var now := count(career, what)
		var before := now - _added(career, what, stats)
		var row := _MILESTONES[what]
		for number: int in row[0]:
			if before >= number or now < number:
				continue
			titles.append(row[1] if number == 1 else row[2] % number)
			lines.append(row[3] if number == 1 else "%d of them now. %s" % [now, _kind_words(career, titles.back())])
			remember(career, titles.back(), against(career))
	if titles.is_empty():
		return
	p.morale = mini(p.morale + _MORALE, 100)
	career.player_life.fame = mini(career.player_life.fame + _FAME * titles.size(), 100)
	Inbox.post(career, Inbox.NEWS, ", ".join(titles), "\n\n".join(lines), People.SUPPORTER)


static func _kind_words(career: Career, title: String) -> String:
	var words: Array[String] = ["The supporters sang about it all the way home.", "Somebody's grandfather says he saw every one.",
			"There was a cake. It didn't last.", "Here's to as many again."]
	return words[posmod(hash([career.career_seed, title]), words.size())]


## The next round number of each kind, as ["150 matches", have, wanted], the nearest to done first.
static func ahead(career: Career) -> Array[Array]:
	var out: Array[Array] = []
	for what in _counts_for(career):
		var now := count(career, what)
		var row := _MILESTONES[what]
		for number: int in row[0]:
			if now < number:
				out.append([row[1] if number == 1 else row[2] % number, now, number])
				break
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[1]) / a[2] > float(b[1]) / b[2])
	return out


## "2-14 to 1-10 against Port Eskin", this week's match.
static func against(career: Career) -> String:
	var team := SeriesRules.team_of(career)
	var f := LeagueRules.club_fixture(career, team, career.current_round)
	return "For %s against %s." % [team.club_name, (f.away if f.home == team else f.home).club_name] if f != null else ""


# ── Their best matches ─────────────────────────────────────────────────────────

static func _bests(career: Career, stats: PlayerMatchStats) -> void:
	var team := SeriesRules.team_of(career)
	var f := LeagueRules.club_fixture(career, team, career.current_round)
	if f == null:
		return
	var bests := career.player_life.bests
	while bests.size() < BESTS.size():
		bests.append(MatchMemory.new())
	var lead := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	var worth: Array[int] = [roundi(stats.rating * 10.0), stats.goals * 3 + stats.points, lead if f.home == team else -lead]
	for i in BESTS.size():
		if worth[i] <= bests[i].margin:
			continue
		var memory := MatchMemory.new()
		memory.season = career.season
		memory.club_name = team.club_name
		memory.rival_name = (f.away if f.home == team else f.home).club_name
		memory.score = CareerHistory.score_for(f, team)
		memory.margin = worth[i]
		memory.competition = f.competition
		bests[i] = memory


## What it is the most of: "8.4", "2-03 (9 points)" would need more, so "9 points", or "by 14".
static func best_text(which: Best, memory: MatchMemory) -> String:
	match which:
		Best.RATING: return "%.1f" % (memory.margin / 10.0)
		Best.SCORED: return "1 point" if memory.margin == 1 else "%d points" % memory.margin
	return "by %d" % memory.margin
