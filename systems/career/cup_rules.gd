class_name CupRules
extends RefCounted
## CupRules — the World Club Cup, which follows the league season in a professional career:
## eight clubs and three knockout weeks. Pure functions over a Career.
##
## The champions of every top league qualify, seeded by their league records, and then the
## runners-up of the first leagues in the list. The better seed is at home, and goes through
## if it ends level. Cup fixtures belong to no league, so their division is 0.

const CUP_NAME := "World Club Cup"
const ROUND_NAMES: Array[String] = ["Quarter-final", "Semi-final", "Final"]
const CLUBS := 8
## Seeds that meet in the quarter-finals. Winners of the first two meet, and of the last two.
const _DRAW: Array[Array] = [[0, 7], [3, 4], [1, 6], [2, 5]]


static func rounds(career: Career) -> int:
	return ROUND_NAMES.size() if career.world == Career.PRO else 0


## The eight clubs, best seed first. Only settled once the leagues are finished.
static func seeds(career: Career) -> Array[ClubData]:
	var champions: Array[LeagueRow] = []
	var runners_up: Array[LeagueRow] = []
	for number in range(1, career.leagues.size() + 1):
		if LeagueRules.league(career, number).tier == 1:
			var rows := LeagueRules.table(career, number)
			champions.append(rows[0])
			runners_up.append(rows[1])
	champions.sort_custom(LeagueRules.ranks_above)
	runners_up.resize(CLUBS - champions.size())
	runners_up.sort_custom(LeagueRules.ranks_above)
	var out: Array[ClubData] = []
	for row: LeagueRow in champions + runners_up:
		out.append(row.club)
	return out


## The matches of a cup round (0 = quarter-finals), as pairs with the better seed first.
static func pairs(career: Career, cup_round: int) -> Array[Array]:
	var seeded := seeds(career)
	var out: Array[Array] = []
	if cup_round == 0:
		for pair in _DRAW:
			out.append([seeded[pair[0]], seeded[pair[1]]])
		return out
	var last := fixtures(career, cup_round - 1)
	for i in range(0, last.size(), 2):
		var pair := [LeagueRules.winner(last[i]), LeagueRules.winner(last[i + 1])]
		pair.sort_custom(func(a: ClubData, b: ClubData) -> bool:
			return seeded.find(a) < seeded.find(b))
		out.append(pair)
	return out


static func fixtures(career: Career, cup_round: int) -> Array[FixtureData]:
	return LeagueRules.round_fixtures(career, LeagueRules.league_rounds(career) + 1 + cup_round, 0)


## The club that won the cup, or null if it hasn't been.
static func winner(career: Career) -> ClubData:
	var final := fixtures(career, ROUND_NAMES.size() - 1)
	return LeagueRules.winner(final[0]) if not final.is_empty() else null
