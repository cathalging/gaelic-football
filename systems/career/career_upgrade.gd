class_name CareerUpgrade
extends RefCounted
## CareerUpgrade — brings a career saved by an older version of the game up to date, one
## version at a time.
##
## A new field with a sensible default needs nothing here. When old saves do need changing,
## raise CareerStore.VERSION and add a step. Never change an old step.
## tests/saves/ holds a save from each version, and career_test_cli.gd loads them.


static func upgrade(career: Career, from_version: int) -> void:
	if from_version < 2:
		_to_2(career)
	if from_version < 3 and career.world == Career.PRO:
		Finance.set_up(career)   # version 3: professional clubs have money
	if from_version < 4 and career.world == Career.COUNTY:
		_to_4(career)
	if from_version < 5 and career.world == Career.COUNTY:
		CountyBoard.set_up(career)   # version 5: counties have boards
	if from_version < 6 and career.world == Career.COUNTY:
		_to_6(career)
	if from_version < 7:
		_to_7(career)
	if from_version < 8:
		_to_8(career)
	if from_version < 9:
		_to_9(career)
	if from_version < 10:
		_to_10(career)
	if from_version < 11:
		_to_11(career)
	if from_version < 12:
		_to_12(career)
	if from_version < 13:
		_to_11(career)   # version 13: Stand off was balanced again
	if from_version < 14:
		_to_14(career)


## Version 14: every team the computer runs has a style of its own.
static func _to_14(career: Career) -> void:
	for club: ClubData in career.clubs + career.county_clubs + career.series_teams:
		if not career.managers.any(func(m: ManagerData) -> bool:
				return m.player == null and club in [m.club, m.county]):
			ClubStyles.give(club)


## Version 12: players stand out from each other more, without being better or worse. A person's own
## player stays as they made them.
static func _to_12(career: Career) -> void:
	var done := {}
	for manager in career.managers:
		if manager.player != null:
			done[manager.player.id] = true
	for squad: Array in [career.free_agents] + (career.clubs + career.county_clubs + career.series_teams).map(
			func(club: ClubData) -> Array: return club.squad):
		for p: PlayerData in squad:
			if not done.has(p.id):   # some are in two squads
				done[p.id] = true
				PlayerFactory.give_standout(p)


## Version 11: the tactics to pick from were balanced again, so a team that had picked one gets what
## it is now. Raise the version and call this again if TacticsChoices' values change.
static func _to_11(career: Career) -> void:
	for club: ClubData in career.clubs + career.county_clubs + career.series_teams:
		for tactics: TacticsData in [club.tactics] + club.saved_tactics:
			if tactics != null:
				for choice in TacticsChoices.CHOICES.size():
					TacticsChoices.apply(tactics, choice, TacticsChoices.current(tactics, choice))


## Version 10: players have a jump. A county player is in two squads, and gets the same.
static func _to_10(career: Career) -> void:
	for club in career.clubs + career.county_clubs:
		for p in club.squad:
			p.jump = PlayerFactory.jump_of(p.id)


## Version 9: AI players see a tackler coming sooner and settle on the ball faster. No screen changes
## either, so every team gets what a new one has.
static func _to_9(career: Career) -> void:
	var usual := TacticsData.new()
	for club: ClubData in career.clubs + career.county_clubs + career.series_teams:
		for tactics: TacticsData in [club.tactics] + club.saved_tactics:
			if tactics != null:
				tactics.press_trigger_distance = usual.press_trigger_distance
				tactics.composure = usual.composure


## Version 8: the tactics to pick from were balanced again, so a team that had picked one gets what
## it is now, and the two half backs of All-out attack moved in.
static func _to_8(career: Career) -> void:
	for club: ClubData in career.clubs + career.county_clubs + career.series_teams:
		for tactics: TacticsData in [club.tactics] + club.saved_tactics:
			if tactics == null:
				continue
			for choice in TacticsChoices.CHOICES.size():
				TacticsChoices.apply(tactics, choice, TacticsChoices.current(tactics, choice))
			var all_out: Array[Vector2] = []
			all_out.assign(Formation.PRESETS[4]["places"])
			var before := all_out.duplicate()
			before[4] = Vector2(-375, -170)
			before[5] = Vector2(-375, 170)
			if tactics.positions == before:
				tactics.positions = all_out


## Version 7: players have a foot they kick with. A county player is in two squads, and gets the same.
static func _to_7(career: Career) -> void:
	for club in career.clubs + career.county_clubs:
		for p in club.squad:
			p.foot = PlayerFactory.foot_of(p.id)


## Version 6: the clubs of a managed county play when the county season is over.
static func _to_6(career: Career) -> void:
	var was_over := LeagueRules.is_season_over(career)
	CountyClubs.ensure(career)
	if was_over:
		LeagueRules.add_fixtures_after(career, career.current_round - 1)
		career.current_day = Calendar.day_of(career, career.current_round)


## Version 4: the county season goes on after the league, and has free weekends.
static func _to_4(career: Career) -> void:
	for f in career.fixtures:
		f.day = Calendar.day_of_round(career.world, f.round_number)
	career.current_day = Calendar.day_of_round(career.world, career.current_round)
	if career.current_round > LeagueRules.league_rounds(career) + 1:   # the season was over
		LeagueRules.add_fixtures_after(career, career.current_round - 1)


## Version 2: leagues became data, and clubs got ids. Every older career is a county one.
static func _to_2(career: Career) -> void:
	career.leagues.assign(CountyWorld.leagues())
	career.next_club_id = 1
	for club in career.clubs:
		club.id = career.next_club_id
		career.next_club_id += 1
		for p in club.squad:
			p.nationality = "Ireland"
			p.potential = PlayerGrowth.likely_potential(p)
