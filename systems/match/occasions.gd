class_name Occasions
extends RefCounted
## Occasions — works out the MatchOccasion of a match: which ground, how full it is, the
## weather and what the day is called. Always the same for the same match, on every computer.

const CAPACITY := {
	MatchOccasion.Ground.PARISH: 1800,
	MatchOccasion.Ground.TOWN: 9000,
	MatchOccasion.Ground.COUNTY: 32000,
	MatchOccasion.Ground.NATIONAL: 82000,
}
## The least strength of a team that plays at home in each ground.
const _TOWN_FROM := 46
const _COUNTY_FROM := 62
const NATIONAL_PLACE := "The National Stadium"
const _SAINTS: Array[String] = ["Brigid", "Colman", "Enda", "Fintan", "Gobnait", "Ita", "Jarlath",
		"Kevin", "Kieran", "Declan"]
const _GROUND_NAMES: Array[String] = ["St %s's Park", "%s Park", "The %s Grounds", "%s Road"]


## For a match in a career.
static func for_fixture(career: Career, f: FixtureData) -> MatchOccasion:
	var rng := _rng(f.match_seed)
	var o := MatchOccasion.new()
	o.title = f.competition
	# "All-Ireland semi-final" is no final, nor is a "quarter-final".
	var words := f.competition.to_lower().trim_suffix(" replay")
	o.is_final = words.ends_with(" final")
	var is_late := words.ends_with("semi-final") or words.ends_with("quarter-final")
	var is_big := f.cup in [ChampionshipRules.ALL_IRELAND, SeriesRules.NAME] \
			or f.competition.begins_with(CupRules.CUP_NAME)
	if ClubChampionship.is_club_match(f):
		_settle_club_match(o, f, rng)
		WeatherRules.settle(o, f.home.country, Calendar.month_of(career, f.day), rng)
		return o
	var is_neutral := o.is_final or f.cup == SeriesRules.NAME
	o.ground = MatchOccasion.Ground.COUNTY if is_neutral else ground_of(f.home)
	if is_big and (o.is_final or words.ends_with("semi-final")):
		o.ground = MatchOccasion.Ground.NATIONAL
		is_neutral = true
	o.place = NATIONAL_PLACE if o.ground == MatchOccasion.Ground.NATIONAL \
			else (_neutral_place(f) if is_neutral else place_of(f.home))
	o.away_share = 0.5 if is_neutral else 0.28

	# A big club, good visitors and a cup draw a crowd; a final sells out.
	var fill := remap(f.away.strength + maxi(f.home.reputation, f.home.strength), 80.0, 150.0, 0.42, 0.86)
	if f.cup != "" or is_late:
		fill += 0.12
	o.is_derby = Derbies.are_rivals(f.home, f.away)
	if o.is_derby:
		fill += 0.15
		o.away_share = maxf(o.away_share, 0.4)
	_fill(o, 0.98 if o.is_final else fill, rng)
	WeatherRules.settle(o, f.home.country, Calendar.month_of(career, f.day), rng)
	return o


## The clubs of a county play at small grounds, until the winners meet those of other counties.
static func _settle_club_match(o: MatchOccasion, f: FixtureData, rng: RandomNumberGenerator) -> void:
	var where := f.cup.trim_suffix(ClubChampionship.SUFFIX)
	var fill := 0.55
	o.away_share = 0.5
	if where == ProvincialClubs.ALL_IRELAND:
		o.ground = MatchOccasion.Ground.NATIONAL if o.is_final else MatchOccasion.Ground.COUNTY
		o.place = NATIONAL_PLACE if o.is_final else "Neutral ground"
	elif CountyWorld.PROVINCES.has(where):
		o.ground = MatchOccasion.Ground.COUNTY if o.is_final else MatchOccasion.Ground.TOWN
		o.place = "%s Provincial Grounds" % where if o.is_final else place_of(f.home)
	elif o.is_final or f.competition.ends_with("semi-final"):
		o.ground = MatchOccasion.Ground.TOWN
		o.place = "%s County Grounds" % where
		fill = 0.95 if o.is_final else 0.6
	else:
		o.ground = MatchOccasion.Ground.PARISH
		o.place = place_of(f.home)
		o.away_share = 0.4
	_fill(o, fill, rng)


## For Quick Play: any ground and any sort of day.
static func exhibition(home: ClubData, seed_value: int) -> MatchOccasion:
	var rng := _rng(seed_value)
	var o := MatchOccasion.new()
	o.ground = rng.randi_range(0, MatchOccasion.Ground.size() - 1) as MatchOccasion.Ground
	o.title = "Challenge match"
	o.place = NATIONAL_PLACE if o.ground == MatchOccasion.Ground.NATIONAL else place_of(home)
	o.away_share = 0.5 if o.ground == MatchOccasion.Ground.NATIONAL else 0.32
	_fill(o, rng.randf_range(0.55, 0.95), rng)
	WeatherRules.settle(o, home.country, rng.randi_range(1, 12), rng)
	return o


## Where a match will be played and in what weather: "St Enda's Park. Rain, under lights."
static func forecast(career: Career, f: FixtureData) -> String:
	var o := for_fixture(career, f)
	return "%s. %s." % [o.place, WeatherRules.name_of(o)]


## The ground a team plays its home matches in.
static func ground_of(club: ClubData) -> MatchOccasion.Ground:
	var size := maxi(club.reputation, club.strength) + club.stand * Facilities.STAND_SIZE
	if size >= _COUNTY_FROM:
		return MatchOccasion.Ground.COUNTY
	return MatchOccasion.Ground.TOWN if size >= _TOWN_FROM else MatchOccasion.Ground.PARISH


## What a team's ground is called. Made up, and always the same for the same team.
static func place_of(club: ClubData) -> String:
	if club.is_county:
		return "%s County Grounds" % club.club_name
	var rng := _rng(club.club_name.hash())
	var pattern := _GROUND_NAMES[rng.randi() % _GROUND_NAMES.size()]
	if pattern.begins_with("St "):
		return pattern % _SAINTS[rng.randi() % _SAINTS.size()]
	return pattern % club.club_name.get_slice(" ", 0)


## "82,300"
static func with_commas(number: int) -> String:
	var text := str(number)
	for at in range(text.length() - 3, 0, -3):
		text = text.insert(at, ",")
	return text


static func _neutral_place(f: FixtureData) -> String:
	return "%s Provincial Grounds" % f.cup if CountyWorld.PROVINCES.has(f.cup) else "Neutral ground"


static func _fill(o: MatchOccasion, share: float, rng: RandomNumberGenerator) -> void:
	o.filled = clampf(share + rng.randf_range(-0.06, 0.04), 0.3, 1.0)
	o.attendance = roundi(CAPACITY[o.ground] * o.filled) - rng.randi_range(0, 40)


## A generator of its own, so that what an occasion is like never shifts a match's own rolls.
static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("occasion %d" % seed_value)
	return rng
