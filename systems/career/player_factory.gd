class_name PlayerFactory
extends RefCounted
## PlayerFactory — makes up players: a name that suits where they are from, and attributes
## that suit their position, their age and how good they will be at their best.

const ATTRIBUTES: Array[String] = ["pace", "passing", "shooting", "tackling", "stamina"]
const ATTRIBUTE_SPREAD := 5
## Attributes a role is better and worse at than the player's general level.
const ROLE_BIAS := {
	"GK":  {"tackling": 4, "passing": 2, "shooting": -30, "pace": -4},
	"DEF": {"tackling": 6, "shooting": -16},
	"MID": {"stamina": 6, "passing": 5, "shooting": -4},
	"FWD": {"shooting": 7, "tackling": -14, "pace": 2},
}

## What makes players different: most have one attribute this much above their level, and another
## below it by a share of that. Their rating stays the same.
const STANDOUT := Vector2i(9, 16)
const WEAKNESS := 0.7
## One player in this many is an all-rounder, without either.
const ALL_ROUNDERS := 4
## What somebody in each role can be best at. The rest wouldn't show there, and nor would it in goal.
const STANDOUTS := {
	"DEF": ["pace", "tackling", "stamina", "passing"],
	"MID": ["pace", "passing", "shooting", "tackling", "stamina"],
	"FWD": ["pace", "passing", "shooting", "stamina"],
}

## What the players of a made-up side are known for, by line. Every side has the same, each at a place
## of its own, so that none is better than another.
const _SIDE := {
	"GK": [PlayerStyle.Kind.NONE],
	"DEF": [PlayerStyle.Kind.FLYER, PlayerStyle.Kind.BALL_WINNER, PlayerStyle.Kind.POWERHOUSE,
			PlayerStyle.Kind.PLAYMAKER, PlayerStyle.Kind.NONE, PlayerStyle.Kind.NONE],
	"MID": [PlayerStyle.Kind.ENGINE, PlayerStyle.Kind.HIGH_FIELDER],
	"FWD": [PlayerStyle.Kind.FLYER, PlayerStyle.Kind.SHARPSHOOTER, PlayerStyle.Kind.POWERHOUSE,
			PlayerStyle.Kind.PLAYMAKER, PlayerStyle.Kind.NONE, PlayerStyle.Kind.NONE],
}
const _SIDE_STANDOUT := 20
## What they are all rated. Together they then play about as fifteen players with 50 for everything do,
## which is what the match is tuned for.
const SIDE_RATING := 53

