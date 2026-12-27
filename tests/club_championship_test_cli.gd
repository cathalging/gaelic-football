extends SceneTree
## Checks the clubs inside a county: how they are made, calling players up, the club championship in
## the autumn, what happens between seasons and when managers come and go, saves, and the screens.
## Run: godot --headless --fixed-fps 60 --path . -s tests/club_championship_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_clubs()
	_check_panel()
	_check_seasons()
	_check_managers()
	_check_old_save()
	await _check_screens()
	_check("every part ran to the end", _finished == 6)
	print("Club championship checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_clubs() -> void:
	var career := CareerFactory.create("Kerry", 7)
	var county := career.managed_club
	var clubs := CountyClubs.of_county(career, county)
	_check("a managed county has eight clubs, and nobody else any",
			clubs.size() == 8 and career.county_clubs.size() == 8)
	var names := {}
	var players := {}
	for club in clubs:
		names[club.club_name] = true
		names[club.short_name] = true
		for p in club.squad:
			players[p] = club
	_check("each has names of its own", names.size() == 16)
	_check("every county player is at one club", county.squad.all(func(p: PlayerData) -> bool:
		return players.has(p) and CountyClubs.club_of(career, p) == players[p]))
	_check("nobody is at two", players.size() == clubs.reduce(func(sum: int, c: ClubData) -> int:
		return sum + c.squad.size(), 0))
	_check("no professional club has any", CareerFactory.create("Glenvarra", 5, Career.PRO).county_clubs.is_empty())
	var again := CareerFactory.create("Kerry", 7)
	_check("the same career has the same clubs", CareerStore.to_text(again) == CareerStore.to_text(career))
	var weakest := CareerFactory.create("Waterford", 7)
	_check("the weakest county's clubs are weaker (%d, %d)" % [SquadRules.team_rating(weakest.county_clubs[0]),
			SquadRules.team_rating(clubs[0])],
			SquadRules.team_rating(weakest.county_clubs[0]) < SquadRules.team_rating(clubs[0]) - 20)
	_finished += 1


func _check_panel() -> void:
	var career := CareerFactory.create("Mayo", 9)
	var county := career.managed_club
	var outside := CountyClubs.best_outside(career, county, "FWD")
	_check("a club player is called up", _decide(career, DecisionRules.CALL_UP, outside.id)
			and county.squad[-1] == outside)
	_check("but not twice", not _decide(career, DecisionRules.CALL_UP, outside.id))
	_check("nor somebody from another county",
			not _decide(career, DecisionRules.CALL_UP, career.clubs[0].squad[20].id))
	while county.squad.size() < CountyClubs.LARGEST_PANEL:
		_decide(career, DecisionRules.CALL_UP, CountyClubs.best_outside(career, county, "DEF").id)
	_check("a full panel takes nobody",
			not _decide(career, DecisionRules.CALL_UP, CountyClubs.best_outside(career, county, "MID").id))
	var keeper := county.squad[0]
	_check("two goalkeepers have to stay", not _decide(career, DecisionRules.DROP_PLAYER, keeper.id))
	var starter := county.squad[10]
	_check("a starter can be let go, and somebody takes their place",
			_decide(career, DecisionRules.DROP_PLAYER, starter.id) and starter not in county.squad
			and county.squad[10] != null and CountyClubs.club_of(career, starter) != null)
	while _decide(career, DecisionRules.DROP_PLAYER, county.squad[-1].id):
		pass
	_check("a panel can't get too small", county.squad.size() == CountyClubs.SMALLEST_PANEL
			or county.squad[-1].position == "GK")
	_finished += 1


func _check_seasons() -> void:
	var career := CareerFactory.create("Sligo", 3)
	var county := career.managed_club
	var champions := {}
	for _i in 4:
		while not LeagueRules.is_season_over(career):
			var number := ClubChampionship.round_at(career, career.current_round)
			if number > 0:
				var matches := ClubChampionship.fixtures(career, county, number).size()
				if matches != [4, 4, 4, 2, 1][number - 1]:
					_check("round %d has %d matches" % [number, matches], false)
			WeekRules.finish_week(career)
		var groups := [ClubChampionship.table(career, county, 0), ClubChampionship.table(career, county, 1)]
		_check("two groups of four, everyone playing three", groups.all(func(rows: Array[LeagueRow]) -> bool:
			return rows.size() == 4 and rows.all(func(r: LeagueRow) -> bool: return r.played == 3)))
		var semis := ClubChampionship.fixtures(career, county, 4)
		var four := {}
		for f in semis:
			four[f.home] = true
			four[f.away] = true
		_check("the best two of each are in the semi-finals", four.has_all([groups[0][0].club, groups[0][1].club,
				groups[1][0].club, groups[1][1].club]))
		var champion := ClubChampionship.winner(career, county)
		champions[champion.club_name] = true
		_check("a week never goes back", _days_rise(career))
		_check("the manager hears who won", career.inbox.any(func(m: InboxMessage) -> bool:
			return m.title.begins_with(champion.club_name)))
		_check("the board only judges the county", ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND) != null)
		var copy := CareerStore.from_text(CareerStore.to_text(career))
		_check("a county player is still one player after loading",
				copy.managed_club.squad.all(func(p: PlayerData) -> bool: return p in CountyClubs.club_of(copy, p).squad))
		CareerFactory.start_next_season(career)
		_check("the champions are remembered", career.history[-1].club_champions == champion.club_name)
		_check("the clubs are still there, with full squads", career.county_clubs.size() == 8
				and career.county_clubs.all(func(c: ClubData) -> bool: return c.squad.size() == 24))
		_check("the panel is whole (%d)" % county.squad.size(), county.squad.size() >= 24
				and null not in county.squad and county.squad.all(_is_at_a_club.bind(career)))
	_finished += 1


