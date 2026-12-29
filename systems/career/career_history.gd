class_name CareerHistory
extends RefCounted
## CareerHistory — what a manager can look back on: each season they had, the matches they won't forget, and
## the players who did the most for them. It only remembers, and changes nothing.

## Players kept for each manager, so that saves don't grow for ever.
const _SERVANTS_KEPT := 40

enum Record { WIN, DEFEAT, SCORE }

const RECORDS: Array[String] = ["Biggest win", "Heaviest defeat", "Highest score"]


# ── Matches ────────────────────────────────────────────────────────────────────

## Remember this week's match of the manager whose turn it is, if it beats what came before.
static func after_week(career: Career) -> void:
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	if f == null or not f.played:
		return
	var is_home := f.home == club
	var ours := LeagueRules.home_total(f) if is_home else LeagueRules.away_total(f)
	var theirs := LeagueRules.away_total(f) if is_home else LeagueRules.home_total(f)
	var records := career.managers[career.seat].records
	while records.size() < RECORDS.size():
		records.append(MatchMemory.new())
	var worth: Array[int] = [ours - theirs, theirs - ours, ours]
	for i in RECORDS.size():
		if worth[i] <= records[i].margin:
			continue
		var memory := MatchMemory.new()
		memory.season = career.season
		memory.club_name = club.club_name
		memory.rival_name = Press.other_side(f, club).club_name
		memory.score = score_for(f, club)
		memory.margin = worth[i]
		memory.competition = f.competition
		records[i] = memory


## The score of a match with one of the teams first, whether or not it was at home.
static func score_for(f: FixtureData, club: ClubData) -> String:
	var score := LeagueRules.score_text(f)
	var parts := score.split(" ", false)
	return "%s %s %s" % [parts[2], parts[1], parts[0]] if f.away == club and parts.size() == 3 else score


# ── Seasons ────────────────────────────────────────────────────────────────────

## The season so far, or as it ended, for the manager whose turn it is.
static func this_season(career: Career) -> ManagerSeason:
	var club := CountyClubs.own_county(career)
	var out := ManagerSeason.new()
	out.season = career.season
	out.club_name = club.club_name
	out.league_name = LeagueRules.league_of(career, club).league_name
	out.position = LeagueRules.position_of(career, club)
	out.tipped = career.managers[career.seat].tipped
	for f in LeagueRules.club_fixtures(career, club):
		if f.played:
			var outcome := LeagueRules.outcome(f, club)
			out.won += int(outcome > 0)
			out.drawn += int(outcome == 0)
			out.lost += int(outcome < 0)
	if club.is_county:
		if LeagueRules.is_season_over(career) or career.current_round > LeagueRules.main_season_end(career):
			out.cup_run = CountyBoard.reached_text(CountyBoard.reached(career, club))
	elif CupRules.winner(career) == club:
		out.cup_run = "Won the World Club Cup"
	elif career.fixtures.any(func(f: FixtureData) -> bool:
			return f.division == 0 and club in [f.home, f.away]):
		out.cup_run = "In the World Club Cup"
	var scorers := SeasonStats.top_scorers([club] as Array[ClubData], career.season, 1)
	if not scorers.is_empty():
		out.top_scorer = "%s %d-%02d" % [scorers[0][0].display_name, scorers[0][1].goals, scorers[0][1].points]
	var rated := SeasonStats.top_rated([club] as Array[ClubData], career.season, 1)
	if not rated.is_empty():
		out.best_player = rated[0][0].display_name
	return out


## Put a finished season away, for the manager whose turn it is. Call before anything changes for the next.
static func file_season(career: Career) -> void:
	var manager := career.managers[career.seat]
	manager.seasons.append(this_season(career))
	manager.servants = servants(career)
	manager.servants.sort_custom(func(a: Servant, b: Servant) -> bool:
		var x := a.scored() + a.appearances * 3
		var y := b.scored() + b.appearances * 3
		return x > y if x != y else a.player_id < b.player_id)
	manager.servants = manager.servants.slice(0, _SERVANTS_KEPT)


## What everybody has done for the manager whose turn it is, this season included.
static func servants(career: Career) -> Array[Servant]:
	var out: Array[Servant] = []
	var by_id := {}
	for old in career.managers[career.seat].servants:
		var copy := old.duplicate() as Servant
		out.append(copy)
		by_id[copy.player_id] = copy
	var club := CountyClubs.own_county(career)
	for p in club.squad:
		var total := SeasonStats.of(p, career.season, club)
		if total == null:
			continue
		if not by_id.has(p.id):
			by_id[p.id] = Servant.new()
			by_id[p.id].player_id = p.id
			by_id[p.id].player_name = p.display_name
			out.append(by_id[p.id])
		var servant: Servant = by_id[p.id]
		servant.appearances += total.appearances
		servant.goals += total.goals
		servant.points += total.points
	return out
