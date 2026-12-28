class_name ChampionshipBracket
extends RefCounted
## ChampionshipBracket — one competition of a county championship laid out as a bracket: its rounds from
## first to last, each with its matches in an order that puts those that lead to the same match beside
## each other. Worked out from the fixtures whenever it is shown.


## One column of the bracket.
class Round:
	var title := ""
	## The matches drawn so far, without replays.
	var matches: Array[FixtureData] = []
	## How many matches there will be.
	var size := 0
	## Match → its replay.
	var replays: Dictionary[FixtureData, FixtureData] = {}
	## The winners of these matches meet, or join others, in the next column.
	var leads_on := false


## The rounds of a province, the All-Ireland series or the Tailteann Cup.
static func rounds(career: Career, cup: String) -> Array[Round]:
	var out: Array[Round] = _province_rounds(cup) if CountyWorld.PROVINCES.has(cup) else _series_rounds()
	var is_province := CountyWorld.PROVINCES.has(cup)
	var last := ChampionshipRules.PROVINCIAL_FINAL if is_province else ChampionshipRules.FINAL
	for f in career.fixtures:
		if f.cup != cup:
			continue
		var number := mini(ChampionshipRules.round_at(career, f.round_number), last)
		var column := out[number - (last + 1 - out.size())]
		if f.is_replay:
			for first in column.matches:
				if first.home in [f.home, f.away]:
					column.replays[first] = f
		else:
			column.matches.append(f)
	for i in range(out.size() - 2, -1, -1):
		_order(out, i)
	return out


## A province's first round is left out if it has none, as in Connacht and Munster.
static func _province_rounds(province: String) -> Array[Round]:
	const TITLES: Array[String] = ["First round", "Quarter-finals", "Semi-finals", "Final"]
	var out: Array[Round] = []
	var left: int = CountyWorld.PROVINCES[province].size()
	for i in TITLES.size():
		var after := mini(left, ChampionshipRules.LEFT_AFTER[i])
		if after < left:
			out.append(_round(TITLES[i], left - after, true))
		left = after
	return out


## In the first two rounds nobody is out yet, so it is only a bracket from round 3.
static func _series_rounds() -> Array[Round]:
	return [_round("Round 1", 8, false), _round("Round 2", 8, false), _round("Round 3", 4, true),
			_round("Quarter-finals", 4, true), _round("Semi-finals", 2, true), _round("Final", 1, false)]


static func _round(title: String, size: int, leads_on: bool) -> Round:
	var out := Round.new()
	out.title = title
	out.size = size
	out.leads_on = leads_on
	return out


## The place in a column of the match that the winner of `f` played in next, or -1.
static func next_place(f: FixtureData, column: Round) -> int:
	var winner := LeagueRules.winner(f)
	if winner == null and column.matches.size() > 0:   # a replay decided it, which the draw shows
		winner = f.home if _place_of(f.home, column) != -1 else f.away
	return _place_of(winner, column)


static func _place_of(club: ClubData, column: Round) -> int:
	for i in column.matches.size():
		if club in [column.matches[i].home, column.matches[i].away]:
			return i
	return -1


## Put the matches of a column in the order of the ones their winners went on to.
static func _order(columns: Array[Round], at: int) -> void:
	var place := {}
	for f in columns[at].matches:
		place[f] = columns[at].matches.find(f) + 1000.0
		for later in range(at + 1, columns.size()):
			var next := next_place(f, columns[later])
			if next != -1:   # those who skip a round go by the share of the way down
				place[f] = (next + 0.5) / columns[later].size
				break
		if f.competition.ends_with("A"):
			place[f] -= 5000.0   # the unbeaten first
	columns[at].matches.sort_custom(func(a: FixtureData, b: FixtureData) -> bool:
		return place[a] < place[b])
