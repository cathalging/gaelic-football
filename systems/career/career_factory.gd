class_name CareerFactory
extends RefCounted
## CareerFactory — builds a new career (counties, squads and a first season's fixtures) and
## moves a finished one on to its next season. Deterministic: everything random comes from
## Career.career_seed. All players are made up.

const FIRST_SEASON := 2027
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
## Players of each role in a panel of 26.
const PANEL := {"GK": 2, "DEF": 10, "MID": 4, "FWD": 10}

## How far a player's attributes vary around the club's strength.
const PLAYER_SPREAD := 7
## The best fifteen rate about this much above the panel's average, so the average is set
## this far below the club's strength.
const BEST_FIFTEEN_EDGE := 5
const ATTRIBUTE_SPREAD := 5
## Attributes a role is better and worse at than the player's general level.
const ROLE_BIAS := {
	"GK":  {"tackling": 4, "passing": 2, "shooting": -30, "pace": -4},
	"DEF": {"tackling": 6, "shooting": -16},
	"MID": {"stamina": 6, "passing": 5, "shooting": -4},
	"FWD": {"shooting": 7, "tackling": -14, "pace": 2},
}
const ATTRIBUTES: Array[String] = ["pace", "passing", "shooting", "tackling", "stamina"]

# Ageing between seasons.
const YOUTH_AGES := Vector2i(18, 20)
const IMPROVES_UNTIL := 25
const DECLINES_FROM := 31
const RETIRES_AT := 36

const FIRST_NAMES: Array[String] = [
	"Seán", "Conor", "Cian", "Oisín", "Darragh", "Eoin", "Pádraig", "Rory", "Niall", "Ciarán",
	"Cormac", "Diarmuid", "Fionn", "Tadhg", "Colm", "Shane", "Brian", "Kevin", "Mark", "Paul",
	"David", "Michael", "James", "Jack", "Killian", "Donal", "Aidan", "Barry", "Stephen", "Ryan",
	"Odhrán", "Lorcan", "Enda", "Éanna", "Dáithí", "Ruairí", "Cathal", "Declan", "Peter", "Tom",
]
const SURNAMES: Array[String] = [
	"Murphy", "Kelly", "O'Sullivan", "Walsh", "Byrne", "Ryan", "O'Connor", "O'Neill", "Reilly",
	"Doyle", "McCarthy", "Gallagher", "Doherty", "Kennedy", "Lynch", "Murray", "Quinn", "Moore",
	"McLoughlin", "Carroll", "Connolly", "Daly", "Wilson", "Dunne", "Brennan", "Burke", "Collins",
	"Campbell", "Clarke", "Johnston", "Hughes", "Farrell", "Fitzgerald", "Brown", "Martin",
	"Maguire", "Nolan", "Flynn", "Foley", "Healy", "Keane", "Moran", "Duffy", "Ward", "Hegarty",
	"McGrath", "Boyle", "Cullen", "Power", "Whelan", "Mullan", "Devlin", "Rafferty", "Breen",
]


## A new career managing the named county, ready to play round 1.
static func create(club_name: String, career_seed: int) -> Career:
	var career := Career.new()
	career.save_name = club_name
	career.season = FIRST_SEASON
	career.career_seed = career_seed
	var rng := _season_rng(career)
	for i in COUNTIES.size():
		var club := _county(COUNTIES[i], i / LeagueRules.TEAMS_PER_DIVISION + 1)
		if club.club_name != club_name:
			_give_style(club, rng)
		_fill_squad(career, club, rng)
		SquadRules.pick_best(club)
		career.clubs.append(club)
		if club.club_name == club_name:
			career.managed_club = club
	_dress(career)
	LeagueRules.build_fixtures(career, rng)
	return career


