class_name CountyWorld
extends RefCounted
## CountyWorld — the 32 counties and their four league divisions and provinces, for a county career.

const TEAMS_PER_DIVISION := 8
const DIVISIONS := 4
## Name, short name, strength. Eight to a division, top division first: the real line-up of
## the 2027 National League, going by the 2026 final tables.
const COUNTIES: Array[Array] = [
	["Kerry", "KER", 78], ["Donegal", "DON", 77], ["Mayo", "MAY", 73], ["Galway", "GAL", 72],
	["Armagh", "ARM", 71], ["Roscommon", "ROS", 67], ["Cork", "COR", 66], ["Meath", "MEA", 66],
	["Dublin", "DUB", 70], ["Tyrone", "TYR", 67], ["Derry", "DER", 65], ["Monaghan", "MON", 63],
	["Louth", "LOU", 62], ["Down", "DOW", 58], ["Cavan", "CAV", 56], ["Wexford", "WEX", 52],
	["Kildare", "KID", 59], ["Westmeath", "WES", 56], ["Offaly", "OFF", 53], ["Laois", "LAO", 50],
	["Clare", "CLA", 50], ["Sligo", "SLI", 48], ["Longford", "LON", 46], ["Carlow", "CAR", 44],
	["Fermanagh", "FER", 47], ["Limerick", "LIM", 45], ["Antrim", "ANT", 45],
	["Wicklow", "WIC", 43], ["Tipperary", "TIP", 41], ["Leitrim", "LEI", 38],
	["London", "LDN", 37], ["Waterford", "WAT", 34],
]

const PROVINCES := {
	"Connacht": ["Galway", "Leitrim", "London", "Mayo", "Roscommon", "Sligo"],
	"Leinster": ["Carlow", "Dublin", "Kildare", "Laois", "Longford", "Louth", "Meath", "Offaly",
			"Westmeath", "Wexford", "Wicklow"],
	"Munster": ["Clare", "Cork", "Kerry", "Limerick", "Tipperary", "Waterford"],
	"Ulster": ["Antrim", "Armagh", "Cavan", "Derry", "Donegal", "Down", "Fermanagh", "Monaghan",
			"Tyrone"],
}


static func province_of(club: ClubData) -> String:
	for province: String in PROVINCES:
		if club.club_name in PROVINCES[province]:
			return province
	return ""


## Everyone meets once, then the top two play a final. The top two go up and the bottom two
## go down.
static func leagues() -> Array[LeagueData]:
	var out: Array[LeagueData] = []
	for number in range(1, DIVISIONS + 1):
		var league := LeagueData.new()
		league.league_name = "Division %d" % number
		league.country = "Ireland"
		league.tier = number
		league.has_final = true
		league.movers = 2
		league.above = number - 1
		league.below = number + 1 if number < DIVISIONS else 0
		out.append(league)
	return out


static func clubs() -> Array[ClubData]:
	var out: Array[ClubData] = []
	for i in COUNTIES.size():
		var club := ClubData.new()
		club.club_name = COUNTIES[i][0]
		club.short_name = COUNTIES[i][1]
		club.strength = COUNTIES[i][2]
		club.country = "Ireland"
		club.is_county = true
		club.division = i / TEAMS_PER_DIVISION + 1
		out.append(club)
	return out
