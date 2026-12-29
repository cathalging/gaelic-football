class_name CareerFactory
extends RefCounted
## CareerFactory — builds a new career (clubs, squads and a first season's fixtures) and
## moves a finished one on to its next season. Deterministic: everything random comes from
## Career.career_seed. All players are made up.
##
## CountyWorld and ProWorld say which leagues and clubs there are.

const FIRST_SEASON := 2027
## Players of each role in a panel of 26.
const PANEL := {"GK": 2, "DEF": 10, "MID": 4, "FWD": 10}

## How far players' potentials vary around the club's level.
const PLAYER_SPREAD := 7
## A club's level is set this far from its strength, so that its best fifteen are rated at
## about its strength.
const LEVEL_EDGE := 1
## Longest contract a player is given, in seasons after the current one.
const LONGEST_CONTRACT := 4


## A new career managing the named club, ready to play round 1. One for the championship only has no
## clubs inside the county, and so no autumn.
static func create(club_name: String, career_seed: int, world: String = Career.COUNTY,
		championship_only: bool = false) -> Career:
	var career := Career.new()
	career.is_championship_only = championship_only
	career.save_name = club_name
	career.world = world
	career.season = FIRST_SEASON
	career.career_seed = career_seed
	career.leagues.assign(leagues_of(world))
	var rng := _season_rng(career)
	for club in clubs_of(world):
		club.id = career.next_club_id
		career.next_club_id += 1
		club.tactics = TacticsData.new()
		if club.club_name != club_name:
			give_style(club, rng)
			give_formation(club, career_seed)
		_fill_squad(career, club, rng)
		SquadRules.pick_best(club)
		career.clubs.append(club)
		if club.club_name == club_name:
			career.managed_club = club
	_dress(career)
	LeagueRules.build_fixtures(career, rng)
	if world == Career.PRO:
		Finance.set_up(career)
	else:
		CountyBoard.set_up(career)
		if not championship_only:
			CountyClubs.ensure(career)
	return career


## The leagues and clubs of a kind of career, before anyone has any players.
static func leagues_of(world: String) -> Array[LeagueData]:
	return ProWorld.leagues() if world == Career.PRO else CountyWorld.leagues()


static func clubs_of(world: String) -> Array[ClubData]:
	return ProWorld.clubs() if world == Career.PRO else CountyWorld.clubs()


## Close the finished season and set up the next: record it, move clubs between leagues,
## age the players, renew contracts and draw new fixtures.
static func start_next_season(career: Career) -> void:
	career.history.append(_season_record(career))
	var is_pro := career.world == Career.PRO
	var is_managed := not career.is_player_career()
	if is_managed:
		Managers.each_in_turn(career, CareerHistory.file_season.bind(career))
		Facilities.after_weeks(career, Finance.WEEKS_IN_YEAR - LeagueRules.last_round(career))
	var reputations := career.managers.map(func(m: ManagerData) -> int: return m.club.reputation)
	if is_pro:
		Finance.end_season(career)
	else:
		CountyBoard.end_season(career)
	if is_managed:
		Managers.each_in_turn(career, func() -> void:
			JobRules.judge_season(career, reputations[career.seat]))
	var next := LeagueRules.next_divisions(career)
	if not is_managed:
		Managers.each_in_turn(career, PlayerLife.retire_if_over.bind(career))
	career.season += 1
	career.current_round = 1
	career.current_day = 0
	career.decisions.clear()
	var rng := _season_rng(career)
	for club in career.clubs:
		club.division = next[club]
	if is_pro:
		for m in career.managers:
			m.talks.clear()
		ProSeason.turn_over(career, rng)
		if is_managed:
			Managers.each_in_turn(career, Scouting.new_season.bind(career))
		Finance.start_season(career)
		for i in ClubAI.PRE_SEASON_ROUNDS:
			ClubAI.do_business(career, "pre-season %d" % i, i == ClubAI.PRE_SEASON_ROUNDS - 1)
		LoanRules.between_clubs(career)
		if is_managed:
			Managers.each_in_turn(career, JobRules.season_ahead.bind(career))
	else:
		_turn_counties_over(career, rng)
		CountyBoard.start_season(career)
	Managers.new_week(career)
	if is_managed:
		for m in career.managers:
			SquadRules.replace_unavailable(m.club)
		Managers.each_in_turn(career, SeasonPreview.publish.bind(career))
		Managers.each_in_turn(career, JobRules.start_season.bind(career))
	else:
		Managers.each_playing(career, PlayerDeals.start_season.bind(career))
		SeriesRules.start_season(career)
	_dress(career)
	LeagueRules.build_fixtures(career, rng)
	if is_managed:
		Managers.each_in_turn(career, Press.new_week.bind(career))