## First names and surnames by country. Every surname is one word, because screens show the
## last word of a name alone.
const NAMES := {
	"Ireland": [
		[
			"Seán", "Conor", "Cian", "Oisín", "Darragh", "Eoin", "Pádraig", "Rory", "Niall", "Ciarán",
			"Cormac", "Diarmuid", "Fionn", "Tadhg", "Colm", "Shane", "Brian", "Kevin", "Mark", "Paul",
			"David", "Michael", "James", "Jack", "Killian", "Donal", "Aidan", "Barry", "Stephen", "Ryan",
			"Odhrán", "Lorcan", "Enda", "Éanna", "Dáithí", "Ruairí", "Cathal", "Declan", "Peter", "Tom",
		],
		[
			"Murphy", "Kelly", "O'Sullivan", "Walsh", "Byrne", "Ryan", "O'Connor", "O'Neill", "Reilly",
			"Doyle", "McCarthy", "Gallagher", "Doherty", "Kennedy", "Lynch", "Murray", "Quinn", "Moore",
			"McLoughlin", "Carroll", "Connolly", "Daly", "Wilson", "Dunne", "Brennan", "Burke", "Collins",
			"Campbell", "Clarke", "Johnston", "Hughes", "Farrell", "Fitzgerald", "Brown", "Martin",
			"Maguire", "Nolan", "Flynn", "Foley", "Healy", "Keane", "Moran", "Duffy", "Ward", "Hegarty",
			"McGrath", "Boyle", "Cullen", "Power", "Whelan", "Mullan", "Devlin", "Rafferty", "Breen",
		],
	],
	"Britain": [
		["Oliver", "Harry", "George", "Callum", "Lewis", "Ewan", "Owen", "Rhys", "Dylan", "Alfie",
		"Jamie", "Scott", "Gareth", "Craig", "Nathan", "Joel", "Reuben", "Angus", "Hamish", "Toby",
		"Kieran", "Marcus", "Dominic", "Elliot", "Finlay", "Theo", "Adeyemi", "Imran", "Kofi", "Jay"],
		["Hartley", "Ashworth", "Pemberton", "Fraser", "Sinclair", "Drummond", "Pritchard", "Vaughan",
		"Bowen", "Llewellyn", "Barlow", "Whitaker", "Ogden", "Thackeray", "Radcliffe", "Sutton", "Marsh",
		"Holloway", "Bishop", "Cartwright", "Duncan", "Lennox", "Munro", "Kerr", "Baxter", "Fielding",
		"Okafor", "Hussain", "Mensah", "Tully", "Beckford", "Stanton", "Winslow", "Garside", "Yates"],
	],
	"North America": [
		["Tyler", "Brandon", "Austin", "Mason", "Logan", "Cody", "Hunter", "Trevor", "Chase", "Wyatt",
		"Caleb", "Jordan", "Malik", "Andre", "Diego", "Mateo", "Luis", "Garrett", "Brady", "Colton",
		"Dante", "Isaiah", "Xavier", "Nolan", "Brett", "Darius", "Emilio", "Travis", "Grant", "Quincy"],
		["Whitfield", "Hollister", "Ramirez", "Castillo", "Delgado", "Kowalski", "Novak", "Rossi",
		"Bianchi", "Jefferson", "Booker", "Gaines", "Hendricks", "Lindqvist", "Tremblay", "Gagnon",
		"Bouchard", "Prescott", "Sawyer", "Thornton", "Vance", "Winters", "Alvarez", "Mercer", "Boone",
		"Calloway", "Dalton", "Everett", "Fontaine", "Granger", "Holt", "Ibarra", "Kessler", "Monroe"],
	],
	"Australia": [
		["Lachlan", "Cooper", "Angus", "Jarrod", "Darcy", "Bailey", "Riley", "Flynn", "Jye", "Kane",
		"Heath", "Brodie", "Zac", "Tim", "Nick", "Beau", "Dane", "Corey", "Mitch", "Hugo", "Taj",
		"Jarrah", "Koa", "Levi", "Reece", "Bryce", "Joel", "Harvey", "Spencer", "Digby"],
		["Hargreaves", "Bannister", "Whitlock", "Papas", "Marchetti", "Ngata", "Tuilagi", "Barclay",
		"Coleman", "Dawson", "Eastwood", "Forrester", "Gillespie", "Hewson", "Ingram", "Jarvis",
		"Kingsley", "Langford", "McAllister", "Norris", "Pascoe", "Quilty", "Rowntree", "Sandilands",
		"Trewin", "Underhill", "Venning", "Warburton", "Yarran", "Zammit", "Lockyer", "Burgoyne"],
	],
	"Europe": [
		["Luca", "Marco", "Hugo", "Jules", "Mathis", "Pablo", "Iker", "Álvaro", "Jonas", "Felix",
		"Lukas", "Bram", "Sven", "Lars", "Nils", "Mikkel", "Emil", "Anton", "Jakub", "Tomasz",
		"Andrei", "Matteo", "Yann", "Loïc", "Erwan", "Diogo", "Rafael", "Kasper", "Milan", "Jan"],
		["Moreau", "Lefèvre", "Garnier", "Kerbrat", "Ferrari", "Conti", "Moretti", "Navarro", "Iglesias",
		"Etxeberria", "Vidal", "Becker", "Schäfer", "Vogel", "Brandt", "Janssen", "Visser", "Bakker",
		"Maes", "Peeters", "Lindberg", "Nyström", "Dahl", "Nielsen", "Kowalczyk", "Nowak", "Dvořák",
		"Horvat", "Popescu", "Ferreira", "Carvalho", "Keller", "Steiner", "Berger"],
	],
}


## A new player who will be rated about `potential` in their position at their best.
static func make(career: Career, club: ClubData, role: String, age: int, potential: int,
		nationality: String, rng: RandomNumberGenerator) -> PlayerData:
	var p := PlayerData.new()
	p.id = career.next_player_id
	career.next_player_id += 1
	p.nationality = nationality
	p.display_name = _unused_name(club, nationality, rng)
	p.age = age
	p.foot = foot_of(p.id)
	p.jump = jump_of(p.id)
	p.position = role
	p.potential = clampi(potential, 1, 99)
	var bias: Dictionary = ROLE_BIAS[role]
	for attribute in ATTRIBUTES:
		p.set(attribute, 50 + int(bias.get(attribute, 0)) \
				+ rng.randi_range(-ATTRIBUTE_SPREAD, ATTRIBUTE_SPREAD))
	var target := p.potential - PlayerGrowth.gap_at(age) + rng.randf_range(-1.5, 1.5)
	_bring_to(p, roundi(target))
	give_standout(p)
	return p


