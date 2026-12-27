class_name CountyClubs
extends RefCounted
## CountyClubs — the clubs inside a county, where its players come from. Every county that a person
## manages has eight, all made up, in Career.county_clubs. The other counties have none, to keep
## careers small.
##
## A club's squad holds the county players who belong to it, the same PlayerData that are in the
## county's panel, beside players who only have their club. So never treat everyone in a club's squad
## as if they weren't already in a county's. The manager calls players up from the clubs and lets
## them go back.

const CLUBS := 8
## Players of each role at a club.
const SQUAD := {"GK": 2, "DEF": 9, "MID": 4, "FWD": 9}
## County players at each club when they are made, from the strongest club down.
const _COUNTY_PLAYERS: Array[int] = [6, 5, 4, 3, 3, 2, 2, 1]
## Most county players of a role a club starts with.
const _MOST_OF_ROLE := {"GK": 1, "DEF": 4, "MID": 2, "FWD": 4}
## How far club players are below the county's strength at the best club, how much further at each
## one after it, and how much they vary.
const _BELOW_COUNTY := 7.0
const _PER_CLUB := 0.7
const _SPREAD := 6
## A retiring player this close to the county's strength is followed by a youngster who could be too.
const _COUNTY_CLASS := 3

## How many players a county can have in its panel, and the goalkeepers it needs.
const SMALLEST_PANEL := 24
const LARGEST_PANEL := 32
const _KEEPERS := 2
const _CALL_UP_MORALE := 15
const _DROPPED_MORALE := -20

## Made-up places. A few read like real ones, but none is meant to be.
const _HEADS: Array[String] = ["Bally", "Kil", "Clon", "Dun", "Drum", "Rath", "Lis", "Knock", "Carrig",
		"Tully", "Ard", "Inish"]
const _TAILS: Array[String] = ["quill", "sorrel", "teal", "brack", "finch", "wren", "marl", "thorn",
		"ember", "heron", "plover", "tansy", "sedge", "yarrow", "lark", "barley", "otter", "bram"]
const _ENDINGS: Array[String] = ["Gaels", "Emmets", "Harps", "Rovers", "Stars", ""]

## What a manager is told when they first meet the clubs. The numbers are how many clubs and the largest panel.
const _INTRODUCTION := "Your panel comes from the %d clubs of %s. They are on the Clubs screen." \
		+ "\n\nCall up any club player you like, for a panel of up to %d." \
		+ "\n\nNow and then a club wants somebody back in the week of a county match. Refuse a club too often and it will let nobody else go." \
		+ "\n\nIn the autumn the clubs play for the county title, and some may ask you to take their team."


# ── Questions ──────────────────────────────────────────────────────────────────

static func of_county(career: Career, county: ClubData) -> Array[ClubData]:
	return career.county_clubs.filter(func(c: ClubData) -> bool: return c.county_id == county.id)


## The club a player belongs to, or null.
static func club_of(career: Career, p: PlayerData) -> ClubData:
	if p.home_club != 0:
		for club in career.county_clubs:
			if club.id == p.home_club:
				return club
	return null


static func county_of(career: Career, club: ClubData) -> ClubData:
	return DecisionRules.club_by_id(career, club.county_id)


## The county of the manager in the seat, also while they are at one of its clubs.
static func own_county(career: Career) -> ClubData:
	return Managers.county_of(career.managers[career.seat])


# ── The panel ──────────────────────────────────────────────────────────────────

## Why a county can't call a player up, or "" if it can.
static func call_up_problem(career: Career, county: ClubData, p: PlayerData) -> String:
	var club := club_of(career, p)
	if club == null or club.county_id != county.id or p in county.squad:
		return "They can't be called up."
	if county.squad.size() >= LARGEST_PANEL:
		return "Your panel is full at %d players." % LARGEST_PANEL
	if club.goodwill < ClubTerms.BAD:
		return "%s won't give you anybody else. Let them have a player when they ask, and they may come round." % club.club_name
	return ""


static func call_up(career: Career, county: ClubData, player_id: int) -> bool:
	for club in of_county(career, county):
		for p in club.squad:
			if p.id == player_id and call_up_problem(career, county, p) == "":
				county.squad.append(p)
				p.morale = mini(p.morale + _CALL_UP_MORALE, 100)
				ClubTerms.called_up(club)
				return true
	return false