## In a county a youngster takes the place of each player who retires, or where there are clubs the
## best of theirs.
static func _turn_counties_over(career: Career, rng: RandomNumberGenerator) -> void:
	CountyClubs.forget_unmanaged(career)
	var before := career.managers.map(func(m: ManagerData) -> Array: return m.club.squad.duplicate())
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club):
			CountyClubs.turn_over(career, club, rng)
			continue
		for i in club.squad.size():
			club.squad[i] = _a_year_older(career, club, club.squad[i], rng)
		SquadRules.pick_best(club)
	Managers.each_in_turn(career, func() -> void: _tell_of_changes(career, before[career.seat]))


## Tell the manager who has retired and who has come up in their place.
static func _tell_of_changes(career: Career, before: Array) -> void:
	var now := career.managed_club.squad
	var gone := before.filter(func(p: PlayerData) -> bool: return p not in now)
	if gone.is_empty():
		return
	var lines: Array[String] = ["Retired:"]
	for p: PlayerData in gone:
		lines.append("%s, %d" % [p.display_name, p.age])
	lines.append("\nCalled up from the clubs:")
	for p in now:
		if p not in before:
			var club := CountyClubs.club_of(career, p)
			lines.append("%s, %d, %s%s" % [p.display_name, p.age, PlayerWords.ROLE_NAMES[p.position].to_lower(),
					", %s" % club.club_name if club != null else ""])
	Inbox.post(career, Inbox.NEWS, "Your squad for %d" % career.season, "\n".join(lines), People.ASSISTANT)


## Kits for clubs, and looks for players, that have none yet. Has its own randomness, so that
## changing how looks are made up doesn't change anyone's players or fixtures. The
## professional world has too many players to save a look for each, so theirs go with their
## names (Appearance.look_of).
static func _dress(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, "looks"])
	for club in career.clubs:
		if career.world == Career.PRO:
			Appearance.assign_kits(club, rng)
		else:
			Appearance.assign(club, rng)


static func _season_record(career: Career) -> SeasonRecord:
	var record := SeasonRecord.new()
	record.season = career.season
	for number in range(1, career.leagues.size() + 1):
		record.champions.append(LeagueRules.champion(career, number))
	if career.world == Career.COUNTY:
		record.managed_championship = CountyBoard.reached(career, career.managed_club)
		record.cup_winner = ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND)
		var club_champions := ClubChampionship.winner(career, career.managed_club)
		record.club_champions = club_champions.club_name if club_champions != null else ""
		record.second_cup_winner = ChampionshipRules.winner(career, ChampionshipRules.TAILTEANN)
		for province: String in CountyWorld.PROVINCES:
			record.provincial_champions.append(ChampionshipRules.winner(career, province))
	else:
		record.cup_winner = CupRules.winner(career)
	record.managed_club = career.managed_club
	record.managed_division = career.managed_club.division
	record.managed_position = LeagueRules.position_of(career, career.managed_club)
	return record


static func _season_rng(career: Career) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season])
	return rng


## Give an AI club its own way of playing.
static func give_style(club: ClubData, rng: RandomNumberGenerator) -> void:
	# The choices added later have numbers of their own, so that a seed still makes the same career.
	var own := RandomNumberGenerator.new()
	own.seed = hash([rng.state, "style"])
	for choice in TacticsChoices.CHOICES.size():
		TacticsChoices.apply(club.tactics, choice, (rng if choice < 4 else own).randi_range(0, 2))


## Half of the AI clubs line out in something other than the traditional formation.
static func give_formation(club: ClubData, career_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career_seed, club.id, "formation"])
	if rng.randf() < 0.5:
		club.tactics.positions.assign(
				Formation.PRESETS[rng.randi_range(1, Formation.PRESETS.size() - 1)]["places"])


static func _fill_squad(career: Career, club: ClubData, rng: RandomNumberGenerator) -> void:
	for role: String in PANEL:
		for _i in PANEL[role]:
			var p := _new_player(career, club, role,
					rng.randi_range(18, PlayerGrowth.RETIRES_AT - 1), rng)
			club.squad.append(p)


static func _new_player(career: Career, club: ClubData, role: String, age: int,
		rng: RandomNumberGenerator) -> PlayerData:
	var potential := club.strength + LEVEL_EDGE + rng.randi_range(-PLAYER_SPREAD, PLAYER_SPREAD)
	var nationality := ProWorld.nationality_for(club, rng) if career.world == Career.PRO \
			else club.country
	var p := PlayerFactory.make(career, club, role, age, potential, nationality, rng)
	p.season_start_rating = SquadRules.natural_rating(p)
	if career.world == Career.PRO:
		ContractRules.sign_player(p, PlayerMarket.fair_wage(p),
				career.season + rng.randi_range(0, LONGEST_CONTRACT))
	return p


## The same player a year on, or the youngster who takes a retired player's place.
static func _a_year_older(career: Career, club: ClubData, p: PlayerData,
		rng: RandomNumberGenerator) -> PlayerData:
	if p.age + 1 >= PlayerGrowth.RETIRES_AT:
		return _new_player(career, club, p.position,
				rng.randi_range(PlayerGrowth.YOUTH_AGES.x, PlayerGrowth.YOUTH_AGES.y), rng)
	p.age += 1
	SquadLife.new_season(p)
	return p