## Make a player different from others in their position who are as good, going by their id.
static func give_standout(p: PlayerData) -> void:
	if p.position == "GK":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("standout %d" % p.id)
	if rng.randi() % ALL_ROUNDERS == 0:
		return
	var rated := SquadRules.natural_rating(p)
	var options: Array = STANDOUTS[p.position]
	var best := rng.randi() % options.size()
	var worst := (best + 1 + rng.randi() % (options.size() - 1)) % options.size()
	var by := rng.randi_range(STANDOUT.x, STANDOUT.y)
	_lean(p, options[best], options[worst], by, rated)


## Make them better at one thing and worse at another, and still rated the same.
static func _lean(p: PlayerData, best: String, worst: String, by: int, rated: int) -> void:
	p.set(best, clampi(int(p.get(best)) + by, 1, 99))
	p.set(worst, clampi(int(p.get(worst)) - roundi(by * WEAKNESS), 1, 99))
	_bring_to(p, rated)


## Move every attribute by the same amount, to give a player this rating in their position. The weights
## of a rating add up to one, so it moves as far as they do.
static func _bring_to(p: PlayerData, rated: int) -> void:
	for i in 4:   # once is enough, unless something is already as high or low as it goes
		var shift := rated - SquadRules.natural_rating(p)
		if shift == 0:
			return
		for attribute in ATTRIBUTES:
			p.set(attribute, clampi(int(p.get(attribute)) + shift, 1, 99))


## How much of a rating in a role comes from ROLE_BIAS.
static func role_bonus(role: String) -> float:
	var p := PlayerData.new()
	for attribute in ATTRIBUTES:
		p.set(attribute, 50 + int(ROLE_BIAS[role].get(attribute, 0)))
	return SquadRules.rating(p, role) - 50.0


## Make the average players of a made-up side different from each other. `number` puts them in
## different places on different sides.
static func give_side(club: ClubData, number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("side %d" % number)
	var left := _SIDE.duplicate(true)
	for p in club.squad:
		var kinds: Array = left[p.position]
		_make_known_for(p, kinds.pop_at(rng.randi() % kinds.size()))


static func _make_known_for(p: PlayerData, kind: PlayerStyle.Kind) -> void:
	p.look.build = LookData.Build.STANDARD
	p.look.height = 1.0
	match kind:
		PlayerStyle.Kind.POWERHOUSE:
			p.look.build = LookData.Build.STOCKY
			p.look.height += HighBall.HEIGHT_RANGE * 0.5
		PlayerStyle.Kind.FLYER, PlayerStyle.Kind.ENGINE:
			p.look.build = LookData.Build.LEAN
			p.look.height -= HighBall.HEIGHT_RANGE * 0.5
		PlayerStyle.Kind.HIGH_FIELDER:
			p.look.height += HighBall.HEIGHT_RANGE
			p.jump = 70
	for attribute in ATTRIBUTES:
		p.set(attribute, 50 + int(ROLE_BIAS[p.position].get(attribute, 0)))
	var options: Array = STANDOUTS.get(p.position, [])
	var best := options.find(String(PlayerStyle.ATTRIBUTES[kind]))
	if best == -1:
		_bring_to(p, SIDE_RATING)
	else:
		_lean(p, options[best], options[(best + 1) % options.size()], _SIDE_STANDOUT, SIDE_RATING)


## The foot a player kicks with, from their id: five in twenty are left-footed and one uses either.
static func foot_of(id: int) -> PlayerData.Foot:
	var n := (id * 7 + 3) % 20
	return PlayerData.Foot.LEFT if n < 5 else PlayerData.Foot.BOTH if n == 5 else PlayerData.Foot.RIGHT


## How high a player jumps, from their id: anything from 30 to 70.
static func jump_of(id: int) -> int:
	return 30 + (id * 17 + 5) % 41


## A first name and a surname from a country.
static func make_name(nationality: String, rng: RandomNumberGenerator) -> String:
	var pool: Array = NAMES[nationality]
	return "%s %s" % [pool[0][rng.randi() % pool[0].size()], pool[1][rng.randi() % pool[1].size()]]


## A name nobody else in the club has.
static func _unused_name(club: ClubData, nationality: String, rng: RandomNumberGenerator) -> String:
	while true:
		var full := make_name(nationality, rng)
		if not club.squad.any(func(p: PlayerData) -> bool: return p.display_name == full):
			return full
	return ""
