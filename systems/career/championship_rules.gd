class_name ChampionshipRules
extends RefCounted
## ChampionshipRules — the summer of a county career, laid out like the real championship of
## 2026 and 2027: four knockout provincial championships, then the All-Ireland series for the
## sixteen best and the Tailteann Cup for the rest, where a county can lose once and still win.
## Pure functions over a Career.
##
## Every round is one week, and the matches of a round are drawn when the one before is done.
## The higher-ranked county is at home, and goes through if it ends level. Fixtures belong to no
## league (division 0), and FixtureData.cup says which competition they are in.
##
## Left out of the real thing: New York, neutral venues, replays, and the weekends when only
## some counties play.

const ALL_IRELAND := "All-Ireland"
const TAILTEANN := "Tailteann Cup"
## Rounds in order. The first four are the provinces', the rest are both competitions'.
const ROUND_NAMES: Array[String] = ["Provincial first round", "Provincial quarter-finals",
		"Provincial semi-finals", "Provincial finals", "Championship round 1", "Championship round 2",
		"Championship round 3", "All-Ireland quarter-finals", "All-Ireland semi-finals", "All-Ireland finals"]
const PROVINCIAL_FINAL := 3
const FINAL := 9
const _MATCH_NAMES: Array[String] = ["first round", "quarter-final", "semi-final", "final",
		"round 1", "round 2", "round 3", "quarter-final", "semi-final", "final"]
## Counties left in a province after each of its rounds.
const _LEFT_AFTER: Array[int] = [8, 4, 2, 1]
const ALL_IRELAND_COUNTIES := 16
## Draws tried in search of one without a repeat of an earlier match.
const _DRAWS := 40


static func rounds(career: Career) -> int:
	return ROUND_NAMES.size() if career.world == Career.COUNTY else 0


## The week a championship round is played in. The league finals come between.
static func week_of(career: Career, cup_round: int) -> int:
	return LeagueRules.league_rounds(career) + 2 + cup_round


# ── Who plays ──────────────────────────────────────────────────────────────────

## Every county from best to worst by this year's league: by the division it will be in next year,
## then the one it was in, then its place. A final's winner is above the loser.
static func ranking(career: Career) -> Array[ClubData]:
	var next := LeagueRules.next_divisions(career)
	var out: Array[ClubData] = []
	var by_division: Array[ClubData] = []
	for number in range(1, career.leagues.size() + 1):
		var clubs: Array[ClubData] = []
		for row in LeagueRules.table(career, number):
			clubs.append(row.club)
		if LeagueRules.champion(career, number) == clubs[1]:
			clubs[1] = clubs[0]
			clubs[0] = LeagueRules.champion(career, number)
		by_division.append_array(clubs)
	for number in range(1, career.leagues.size() + 1):
		for club in by_division:
			if next[club] == number:
				out.append(club)
	return out


## Counties still in a province's championship, best ranked first.
static func left_in_province(career: Career, province: String, ranked: Array[ClubData]) -> Array[ClubData]:
	var out: Array[ClubData] = ranked.filter(func(c: ClubData) -> bool:
		return CountyWorld.province_of(c) == province)
	for f in career.fixtures:
		if f.cup == province and f.played:
			out.erase(loser(f))
	return out


## The sixteen in the All-Ireland series, best ranked first: the provincial finalists, last
## year's Tailteann Cup winners, and the best of the rest. Settled once the provinces are.
static func qualifiers(career: Career, ranked: Array[ClubData]) -> Array[ClubData]:
	var chosen := finalists(career)
	var holders := career.history[-1].second_cup_winner if not career.history.is_empty() else null
	if holders != null and holders not in chosen:
		chosen.append(holders)
	for club in ranked:
		if chosen.size() < ALL_IRELAND_COUNTIES and club not in chosen:
			chosen.append(club)
	return ranked.filter(func(c: ClubData) -> bool: return c in chosen)


## The eight who play in the provincial finals.
static func finalists(career: Career) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for f in _round_fixtures(career, PROVINCIAL_FINAL):
		out.append_array([f.home, f.away])
	return out


# ── Results ────────────────────────────────────────────────────────────────────

## The matches of a round, in one competition or, with "", in all.
static func _round_fixtures(career: Career, cup_round: int, cup: String = "") -> Array[FixtureData]:
	return LeagueRules.round_fixtures(career, week_of(career, cup_round), 0).filter(
			func(f: FixtureData) -> bool: return cup == "" or f.cup == cup)


static func loser(f: FixtureData) -> ClubData:
	return f.away if LeagueRules.winner(f) == f.home else f.home


## Who won a province, the All-Ireland or the Tailteann Cup this season, or null.
static func winner(career: Career, cup: String) -> ClubData:
	var last := FINAL if cup in [ALL_IRELAND, TAILTEANN] else PROVINCIAL_FINAL
	if rounds(career) == 0:
		return null
	var final := _round_fixtures(career, last, cup)
	return LeagueRules.winner(final[0]) if not final.is_empty() else null


## Whether a county has lost for good in the All-Ireland series or the Tailteann Cup: twice, or once
## from the quarter-finals on.
static func is_out(career: Career, club: ClubData) -> bool:
	var losses := 0
	for f in LeagueRules.club_fixtures(career, club):
		if f.cup in [ALL_IRELAND, TAILTEANN] and f.played and loser(f) == club:
			losses += 1 if f.round_number < week_of(career, FINAL - 2) else 2
	return losses >= 2