## Close the finished season and set up the next: record it, move teams between divisions,
## age the players and draw new fixtures.
static func start_next_season(career: Career) -> void:
	career.history.append(_season_record(career))
	var next := LeagueRules.next_divisions(career)
	career.season += 1
	career.current_round = 1
	career.current_day = 0
	var rng := _season_rng(career)
	for club in career.clubs:
		club.division = next[club]
		for i in club.squad.size():
			club.squad[i] = _a_year_older(career, club, club.squad[i], rng)
		if club != career.managed_club:
			SquadRules.pick_best(club)
	_dress(career)
	LeagueRules.build_fixtures(career, rng)


## Kits for clubs and looks for players that have none yet. Has its own randomness, so that
## changing how looks are made up doesn't change anyone's players or fixtures.
static func _dress(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, "looks"])
	for club in career.clubs:
		Appearance.assign(club, rng)


static func _season_record(career: Career) -> SeasonRecord:
	var record := SeasonRecord.new()
	record.season = career.season
	for division in range(1, LeagueRules.DIVISIONS + 1):
		record.champions.append(LeagueRules.champion(career, division))
	record.managed_division = career.managed_club.division
	record.managed_position = LeagueRules.position_of(career, career.managed_club)
	return record


static func _season_rng(career: Career) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season])
	return rng


static func _county(row: Array, division: int) -> ClubData:
	var club := ClubData.new()
	club.club_name = row[0]
	club.short_name = row[1]
	club.strength = row[2]
	club.is_county = true
	club.division = division
	club.tactics = TacticsData.new()
	return club


## Give an AI club its own way of playing.
static func _give_style(club: ClubData, rng: RandomNumberGenerator) -> void:
	for choice in TacticsChoices.CHOICES.size():
		TacticsChoices.apply(club.tactics, choice, rng.randi_range(0, 2))


static func _fill_squad(career: Career, club: ClubData, rng: RandomNumberGenerator) -> void:
	for role: String in PANEL:
		for _i in PANEL[role]:
			club.squad.append(_player(career, club, role, rng.randi_range(19, RETIRES_AT - 1), rng))


static func _player(career: Career, club: ClubData, role: String, age: int,
		rng: RandomNumberGenerator) -> PlayerData:
	var p := PlayerData.new()
	p.id = career.next_player_id
	career.next_player_id += 1
	p.display_name = _unused_name(club, rng)
	p.age = age
	p.position = role
	var level := club.strength - BEST_FIFTEEN_EDGE + rng.randi_range(-PLAYER_SPREAD, PLAYER_SPREAD)
	var bias: Dictionary = ROLE_BIAS[role]
	for attribute in ATTRIBUTES:
		var value: int = level + int(bias.get(attribute, 0)) \
				+ rng.randi_range(-ATTRIBUTE_SPREAD, ATTRIBUTE_SPREAD)
		p.set(attribute, clampi(value, 1, 99))
	return p


## A name nobody else in the club has.
static func _unused_name(club: ClubData, rng: RandomNumberGenerator) -> String:
	while true:
		var full := "%s %s" % [
			FIRST_NAMES[rng.randi_range(0, FIRST_NAMES.size() - 1)],
			SURNAMES[rng.randi_range(0, SURNAMES.size() - 1)],
		]
		if not club.squad.any(func(p: PlayerData) -> bool: return p.display_name == full):
			return full
	return ""


## The same player a year on, or the youngster who takes a retired player's place.
static func _a_year_older(career: Career, club: ClubData, p: PlayerData,
		rng: RandomNumberGenerator) -> PlayerData:
	if p.age + 1 >= RETIRES_AT:
		return _player(career, club, p.position,
				rng.randi_range(YOUTH_AGES.x, YOUTH_AGES.y), rng)
	p.age += 1
	for attribute in ATTRIBUTES:
		var change := rng.randi_range(-1, 1)
		if p.age <= IMPROVES_UNTIL:
			change = rng.randi_range(0, 2)
		elif p.age >= DECLINES_FROM:
			change = rng.randi_range(-2, 0)
		p.set(attribute, clampi(int(p.get(attribute)) + change, 1, 99))
	return p
