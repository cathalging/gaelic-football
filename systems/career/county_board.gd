class_name CountyBoard
extends RefCounted
## CountyBoard — what a county's board asks of its manager in the league and the championship, and
## what it makes of the results. The county career's counterpart of the board in Finance. JobRules
## decides what happens when a board has seen enough.
##
## A county's ClubData.reputation starts as its strength and follows how good its team is.

## How far a county gets in a championship, worst to best.
enum Reached { NOWHERE, WON_ONE, TAILTEANN_LAST_EIGHT, TAILTEANN_LAST_FOUR, TAILTEANN_FINAL,
		TAILTEANN_WON, SERIES, SERIES_WON_ONE, LAST_EIGHT, LAST_FOUR, FINAL, WON }

const _AIMS := {
	Reached.WON_ONE: "win a match in the championship",
	Reached.TAILTEANN_LAST_EIGHT: "reach the Tailteann Cup quarter-finals",
	Reached.TAILTEANN_LAST_FOUR: "reach the Tailteann Cup semi-finals",
	Reached.TAILTEANN_FINAL: "reach the Tailteann Cup final",
	Reached.SERIES: "qualify for the All-Ireland series",
	Reached.SERIES_WON_ONE: "win a match in the All-Ireland series",
	Reached.LAST_EIGHT: "reach the All-Ireland quarter-finals",
	Reached.LAST_FOUR: "reach the All-Ireland semi-finals",
	Reached.FINAL: "reach the All-Ireland final",
}
const _RESULTS: Array[String] = ["no championship win", "won a Tailteann Cup match",
		"Tailteann Cup quarter-finals", "Tailteann Cup semi-finals", "Tailteann Cup final",
		"won the Tailteann Cup", "in the All-Ireland series", "won an All-Ireland series match",
		"All-Ireland quarter-finals", "All-Ireland semi-finals", "All-Ireland final",
		"All-Ireland champions"]
## The championship target for counties down to each place in the order of reputation.
const _TARGETS: Array[Array] = [[2, Reached.FINAL], [4, Reached.LAST_FOUR], [8, Reached.LAST_EIGHT],
		[12, Reached.SERIES_WON_ONE], [16, Reached.SERIES], [18, Reached.TAILTEANN_FINAL],
		[20, Reached.TAILTEANN_LAST_FOUR], [24, Reached.TAILTEANN_LAST_EIGHT], [32, Reached.WON_ONE]]

# ── What moves confidence (0–100) ──────────────────────────────────────────────
const _PER_MATCH := 2
## Losing to a county this much bigger is half expected.
const _MUCH_BIGGER := 5
const _PER_PLACE := 3        ## in the league, above or below the target
const _PER_STAGE := 6        ## in the championship
const _MOST_FOR_STAGES := 24
const _LEAGUE_TITLE := 8
const _PROVINCIAL_TITLE := 12
const _ALL_IRELAND := 25


# ── Seasons ────────────────────────────────────────────────────────────────────

## Give every county a board, for a new career or one from before there were boards.
static func set_up(career: Career) -> void:
	for club in career.clubs:
		club.reputation = club.strength
		club.board_confidence = Finance.START_CONFIDENCE
	start_season(career)


## Set every county's targets. Call once the counties are in their new divisions.
static func start_season(career: Career) -> void:
	var by_size: Array[ClubData] = career.clubs.duplicate()
	by_size.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	var placed := {}   # division → counties so far
	for i in by_size.size():
		var club := by_size[i]
		var place: int = placed.get(club.division, 0)
		placed[club.division] = place + 1
		club.aim_position = Finance.league_aim(place, LeagueRules.clubs_in(career, club.division).size())
		for target in _TARGETS:
			if i < target[0]:
				club.aim_championship = target[1]
				break
	for m in career.managers:
		Inbox.tell(career, m.club, "What the board wants in %d" % career.season,
				"In %s, the board asks you to %s. In the championship, it asks you to %s." % [
				LeagueRules.league_of(career, m.club).league_name, league_aim_text(m.club),
				championship_aim_text(m.club)], People.CHAIR)


## A week's results. Every county's board watches, as the manager may move to any of them.
static func after_week(career: Career) -> void:
	for f in career.fixtures:
		if f.round_number != career.current_round:
			continue
		for side in 2:
			var club: ClubData = [f.home, f.away][side]
			var other: ClubData = [f.away, f.home][side]
			var change := LeagueRules.outcome(f, club) * _PER_MATCH
			if change < 0 and other.reputation > club.reputation + _MUCH_BIGGER:
				change = -1
			club.board_confidence = clampi(club.board_confidence + change, 0, 100)


## The verdict on a finished season. Call before counties move between divisions.
static func end_season(career: Career) -> void:
	for club in career.clubs:
		var position := LeagueRules.position_of(career, club)
		var change := (club.aim_position - position) * _PER_PLACE
		if LeagueRules.champion(career, club.division) == club:
			change += _LEAGUE_TITLE
		var stages := reached(career, club) - club.aim_championship
		change += clampi(stages * _PER_STAGE, -_MOST_FOR_STAGES, _MOST_FOR_STAGES)
		if ChampionshipRules.winner(career, CountyWorld.province_of(club)) == club:
			change += _PROVINCIAL_TITLE
		if ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND) == club:
			change += _ALL_IRELAND
		club.board_confidence = clampi(roundi(lerpf(club.board_confidence, Finance.START_CONFIDENCE, 0.4))
				+ change, 0, 100)
		club.reputation = clampi(club.reputation + clampi(roundi(
				(SquadRules.team_rating(club) - club.reputation) * 0.25), -2, 2), 20, 95)


# ── The championship ───────────────────────────────────────────────────────────

## How far a county has got this year. One of Reached.
static func reached(career: Career, club: ClubData) -> int:
	var best: int = Reached.NOWHERE
	for f in LeagueRules.club_fixtures(career, club):
		var is_series := f.cup == ChampionshipRules.ALL_IRELAND
		if not is_series and f.cup != ChampionshipRules.TAILTEANN:
			continue
		var stage: int = Reached.SERIES if is_series else Reached.NOWHERE
		var won := LeagueRules.winner(f) == club
		var to_final := ChampionshipRules.week_of(career, ChampionshipRules.FINAL) - f.round_number
		to_final = maxi(to_final, 0)   # a replay of the final
		if to_final <= 2:   # a quarter-final or later
			stage += 4 - to_final + int(won)
		elif won:
			stage += 1
		best = maxi(best, stage)
	return best


## "reach the All-Ireland final", for the middle of a sentence.
static func championship_aim_text(club: ClubData) -> String:
	return aim_words(club.aim_championship)


## The same for any target, a Reached.
static func aim_words(stage: int) -> String:
	return _AIMS.get(stage, "do its best")


## The next target down from one, or the same if it is the lowest.
static func easier_aim(stage: int) -> int:
	for lower in range(stage - 1, Reached.NOWHERE, -1):
		if _AIMS.has(lower):
			return lower
	return stage


## Both targets, for the middle of a sentence.
static func aim_text(club: ClubData) -> String:
	return "%s and %s" % [league_aim_text(club), championship_aim_text(club)]


## "win the league", or "finish 3rd or better in the league".
static func league_aim_text(club: ClubData) -> String:
	return Finance.aim_text(club).to_lower() + (" in the league" if club.aim_position > 1 else "")


static func reached_text(stage: int) -> String:
	return _RESULTS[stage]