## The competition a county played in last, or "" before the championship.
static func cup_of(career: Career, club: ClubData) -> String:
	var fixtures := LeagueRules.club_fixtures(career, club)
	return fixtures[-1].cup if not fixtures.is_empty() else ""


# ── Draws ──────────────────────────────────────────────────────────────────────

## The matches of a round, as [home, away, competition, name of the match]. Call when the round
## before it is finished.
static func draw(career: Career, cup_round: int, rng: RandomNumberGenerator) -> Array[Array]:
	var ranked := ranking(career)
	var out: Array[Array] = []
	if cup_round <= PROVINCIAL_FINAL:
		for province: String in CountyWorld.PROVINCES:
			var left := left_in_province(career, province, ranked)
			# The lowest ranked play, and the rest wait for the next round.
			var matches := maxi(left.size() - _LEFT_AFTER[cup_round], 0)
			var players := left.slice(left.size() - matches * 2)
			_add(out, _pair_up(career, players, [], rng), province, cup_round, "", ranked)
		return out
	for cup: String in [ALL_IRELAND, TAILTEANN]:
		_draw_series(career, cup, cup_round, rng, ranked, out)
	return out


## A round of the All-Ireland series or the Tailteann Cup, which work the same way: the winners of
## round 2A rest while its losers get a second chance against the winners of round 2B.
static func _draw_series(career: Career, cup: String, cup_round: int, rng: RandomNumberGenerator,
		ranked: Array[ClubData], out: Array[Array]) -> void:
	var first := PROVINCIAL_FINAL + 1
	var before := _round_fixtures(career, cup_round - 1, cup)
	match cup_round - first:
		0:
			var best := qualifiers(career, ranked)
			var in_finals := finalists(career)
			if cup == TAILTEANN:
				var rest := ranked.filter(func(c: ClubData) -> bool: return c not in best)
				_add(out, _pair_up(career, rest, [], rng), cup, cup_round, "", ranked)
				return
			best = best.filter(func(c: ClubData) -> bool: return c not in in_finals)
			# A provincial finalist is at home, whatever the ranking.
			_add(out, _pair_up(career, in_finals, best, rng), cup, cup_round, "", [])
		1:
			_add(out, _pair_up(career, _winners(before), [], rng), cup, cup_round, "A", ranked)
			_add(out, _pair_up(career, _losers(before), [], rng), cup, cup_round, "B", ranked)
		2:
			_add(out, _pair_up(career, _losers(_upper_half(career, cup)),
					_winners(_lower_half(career, cup)), rng), cup, cup_round, "", ranked)
		3:
			_add(out, _pair_up(career, _winners(_upper_half(career, cup)), _winners(before), rng),
					cup, cup_round, "", ranked)
		_:
			_add(out, _pair_up(career, _winners(before), [], rng), cup, cup_round, "", ranked)


## Round 2A, between the winners of round 1.
static func _upper_half(career: Career, cup: String) -> Array[FixtureData]:
	var unbeaten := _winners(_round_fixtures(career, PROVINCIAL_FINAL + 1, cup))
	return _round_fixtures(career, PROVINCIAL_FINAL + 2, cup).filter(func(f: FixtureData) -> bool:
		return f.home in unbeaten)


## Round 2B, between the losers.
static func _lower_half(career: Career, cup: String) -> Array[FixtureData]:
	var upper := _upper_half(career, cup)
	return _round_fixtures(career, PROVINCIAL_FINAL + 2, cup).filter(func(f: FixtureData) -> bool:
		return f not in upper)


static func _winners(fixtures: Array[FixtureData]) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for f in fixtures:
		out.append(LeagueRules.winner(f))
	return out


static func _losers(fixtures: Array[FixtureData]) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for f in fixtures:
		out.append(loser(f))
	return out


## Draw counties against each other, or against `others` if there are any, with as few repeats of
## this championship's matches as can be.
static func _pair_up(career: Career, clubs: Array[ClubData], others: Array[ClubData],
		rng: RandomNumberGenerator) -> Array[Array]:
	var met := {}
	for f in career.fixtures:
		if f.cup != "":
			met[[f.home, f.away]] = true
			met[[f.away, f.home]] = true
	var best: Array[Array] = []
	var fewest := INF
	for _i in _DRAWS:
		var pot := _shuffled(others if not others.is_empty() else clubs, rng)
		var pairs: Array[Array] = []
		var repeats := 0
		for i in clubs.size() if not others.is_empty() else clubs.size() / 2:
			pairs.append([clubs[i], pot[i]] if not others.is_empty() else [pot[i * 2], pot[i * 2 + 1]])
			repeats += int(met.has(pairs[-1]))
		if repeats < fewest:
			best = pairs
			fewest = repeats
		if repeats == 0:
			break
	return best


static func _shuffled(clubs: Array[ClubData], rng: RandomNumberGenerator) -> Array[ClubData]:
	var out: Array[ClubData] = clubs.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := out[i]
		out[i] = out[j]
		out[j] = swapped
	return out


## Add pairs to a round's matches. The better of each pair in `ranked` is at home, or the first
## of it if that is empty.
static func _add(out: Array[Array], pairs: Array[Array], cup: String, cup_round: int,
		half: String, ranked: Array[ClubData]) -> void:
	for pair in pairs:
		if not ranked.is_empty() and ranked.find(pair[1]) < ranked.find(pair[0]):
			pair.reverse()
		out.append([pair[0], pair[1], cup, "%s %s%s" % [cup, _MATCH_NAMES[cup_round], half]])
