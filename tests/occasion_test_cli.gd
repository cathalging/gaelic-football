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


## The same match in every ground must play out the same.
func _check_changes_nothing() -> void:
	var places: Array[PackedVector2Array] = []
	for ground: int in MatchOccasion.Ground.values():
		var config := MatchConfig.new()
		config.home_club = Appearance.exhibition_club(0)
		config.away_club = Appearance.exhibition_club(1)
		config.match_seed = SEED
		config.occasion = MatchOccasion.new()
		config.occasion.ground = ground as MatchOccasion.Ground
		_game.start_match(config)
		await process_frame
		await process_frame
		for i in STEPS:
			await physics_frame
		var where := PackedVector2Array([current_scene._ball.global_position])
		for p in current_scene._all_players():
			where.append(p.global_position)
		places.append(where)
	_check("a match is the same in every ground", places.all(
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
