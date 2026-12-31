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
	_check_terms()
	_check_seasons()
	_check_managers()
	_check_old_save()
	_check_autumn()
	_check_winning_everything()
	await _check_screens()
	await _check_autumn_screens()
	_check("every part ran to the end", _finished == 10)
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


## Clubs that want their county players back.
func _check_terms() -> void:
	var career := CareerFactory.create("Derry", 23)
	var county := career.managed_club
	var asked := 0
	var tired := 0
	while career.current_round < LeagueRules.main_season_end(career):
		WeekRules.finish_week(career)
		for m in career.inbox.filter(func(m: InboxMessage) -> bool:
				return m.kind == Inbox.CLUB_REQUEST and Inbox.can_answer(m)):
			asked += 1
			var club := DecisionRules.club_by_id(career, m.club_id)
			var p := county.squad[DecisionRules.place_of(county, m.player_id)]
			var before := [club.goodwill, p.condition]
			var lets_go := asked % 2 == 0
			if not DecisionRules.apply(career, ManagerDecision.make(DecisionRules.ANSWER, county, [m.id, int(not lets_go)])) \
					or (club.goodwill > before[0]) != lets_go or (p.condition < before[1]) != lets_go:
				_check("an answer to a club counts", false)
			tired += int(lets_go)
	_check("clubs ask now and then (%d times)" % asked, asked >= 3 and asked <= 10 and tired > 0)
	var club := career.county_clubs[0]
	club.goodwill = ClubTerms.BAD - 1
	var outside := club.squad.filter(func(p: PlayerData) -> bool: return p not in county.squad)
	_check("a sore club gives nobody else", not _decide(career, DecisionRules.CALL_UP, outside[0].id))
	club.goodwill = ClubTerms.GOOD
	_check("a friendly one says more", Scouting.knowledge(career, outside[0], club)
			> Scouting.knowledge(career, outside[0], career.county_clubs[1]) - 1
			and _decide(career, DecisionRules.CALL_UP, outside[0].id))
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


## Two managers, one of whom takes a club for the autumn.
func _check_autumn() -> void:
	var career := CareerFactory.create("Tyrone", 13)
	Managers.join(career, "Ben", career.clubs.filter(func(c: ClubData) -> bool: return c.club_name == "Down")[0])
	career.seat = 0
	var county := career.managed_club
	DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SAVE_TACTICS, county, [], ["Mine"]))
	_play_to_autumn(career)
	var line_up := county.squad.duplicate()
	var m := _offer(career)
	_check("clubs want the manager for the autumn", m != null and Inbox.can_answer(m) and m.club_ids.size() == 3)
	_check("and can be turned down", _answer_as(career, 1, 3) and career.managers[1].county == null)
	_check("one is taken", _answer_as(career, 0, 1) and career.managed_club.id == m.club_ids[1]
			and Managers.county_of(career.managers[0]) == county)
	var club := career.managed_club
	_check("with the manager's tactics", club.saved_tactics.size() == 1 and county.saved_tactics.is_empty())
	_check("nobody else can have the county", Managers.problem(career, county) != "")
	_check("the club can be managed", DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SWAP_PLAYERS,
			club, [club.squad[3].id, club.squad[18].id])))
	var copy := CareerStore.from_text(CareerStore.to_text(career))
	_check("it can be saved", copy != null and copy.managed_club.id == club.id and copy.managers[0].county.id == county.id)
	_check("a save says where they are", "Tyrone Club Championship" in SaveSummary.of(career).progress)
	var picked := club.squad.slice(0, 15)
	var had_match := 0
	while not LeagueRules.is_season_over(career):
		var f := LeagueRules.club_fixture(career, career.managed_club, career.current_round)
		had_match += int(f != null)
		WeekRules.finish_week(career)
		if ClubChampionship.round_at(career, career.current_round) == 2:
			_check("the line-up is left alone", club.squad.slice(0, 15).filter(func(p: PlayerData) -> bool:
				return p in picked).size() >= 12)
			_check("the match is kept with its report", f.report != null)
	_check("they had their matches (%d)" % had_match, had_match >= 3)
	_check("the year ends back with the county", career.managed_club == county and career.managers[0].county == null
			and county.saved_tactics.size() == 1)
	_check("and the club has its own way of playing again", club.tactics.style == ClubStyles.of(club))
	_check("whose line-up is as it was", county.squad == line_up)
	CareerFactory.start_next_season(career)
	_play_to_autumn(career)
	_check("the same club asks first the year after", _offer(career).club_ids[0] == club.id)
	_finished += 1