## Why a player can't be let go from the panel, or "" if they can.
static func drop_problem(career: Career, county: ClubData, p: PlayerData) -> String:
	if p not in county.squad or club_of(career, p) == null:
		return "They can't be let go."
	if county.squad.size() <= SMALLEST_PANEL:
		return "You need a panel of at least %d players." % SMALLEST_PANEL
	if p.position == "GK" and county.squad.filter(func(other: PlayerData) -> bool:
			return other.position == "GK").size() <= _KEEPERS:
		return "You need two goalkeepers. Call another one up first."
	return ""


static func drop(career: Career, county: ClubData, player_id: int) -> bool:
	var place := DecisionRules.place_of(county, player_id)
	if place == -1 or drop_problem(career, county, county.squad[place]) != "":
		return false
	var p := county.squad[place]
	SquadRules.remove(county, p)
	ClubTerms.dropped(club_of(career, p))
	p.morale = maxi(p.morale + _DROPPED_MORALE, 0)
	p.promised_starts = 0
	p.promise_weeks = 0
	p.weeks_out = 0
	return true


# ── Making them ────────────────────────────────────────────────────────────────

## Give every county with a manager its clubs, unless it has them.
static func ensure(career: Career) -> void:
	if career.world != Career.COUNTY:
		return
	for m in career.managers:
		var county := Managers.county_of(m)
		if of_county(career, county).is_empty():
			_make(career, county)
			Inbox.tell(career, county, "The clubs of %s" % county.club_name, _INTRODUCTION % [
					CLUBS, county.club_name, LARGEST_PANEL])


static func _make(career: Career, county: ClubData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, county.id, "clubs"])
	var clubs: Array[ClubData] = []
	for i in CLUBS:
		clubs.append(_make_empty(career, county, i, roundi(county.strength - _BELOW_COUNTY - i * _PER_CLUB), rng))
	_place_county_players(county, clubs, rng)
	for club in clubs:
		_fill(career, club, rng)
	career.county_clubs.append_array(clubs)


## One club of a county that has none, with players of its own only. `place` picks its name: the
## same club comes back under the same name. The caller keeps it.
static func make_club(career: Career, county: ClubData, place: int, level: int,
		rng: RandomNumberGenerator) -> ClubData:
	var club := _make_empty(career, county, place, level, rng)
	_fill(career, club, rng)
	return club


static func _make_empty(career: Career, county: ClubData, place: int, level: int,
		rng: RandomNumberGenerator) -> ClubData:
	var names: Array = _names(career, county)[place]
	var club := ClubData.new()
	club.id = career.next_club_id
	career.next_club_id += 1
	club.county_id = county.id
	club.club_name = names[0]
	club.short_name = names[1]
	club.country = county.country
	club.strength = clampi(level, 1, 99)
	club.reputation = club.strength
	club.tactics = TacticsData.new()
	CareerFactory.give_style(club, rng)
	CareerFactory.give_formation(club, career.career_seed)
	Appearance.assign_kits(club, rng)
	return club


static func _fill(career: Career, club: ClubData, rng: RandomNumberGenerator) -> void:
	for role: String in SQUAD:
		while club.squad.filter(func(p: PlayerData) -> bool: return p.position == role).size() < SQUAD[role]:
			club.squad.append(_new_player(career, club, role, club.strength,
					rng.randi_range(18, PlayerGrowth.RETIRES_AT - 1), rng))
	SquadRules.pick_best(club)


## Names and three-letter names, the same every time for a county in one career.
static func _names(career: Career, county: ClubData) -> Array[Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, county.id, "club names"])
	var heads := _shuffled(_HEADS, rng)
	var tails := _shuffled(_TAILS, rng)
	var out: Array[Array] = []
	for i in CLUBS:
		var ending: String = _ENDINGS[rng.randi() % _ENDINGS.size()]
		out.append([(heads[i] + tails[i] + " " + ending).strip_edges(),
				(heads[i].left(1) + tails[i].left(2)).to_upper()])
	return out


