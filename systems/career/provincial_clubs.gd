class_name ProvincialClubs
extends RefCounted
## ProvincialClubs — where the champions of a county go next: four county champions in each province
## play off for its club title, and the four winners for the All-Ireland. Pure functions over a Career.
##
## These weeks are only played while a manager's own club is still in it (see AutumnClub). Otherwise
## the inbox says how it went, and the year ends. Clubs from counties without a manager are made up
## when they are drawn, and are gone with the season's fixtures.

const ROUND_NAMES: Array[String] = ["Provincial club semi-finals", "Provincial club finals",
		"All-Ireland club semi-finals", "All-Ireland club final"]
const SHORT_NAMES: Array[String] = ["Provincial semi-finals", "Provincial final",
		"All-Ireland semi-finals", "All-Ireland final"]
const ALL_IRELAND := "All-Ireland"
const _IN_PROVINCE := 4
const _PROVINCIAL_FINAL := 2
const _FINAL := 4
## How far a county's champions are below the county's own strength, at least and at most.
const _BELOW_COUNTY := Vector2i(3, 8)
## A strength this much greater makes a county's clubs twice as likely to win a province.
const _TWICE_AS_LIKELY := 6.0


# ── Questions ──────────────────────────────────────────────────────────────────

## This season's matches, or those of one round (1 to 4), in the order they are played.
static func fixtures(career: Career, number: int = 0) -> Array[FixtureData]:
	var first := LeagueRules.main_season_end(career) + ClubChampionship.COUNTY_ROUNDS
	var cups := CountyWorld.PROVINCES.keys().map(cup_name) + [cup_name(ALL_IRELAND)]
	return career.fixtures.filter(func(f: FixtureData) -> bool:
		return f.cup in cups and (number == 0 or f.round_number == first + number))


## How many weeks of it there are so far.
static func rounds(career: Career) -> int:
	var weeks := {}
	for f in fixtures(career):
		weeks[f.round_number] = true
	return weeks.size()


## The name of a province's club championship or the All-Ireland one, which is FixtureData.cup.
static func cup_name(where: String) -> String:
	return "%s Club Championship" % where


## What somebody in a county sees of a round: their own province's matches if there are any, or all.
static func seen_from(career: Career, county: ClubData, number: int) -> Array[FixtureData]:
	var all := fixtures(career, number)
	var own := all.filter(func(f: FixtureData) -> bool:
		return f.cup == cup_name(CountyWorld.province_of(county)))
	return own if not own.is_empty() else all


# ── The draws ──────────────────────────────────────────────────────────────────

## Draw the round after a finished week, if a manager's club is still in it. `ended` is how many of
## these rounds are over: 0 after the county finals.
static func add_fixtures_after(career: Career, ended: int, week: int, rng: RandomNumberGenerator) -> void:
	var alive := _managed_clubs_left(career, ended)
	if alive.is_empty() or ended >= _FINAL:
		return
	if ended == 0:
		var provinces := {}
		for club in alive:
			provinces[_province_of(career, club)] = true
		for province: String in provinces:
			var four := _shuffled(_entrants(career, province, alive, rng), rng)
			for i in 2:
				_add(career, four[i * 2], four[i * 2 + 1], province, "semi-final", week + 1, rng)
		return
	var winners: Array[ClubData] = []
	for f in fixtures(career, ended):
		winners.append(LeagueRules.winner(f))
	if ended < _PROVINCIAL_FINAL:
		for i in winners.size() / 2:
			_add(career, winners[i * 2], winners[i * 2 + 1], _province_of(career, winners[i * 2]), "final",
					week + 1, rng)
	elif ended == _PROVINCIAL_FINAL:
		for province: String in CountyWorld.PROVINCES:
			if not winners.any(func(c: ClubData) -> bool: return _province_of(career, c) == province):
				winners.append(_make_club(career, _likely_county(career, province, [], rng), rng))
		winners = _shuffled(winners, rng)
		for i in 2:
			_add(career, winners[i * 2], winners[i * 2 + 1], ALL_IRELAND, "semi-final", week + 1, rng)
	else:
		_add(career, winners[0], winners[1], ALL_IRELAND, "final", week + 1, rng)