func _is_at_a_club(p: PlayerData, career: Career) -> bool:
	var club := CountyClubs.club_of(career, p)
	return club != null and p in club.squad and p.age < PlayerGrowth.RETIRES_AT


func _days_rise(career: Career) -> bool:
	var last := -1
	for week in range(1, career.current_round + 1):
		var day := Calendar.day_of(career, week)
		if day <= last:
			return false
		last = day
	return true


func _check_managers() -> void:
	var career := CareerFactory.create("Cork", 5)
	Managers.join(career, "Ben", career.clubs.filter(func(c: ClubData) -> bool: return c.club_name == "Clare")[0])
	_check("another manager's county gets clubs too", career.county_clubs.size() == 16)
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_check("both counties have champions", career.managers.all(func(m: ManagerData) -> bool:
		return ClubChampionship.winner(career, m.club) != null))
	var clare := career.managers[1].club
	Managers.leave(career, 1)
	CareerFactory.start_next_season(career)
	_check("a county without a manager loses its clubs, and keeps its players", career.county_clubs.size() == 8
			and clare.squad.size() == 26 and clare.squad.all(func(p: PlayerData) -> bool: return p.home_club == 0))
	JobRules._move_to(career, clare)
	_check("a manager who moves finds clubs there", CountyClubs.of_county(career, clare).size() == 8)
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	CareerFactory.start_next_season(career)
	_finished += 1


## Leitrim, at the end of a season from before there were clubs.
func _check_old_save() -> void:
	var file := FileAccess.open_compressed("res://tests/saves/county_v5.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	var career := CareerStore.from_text(file.get_as_text())
	_check("a finished version 5 season goes on to the club championship", career != null
			and ClubChampionship.round_at(career, career.current_round) == 1
			and ClubChampionship.fixtures(career, career.managed_club, 1).size() == 4)
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	CareerFactory.start_next_season(career)
	_check("and then to the next season", career.current_round == 1 and career.history[-1].club_champions != "")
	_finished += 1


func _check_screens() -> void:
	var game := root.get_node("GameManager")
	var careers := root.get_node("CareerManager")
	await process_frame
	careers.new_career("Louth", 21)
	var career: Career = careers.active_career
	game.start_manager_career()
	game.open_career_hub()
	await _frames(4)
	current_scene.get_node("%TransfersButton").pressed.emit()
	await _frames(2)
	var panel := current_scene.get_node("%ClubsPanel")
	_check("the clubs have a screen in place of transfers", panel.visible)
	var before := career.managed_club.squad.size()
	panel.get_node("%Change").pressed.emit()
	await _frames(2)
	_check("a player can be called up on it", career.managed_club.squad.size() == before + 1)
	panel.get_node("%Who").select(1)
	panel.get_node("%Who").item_selected.emit(1)
	await _frames(2)
	_check("and the panel is listed", panel.get_node("%Players").get_root().get_child_count() == before + 1)
	while ClubChampionship.round_at(career, career.current_round) != 5:
		WeekRules.finish_week(career)
	careers._prepare_round()
	game.open_career_hub()
	await _frames(4)
	_check("the week of the final says who plays", " v " in current_scene.get_node("%OverviewPanel/%Match").text)
	current_scene.get_node("%TransfersButton").pressed.emit()
	current_scene.get_node("%ClubsPanel/%ChampionshipTab").pressed.emit()
	await _frames(2)
	_check("the groups are shown", current_scene.get_node("%ClubsPanel/%SecondGroup").get_root().get_child_count() == 4)
	careers.delete_save(careers.save_path)
	_finished += 1


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _decide(career: Career, kind: String, player_id: int) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, [player_id]))


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