static func _shuffled(words: Array[String], rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = words.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := out[i]
		out[i] = out[j]
		out[j] = swapped
	return out


## Say which club each of the county's players belongs to. The bigger clubs have more of them.
static func _place_county_players(county: ClubData, clubs: Array[ClubData],
		rng: RandomNumberGenerator) -> void:
	for p in county.squad:
		var chances: Array[int] = []
		var total := 0
		for i in clubs.size():
			var same := clubs[i].squad.filter(func(o: PlayerData) -> bool: return o.position == p.position)
			var room := maxi(_COUNTY_PLAYERS[mini(i, CLUBS - 1)] - clubs[i].squad.size(), 0)
			chances.append(room if same.size() < _MOST_OF_ROLE[p.position] else 0)
			total += chances[-1]
		var at := rng.randi_range(0, total - 1) if total > 0 else 0
		var club := clubs[p.id % clubs.size()]   # nobody has room for one like them
		for i in clubs.size():
			at -= chances[i]
			if at < 0 and total > 0:
				club = clubs[i]
				break
		club.squad.append(p)
		p.home_club = club.id


static func _new_player(career: Career, club: ClubData, role: String, level: int, age: int,
		rng: RandomNumberGenerator) -> PlayerData:
	var p := PlayerFactory.make(career, club, role, age,
			level + CareerFactory.LEVEL_EDGE + rng.randi_range(-_SPREAD, _SPREAD), club.country, rng)
	p.season_start_rating = SquadRules.natural_rating(p)
	p.home_club = club.id
	return p


# ── Between seasons ────────────────────────────────────────────────────────────

## A county nobody manages any more has no clubs. Its players carry on without them.
static func forget_unmanaged(career: Career) -> void:
	for club: ClubData in career.county_clubs.duplicate():
		if not Managers.is_run_by_a_person(career, county_of(career, club)):
			for p in club.squad:
				p.home_club = 0
			club.squad.clear()   # old statistics still point to the club
			career.county_clubs.erase(club)


## A year passes for a county's clubs and its panel. Whoever retires from the panel is followed by
## the best of the clubs' players, and at each club a youngster follows everyone who retires.
static func turn_over(career: Career, county: ClubData, rng: RandomNumberGenerator) -> void:
	for club in of_county(career, county):
		ClubTerms.new_season(club)
		for i in club.squad.size():
			var p := club.squad[i]
			if p.age + 1 < PlayerGrowth.RETIRES_AT:
				p.age += 1
				SquadLife.new_season(p)
				continue
			if p in county.squad:
				county.squad[county.squad.find(p)] = null
			var level := county.strength if p.potential >= county.strength - _COUNTY_CLASS else club.strength
			club.squad[i] = _new_player(career, club, p.position, level,
					rng.randi_range(PlayerGrowth.YOUTH_AGES.x, PlayerGrowth.YOUTH_AGES.y), rng)
		SquadRules.pick_best(club)
	_fill_panel(career, county)


## Fill the places of those who retired. A big panel is left smaller, except in goal.
static func _fill_panel(career: Career, county: ClubData) -> void:
	var usual := 0
	for role: String in CareerFactory.PANEL:
		usual += CareerFactory.PANEL[role]
	for i in range(county.squad.size() - 1, -1, -1):
		if county.squad[i] != null:
			continue
		if county.squad.size() > usual and i >= SquadRules.STARTERS:
			county.squad.remove_at(i)
		else:
			county.squad[i] = best_outside(career, county, _role_needed(county))
	# A goalkeeper may have been one of those not replaced.
	while _count(county, "GK") < _KEEPERS:
		county.squad.append(best_outside(career, county, "GK"))


## The role a panel is shortest of.
static func _role_needed(county: ClubData) -> String:
	var most_short := ""
	var gap := -INF
	for role: String in CareerFactory.PANEL:
		var short: int = CareerFactory.PANEL[role] - _count(county, role)
		if short > gap:
			gap = short
			most_short = role
	return most_short


static func _count(county: ClubData, role: String) -> int:
	return county.squad.filter(func(p: PlayerData) -> bool: return p != null and p.position == role).size()


## The club player of a role who would do most for the county, now and later.
static func best_outside(career: Career, county: ClubData, role: String) -> PlayerData:
	var best: PlayerData = null
	for club in of_county(career, county):
		for p in club.squad:
			if p.position == role and p not in county.squad and (best == null or _promise(p) > _promise(best)):
				best = p
	return best


static func _promise(p: PlayerData) -> int:
	return SquadRules.natural_rating(p) + p.potential