## A manager whose club wins every match, and one whose club loses in the province.
func _check_winning_everything() -> void:
	var career := CareerFactory.create("Offaly", 17)
	for year in 2:
		_play_to_autumn(career)
		_answer_as(career, 0, 0)
		var club := career.managed_club
		var weeks := 0
		while career.managed_club == club:
			weeks += 1
			var f := LeagueRules.club_fixture(career, club, career.current_round)
			_check("week %d has a match" % weeks, f != null)
			var wins := year == 0 or weeks <= ClubChampionship.COUNTY_ROUNDS
			f.result = {"home_score": {"goals": 1, "points": 20 if (f.home == club) == wins else 5},
					"away_score": {"goals": 1, "points": 20 if (f.away == club) == wins else 5}}
			f.played = true
			if weeks == 8:
				_check("the All-Ireland semi-finals have four provinces' champions", _provinces(career).size() == 4)
				var copy := CareerStore.from_text(CareerStore.to_text(career))
				_check("clubs from elsewhere are saved", LeagueRules.club_fixture(copy, copy.managed_club,
						copy.current_round).away.squad.size() == 24)
			WeekRules.finish_week(career)
		_check("it lasts %d weeks" % weeks, weeks == [9, 6][year] and LeagueRules.is_season_over(career)
				and _days_rise(career))
		_check("the titles are kept %s" % [career.managers[0].honours.slice(-3)], career.managers[0].honours.filter(
				func(h: String) -> bool: return h.ends_with("with %s" % club.club_name)).size() == [3, 4][year])
		_check("no other clubs stay in the career", career.county_clubs.size() == 8)
		CareerFactory.start_next_season(career)
	_finished += 1


func _provinces(career: Career) -> Dictionary:
	var out := {}
	for f in ProvincialClubs.fixtures(career, 3):
		for club: ClubData in [f.home, f.away]:
			out[CountyWorld.province_of(CountyClubs.county_of(career, club))] = true
	return out


func _play_to_autumn(career: Career) -> void:
	while ClubChampionship.round_at(career, career.current_round) != 1:
		WeekRules.finish_week(career)


## The offer of a club this week, or null.
func _offer(career: Career) -> InboxMessage:
	for m in career.inbox:
		if m.kind == Inbox.AUTUMN_CLUB and m.season == career.season:
			return m
	return null


func _answer_as(career: Career, seat: int, choice: int) -> bool:
	career.seat = seat
	var done := DecisionRules.apply(career, ManagerDecision.make(DecisionRules.ANSWER, career.managed_club,
			[_offer(career).id, choice]))
	career.seat = 0
	return done


func _check_autumn_screens() -> void:
	var game := root.get_node("GameManager")
	var careers := root.get_node("CareerManager")
	careers.new_career("Antrim", 4)
	var career: Career = careers.active_career
	_play_to_autumn(career)
	careers._prepare_round()
	game.open_career_hub()
	await _frames(4)
	careers.answer_message(_offer(career).id, 0)
	await _frames(4)
	var club := career.managed_club
	_check("the hub is the club's", current_scene.get_node("%ClubName").text == club.club_name)
	_check("the match can be played", current_scene.get_node("%OverviewPanel/%Play").visible
			and club.club_name in current_scene.get_node("%OverviewPanel/%Match").text)
	for button: Button in current_scene._panels:
		button.pressed.emit()
		await _frames(2)
	careers.simulate_round()
	while career.current_round == LeagueRules.main_season_end(career) + 1:
		await process_frame
	await _frames(4)
	_check("a week goes by at the club", career.managed_club == club)
	var fixture: FixtureData = careers.managed_fixture()
	careers.watch_match()
	await _frames(4)
	current_scene._half = 2
	current_scene._match_time = 1795.0
	current_scene._set_speed(4)
	while not current_scene._full_time:
		await physics_frame
	current_scene._set_speed(1)
	_check("a club match can be watched, and counts", fixture.played and fixture.report != null)
	game.open_career_hub()
	while career.current_round == fixture.round_number:
		await process_frame
	await _frames(4)
	careers.delete_save(careers.save_path)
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
	careers.skip_autumn()
	await _frames(4)
	_check("the rest of the year can be skipped", LeagueRules.is_season_over(career)
			and current_scene.get_node("%OverviewPanel/%NextSeason").visible)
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
