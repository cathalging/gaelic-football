extends SceneTree
## Checks that teams, keepers and the referee never look alike, and that looks and kits are the
## same every time.
## Run: godot --headless --path . -s tests/looks_test_cli.gd
## Exits with code 1 if any check fails.

const CLUBS := 100

var _failures := 0


func _initialize() -> void:
	_check_match_kits()
	_check_same_every_time()
	_check_assign()
	print("Look checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Every pair of exhibition sides and of generated clubs, home and away.
func _check_match_kits() -> void:
	var clubs: Array[ClubData] = []
	for i in Appearance.EXHIBITION_SIDES.size():
		clubs.append(Appearance.exhibition_club(i))
	clubs.append_array(CareerFactory.create("Kerry", 1).clubs)
	for i in CLUBS:
		clubs.append(_club("Club %d" % i, i))
	var worst := {"teams": INF, "outfits": INF, "keepers": INF, "referee": INF, "HUD": INF}
	var changed := 0
	var pairs := 0
	for home in clubs:
		for away in clubs:
			var k := KitRules.choose(home, away)
			pairs += 1
			changed += int(k.away != away.home_kit)
			worst["teams"] = minf(worst["teams"], KitRules.kit_gap(k.home, k.away))
			worst["outfits"] = minf(worst["outfits"], KitRules.outfit_gap(k.home, k.away))
			for keeper: KitData in [k.home_keeper, k.away_keeper]:
				for team: KitData in [k.home, k.away]:
					worst["keepers"] = minf(worst["keepers"], KitRules.kit_gap(keeper, team))
			for other: KitData in [k.home, k.away, k.home_keeper, k.away_keeper]:
				worst["referee"] = minf(worst["referee"], KitRules.kit_gap(k.referee, other))
			worst["HUD"] = minf(worst["HUD"], KitRules.color_gap(k.home_label, k.away_label))
	print("%d pairings, the away team changed in %d. Closest: %s" % [pairs, changed, worst])
	_check("teams never look alike", worst["teams"] >= KitRules.CLASH)
	_check("teams differ from head to toe", worst["outfits"] >= KitRules.OUTFIT_CLASH)
	_check("keepers stand out from both teams", worst["keepers"] >= 0.15)
	_check("the referee stands out", worst["referee"] >= 0.15)
	_check("team colours in the HUD differ", worst["HUD"] >= KitRules.LABEL_CLASH)


func _check_same_every_time() -> void:
	for row in CountyWorld.COUNTIES:
		_check("%s has its own colours" % row[0], Appearance.COUNTY_KITS.has(row[0]))
	for i in 3:
		_check("exhibition side %d is always the same" % i,
				_all_fields(Appearance.exhibition_club(i)) == _all_fields(Appearance.exhibition_club(i)))
	var nobody := PlayerData.new()
	nobody.display_name = "Test Player"
	_check("a player with no look gets the same one each time",
			_all_fields(Appearance.look_of(nobody)) == _all_fields(Appearance.look_of(nobody)))
	var unnamed := ClubData.new()
	unnamed.club_name = "Test Club"
	_check("a club with no kit gets the same one each time",
			_all_fields(Appearance.home_kit_of(unnamed)) == _all_fields(Appearance.home_kit_of(unnamed)))


func _check_assign() -> void:
	var club := _club("Club", 7)
	var before := _all_fields(club)
	Appearance.assign(club, RandomNumberGenerator.new())
	_check("assigning again changes nothing", _all_fields(club) == before)
	var looks := {}
	for player in club.squad:
		looks[_all_fields(player.look)] = true
	_check("a squad all look different", looks.size() == club.squad.size())


func _club(club_name: String, rng_seed: int) -> ClubData:
	var club := ClubData.new()
	club.club_name = club_name
	for i in Appearance.SQUAD_SIZE:
		club.squad.append(PlayerData.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	Appearance.assign(club, rng)
	return club


## Every saved field of a resource, and of those inside it, as text.
func _all_fields(value: Variant) -> String:
	if value is Array:
		return str((value as Array).map(_all_fields))
	if not value is Resource:
		return var_to_str(value)
	var out := PackedStringArray()
	for p in (value as Resource).get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and p["usage"] & PROPERTY_USAGE_STORAGE:
			out.append("%s=%s" % [p["name"], _all_fields((value as Resource).get(p["name"]))])
	return "{%s}" % ", ".join(out)


func _check(what: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("FAILED: ", what)