## Clubs with a manager that are still winning: champions of their county, and of everything since.
static func _managed_clubs_left(career: Career, ended: int) -> Array[ClubData]:
	var out: Array[ClubData] = []
	for m in career.managers:
		if m.county == null or ClubChampionship.winner(career, m.county) != m.club:
			continue
		if ended == 0 or fixtures(career, ended).any(func(f: FixtureData) -> bool:
				return LeagueRules.winner(f) == m.club):
			out.append(m.club)
	return out


## Four county champions of a province, those of managed counties first.
static func _entrants(career: Career, province: String, alive: Array[ClubData],
		rng: RandomNumberGenerator) -> Array[ClubData]:
	var out: Array[ClubData] = alive.filter(func(c: ClubData) -> bool:
		return _province_of(career, c) == province)
	for m in career.managers:
		var champion := ClubChampionship.winner(career, Managers.county_of(m))
		if champion != null and champion not in out and _province_of(career, champion) == province:
			out.append(champion)
	out = out.slice(0, _IN_PROVINCE)
	var used: Array[ClubData] = []
	for club in out:
		used.append(CountyClubs.county_of(career, club))
	while out.size() < _IN_PROVINCE:
		used.append(_likely_county(career, province, used, rng))
		out.append(_make_club(career, used[-1], rng))
	return out


## A county of a province by chance, the stronger the likelier, but none of `but`.
static func _likely_county(career: Career, province: String, but: Array[ClubData],
		rng: RandomNumberGenerator) -> ClubData:
	var counties := career.clubs.filter(func(c: ClubData) -> bool:
		return CountyWorld.province_of(c) == province and c not in but)
	var total := 0.0
	for county: ClubData in counties:
		total += pow(2.0, county.strength / _TWICE_AS_LIKELY)
	var at := rng.randf() * total
	for county: ClubData in counties:
		at -= pow(2.0, county.strength / _TWICE_AS_LIKELY)
		if at <= 0.0:
			return county
	return counties[-1]


static func _make_club(career: Career, county: ClubData, rng: RandomNumberGenerator) -> ClubData:
	var level := county.strength - rng.randi_range(_BELOW_COUNTY.x, _BELOW_COUNTY.y)
	return CountyClubs.make_club(career, county, rng.randi() % CountyClubs.CLUBS, level, rng)


static func _province_of(career: Career, club: ClubData) -> String:
	return CountyWorld.province_of(CountyClubs.county_of(career, club))


static func _shuffled(clubs: Array[ClubData], rng: RandomNumberGenerator) -> Array[ClubData]:
	var out: Array[ClubData] = clubs.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := out[i]
		out[i] = out[j]
		out[j] = swapped
	return out


static func _add(career: Career, home: ClubData, away: ClubData, where: String, what: String, week: int,
		rng: RandomNumberGenerator) -> void:
	var f := LeagueRules.make_fixture(career, home, away, week, 0, rng)
	f.is_final = true
	f.cup = cup_name(where)
	f.competition = "%s %s" % [f.cup, what]
	career.fixtures.append(f)
	f.day = Calendar.day_of(career, week)   # now that the calendar knows of the week


# ── News ───────────────────────────────────────────────────────────────────────

## How the champions of a county got on after its final, for a county whose manager isn't with them.
## Only words: nothing is played.
static func story(career: Career, county: ClubData, champion: ClubData) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, county.id, "provincial clubs"])
	var province := CountyWorld.province_of(county)
	var stage := 0
	while stage < _FINAL:
		var other := _likely_county(career, province if stage < _PROVINCIAL_FINAL \
				else CountyWorld.PROVINCES.keys()[rng.randi() % 4], [county], rng)
		if rng.randf() >= 1.0 / (1.0 + pow(2.0, (other.strength - county.strength) / _TWICE_AS_LIKELY)):
			break
		stage += 1
	return ["%s went out in the %s semi-final.", "%s lost the %s final.",
			"%s won %s, and lost the All-Ireland semi-final.", "%s won %s, and lost the All-Ireland final.",
			"%s won %s and then the All-Ireland. They are the best club in the country!"][stage] % [
			champion.club_name, province]
