class_name ProWorld
extends RefCounted
## ProWorld — the invented professional game: seven leagues in five countries. The clubs are
## made up, and must stay that way: no real clubs, people, crests or sponsors.

const TEAMS_PER_LEAGUE := 10
## League name, country, tier, and the numbers of the leagues above and below.
const LEAGUES: Array[Array] = [
	["Irish Premier", "Ireland", 1, 0, 2],
	["Irish First", "Ireland", 2, 1, 0],
	["British Premier", "Britain", 1, 0, 4],
	["British First", "Britain", 2, 3, 0],
	["North American", "North America", 1, 0, 0],
	["Australian", "Australia", 1, 0, 0],
	["European", "Europe", 1, 0, 0],
]
## Name, short name, strength, for each league in turn. Names of up to 16 letters fit the tables.
const CLUBS: Array[Array] = [
	["Dunlarkin", "DLK", 78], ["Glenvarra", "GLV", 75], ["Rathmullock", "RTH", 73],
	["Tobernash", "TOB", 71], ["Carrowbeg", "CWB", 69], ["Ballykeen", "BKN", 68],
	["Inishdara", "INI", 66], ["Knockfinn", "KNF", 65], ["Moyderry", "MOY", 63], ["Kilbrack", "KBK", 62],

	["Cloonagh", "CLO", 60], ["Ardcullen", "ARD", 58], ["Lisnagarve", "LIS", 57],
	["Drumsallagh", "DRS", 55], ["Killavarna", "KVN", 54], ["Port Eskin", "PES", 53],
	["Templeroe", "TPR", 52], ["Ballinure Cross", "BNX", 50], ["Slievemoyle", "SVM", 49], ["Annaghbeg", "ANB", 48],

	["London Kestrels", "LKE", 68], ["Glasgow Embers", "GLA", 66], ["Liverpool Herons", "LIV", 64],
	["Manchester Looms", "MAN", 63], ["Birmingham Forge", "BIR", 61], ["Cardiff Corbies", "CDF", 60],
	["Newcastle Keels", "NCL", 59], ["Leeds Lanterns", "LEE", 58], ["Edinburgh Crags", "EDI", 56],
	["Bristol Pilots", "BRI", 55],

	["Sheffield Files", "SHE", 54], ["Nottingham Lace", "NOT", 52], ["Swansea Gannets", "SWA", 51],
	["Aberdeen Nets", "ABE", 50], ["Coventry Weavers", "COV", 49], ["Hull Whalers", "HUL", 47],
	["Dundee Marmalade", "DUN", 46], ["Luton Milliners", "LUT", 45], ["Plymouth Beacon", "PLY", 43],
	["Derby Locksmiths", "DBY", 42],

	["Boston Selkies", "BOS", 68], ["New York Tide", "NYH", 67], ["Chicago Banshees", "CHI", 65],
	["Philly Stags", "PHI", 63], ["Frisco Foghorns", "SFO", 61], ["Toronto Portage", "TOR", 59],
	["Cleveland Barges", "CLE", 57], ["Denver Altitude", "DEN", 55], ["Vancouver Cedars", "VAN", 54],
	["Savannah Moss", "SAV", 52],

	["Melbourne Trams", "MEL", 66], ["Sydney Breakwater", "SYD", 65], ["Perth Dolphins", "PER", 62],
	["Brisbane Gliders", "BNE", 61], ["Adelaide Vines", "ADL", 60], ["Fremantle Anchors", "FRE", 58],
	["Geelong Woolpack", "GEE", 57], ["Hobart Gales", "HOB", 55], ["Darwin Monsoon", "DAR", 53],
	["Canberra Cicadas", "CBR", 52],

	["Brest Korrigans", "BRE", 62], ["Bilbao Ironworks", "BIL", 61], ["Amsterdam Locks", "AMS", 59],
	["Munich Alpenrose", "MUN", 57], ["Brussels Belfry", "BRU", 56], ["Copenhagen Bells", "CPH", 55],
	["Milan Navigli", "MIL", 54], ["Prague Clocks", "PRG", 52], ["Vigo Lighthouse", "VIG", 50],
	["Stockholm Isles", "STO", 48],
]
## Chance that a player at a club abroad is Irish, and that anyone is from somewhere else.
const IRISH_ABROAD := 0.25
const FROM_ANYWHERE := 0.07


## Everyone meets home and away. Two clubs swap between the divisions of a country.
static func leagues() -> Array[LeagueData]:
	var out: Array[LeagueData] = []
	for row in LEAGUES:
		var league := LeagueData.new()
		league.league_name = row[0]
		league.country = row[1]
		league.tier = row[2]
		league.above = row[3]
		league.below = row[4]
		league.meetings = 2
		league.movers = 2
		out.append(league)
	return out


static func clubs() -> Array[ClubData]:
	var out: Array[ClubData] = []
	for i in CLUBS.size():
		var club := ClubData.new()
		club.club_name = CLUBS[i][0]
		club.short_name = CLUBS[i][1]
		club.strength = CLUBS[i][2]
		club.division = i / TEAMS_PER_LEAGUE + 1
		club.country = LEAGUES[club.division - 1][1]
		out.append(club)
	return out


static func nationality_for(club: ClubData, rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	if roll < FROM_ANYWHERE:
		return PlayerFactory.NAMES.keys()[rng.randi() % PlayerFactory.NAMES.size()]
	if club.country != "Ireland" and roll < FROM_ANYWHERE + IRISH_ABROAD:
		return "Ireland"
	return club.country
