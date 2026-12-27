extends SceneTree
## Checks the grounds, crowds and occasions of matches, and that none of it changes a match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/occasion_test_cli.gd
## Exits with code 1 if any check fails.

const SEED := 4242
const STEPS := 900

var _failures := 0
var _game: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_check_fixtures()
	_check_exhibitions()
	_check_weather()
	await _check_changes_nothing()
	print("Occasion checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_fixtures() -> void:
	var career := Career.new()
	var strong := _club("Kerry", 78)
	var weak := _club("Waterford", 34)
	var league := _fixture(weak, strong, "Division 4", "")
	var small := Occasions.for_fixture(career, league)
	_check("a weak county plays at a parish ground", small.ground == MatchOccasion.Ground.PARISH
			and not small.is_final and small.place.begins_with("Waterford"))
	_check("the same match is always the same occasion",
			var_to_str(small) == var_to_str(Occasions.for_fixture(career, league)))
	var home := Occasions.for_fixture(career, _fixture(strong, weak, "Division 1", ""))
	_check("a strong one at a county ground, with a home crowd",
			home.ground == MatchOccasion.Ground.COUNTY and home.away_share < 0.4)
	var semi := Occasions.for_fixture(career, _fixture(strong, weak, "All-Ireland semi-final", "All-Ireland"))
	_check("an All-Ireland semi-final is at the national stadium but is no final",
			semi.ground == MatchOccasion.Ground.NATIONAL and not semi.is_final)
	var final := Occasions.for_fixture(career, _fixture(strong, weak, "All-Ireland final", "All-Ireland"))
	_check("the final sells out (%d)" % final.attendance, final.is_final and final.away_share == 0.5
			and final.attendance > 70000 and final.place == Occasions.NATIONAL_PLACE)
	var province := Occasions.for_fixture(career, _fixture(strong, weak, "Munster final", "Munster"))
	_check("a provincial final is on neutral ground", province.is_final
			and province.ground == MatchOccasion.Ground.COUNTY and province.away_share == 0.5)
	var quarter := Occasions.for_fixture(career, _fixture(strong, weak, "All-Ireland quarter-final", "All-Ireland"))
	_check("a quarter-final is no final", not quarter.is_final)
	var replay := Occasions.for_fixture(career, _fixture(strong, weak, "All-Ireland final replay", "All-Ireland"))
	_check("but a replay of one is", replay.is_final and replay.ground == MatchOccasion.Ground.NATIONAL)
	var club := Occasions.for_fixture(career, _fixture(strong, weak, "Kerry Club Championship round 1", "Kerry Club Championship"))
	_check("clubs play on a parish field, however good they are", club.ground == MatchOccasion.Ground.PARISH)
	var title := Occasions.for_fixture(career, _fixture(strong, weak, "Kerry Club Championship final", "Kerry Club Championship"))
	_check("and for the county title at the county's ground", title.is_final and title.place == "Kerry County Grounds")
	var club_final := Occasions.for_fixture(career, _fixture(strong, weak, "All-Ireland Club Championship final", "All-Ireland Club Championship"))
	_check("the All-Ireland club final is at the national stadium, not full", club_final.filled < 0.7
			and club_final.ground == MatchOccasion.Ground.NATIONAL)
	_check("numbers read well", Occasions.with_commas(82300) == "82,300"
			and Occasions.with_commas(950) == "950")


func _check_exhibitions() -> void:
	var seen := {}
	for i in 60:
		var o := Occasions.exhibition(_club("Glenvarra", 50), i)
		seen[o.ground] = true
		if o.filled < 0.3 or o.filled > 1.0 or o.attendance <= 0 \
				or o.attendance > Occasions.CAPACITY[o.ground]:
			_check("a sensible attendance (%d)" % o.attendance, false)
	_check("Quick Play visits every ground", seen.size() == MatchOccasion.Ground.size())


func _check_weather() -> void:
	var kerry := _club("Kerry", 78)
	kerry.country = "Ireland"
	var rng := RandomNumberGenerator.new()
	var winter := {}
	var summer := {}
	var evenings := 0
	for i in 400:
		for month: int in [1, 7]:
			var o := MatchOccasion.new()
			WeatherRules.settle(o, "Ireland", month, rng)
			var seen: Dictionary = winter if month == 1 else summer
			seen[o.weather] = seen.get(o.weather, 0) + 1
			evenings += int(o.is_evening)
	_check("every weather in an Irish winter (%s)" % [winter], winter.size() == MatchOccasion.Weather.size())
	_check("a better summer (%s)" % [summer], summer[MatchOccasion.Weather.CLEAR] > winter[MatchOccasion.Weather.CLEAR]
			and not summer.has(MatchOccasion.Weather.FROST))
	_check("some matches under lights (%d%%)" % (evenings / 8), evenings > 160 and evenings < 320)
	for month in range(1, 13):
		for country: String in ["Ireland", "Britain", "Europe", "North America", "Australia", "Mars"]:
			var sum: float = WeatherRules._chances(country, month).reduce(func(a: float, b: float) -> float: return a + b)
			if not is_equal_approx(sum, 1.0):
				_check("chances in %s in month %d add up (%f)" % [country, month, sum], false)
	var final := MatchOccasion.new()
	final.is_final = true
	var parish := MatchOccasion.new()
	parish.ground = MatchOccasion.Ground.PARISH
	var ever := false
	for i in 50:
		for o: MatchOccasion in [final, parish]:
			WeatherRules.settle(o, "Ireland", 2, rng)
			ever = ever or o.is_evening
	_check("never a final or a parish match in the dark", not ever)


## The same match in every ground and weather must play out the same.
func _check_changes_nothing() -> void:
	var places: Array[PackedVector2Array] = []
	for weather: int in MatchOccasion.Weather.values():
		var config := MatchConfig.new()
		config.home_club = Appearance.exhibition_club(0)
		config.away_club = Appearance.exhibition_club(1)
		config.match_seed = SEED
		config.occasion = MatchOccasion.new()
		config.occasion.ground = weather % MatchOccasion.Ground.size() as MatchOccasion.Ground
		config.occasion.weather = weather as MatchOccasion.Weather
		config.occasion.is_evening = weather % 2 == 1
		_game.start_match(config)
		await process_frame
		await process_frame
		for i in STEPS:
			await physics_frame
		var where := PackedVector2Array([current_scene._ball.global_position])
		for p in current_scene._all_players():
			where.append(p.global_position)
		places.append(where)
	_check("a match is the same in every ground and weather", places.all(
			func(where: PackedVector2Array) -> bool: return where == places[0]))


func _club(club_name: String, strength: int) -> ClubData:
	var club := ClubData.new()
	club.club_name = club_name
	club.strength = strength
	club.is_county = true
	return club


func _fixture(home: ClubData, away: ClubData, competition: String, cup: String) -> FixtureData:
	var f := FixtureData.new()
	f.home = home
	f.away = away
	f.competition = competition
	f.cup = cup
	f.match_seed = SEED
	return f


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
