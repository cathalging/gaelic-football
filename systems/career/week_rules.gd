class_name WeekRules
extends RefCounted
## WeekRules — what happens when a week of a career is finished, in one step. Everyone's
## decisions for the week are in by then.
##
## Matches that already have a result keep it. The rest get an instant one.


static func finish_week(career: Career) -> void:
	if career.is_championship_only:
		QuickChampionship.finish_round(career)
		return
	var appearances: Dictionary[int, PlayerMatchStats] = {}   # by player id
	for f in career.fixtures:
		if f.round_number != career.current_round:
			continue
		if not f.played:
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed,
					ChampionshipRules.ending_of(f))
			f.played = true
		var report: MatchReport = f.result.get("report", f.report)
		if report != null:
			for s in report.players:
				appearances[s.player_id] = s
		file_report(career, f)
	Managers.each_in_turn(career, Inbox.after_week.bind(career))
	SquadLife.after_week(career, appearances)
	var is_managed := not career.is_player_career()
	var confidence := career.managers.map(func(m: ManagerData) -> int:
		return m.club.board_confidence)
	if career.world == Career.PRO:
		Finance.after_week(career)
		if TransferRules.is_window_open(career):
			ClubAI.do_business(career, "week",
					TransferRules.is_window_open_in(career.current_round + 1))
			LoanRules.between_clubs(career)
		EarlyDeals.after_week(career)
		Managers.each_in_turn(career, func() -> void:
			TransferRules.after_week(career)
			ProSeason.after_week(career)
			if is_managed:
				Scouting.after_week(career))
	else:
		CountyBoard.after_week(career)
	if is_managed:
		Facilities.after_weeks(career)
		ClubBuilders.after_week(career)
		Managers.each_in_turn(career, FallingOut.after_week.bind(career))
		if career.world == Career.PRO and career.current_round + 1 == TransferRules.WINDOWS[1][0]:
			FallingOut.unsettle(career)
		Managers.each_in_turn(career, func() -> void:
			Bainisteoir.after_week(career)
			CareerHistory.after_week(career)
			Derbies.after_week(career)
			JobRules.after_week(career, confidence[career.seat]))
		SeasonAwards.after_week(career, appearances)
	else:
		SeasonAwards.teams_of_the_week(career, appearances)
		Managers.each_playing(career, PlayerLife.after_week.bind(career, appearances))
		ClubManagers.after_week(career)
	LeagueRules.add_fixtures_after(career, career.current_round)
	Managers.each_in_turn(career, func() -> void:
		WorldNews.after_week(career)
		ClubChampionship.after_week(career)
		ClubTerms.after_week(career))
	_pick_teams(career)
	SeriesRules.after_week(career)
	if career.current_round == LeagueRules.last_round(career):
		Managers.each_in_turn(career, AutumnClub.go_home.bind(career))
	if not is_managed:   # other clubs have done their business
		Managers.each_playing(career, PlayerCircle.catch_up.bind(career))
	Managers.new_week(career)
	career.current_round += 1
	career.current_day = Calendar.day_of(career, career.current_round)
	if is_managed:
		Managers.each_in_turn(career, func() -> void:
			ManManagement.new_week(career)
			Press.new_week(career)
			Delegation.new_week(career)
			Mail.new_week(career))


## Add a finished match to the players' seasons, once. Only the matches of the clubs that
## people manage or play for keep the whole report, because it is most of the size of a save.
static func file_report(career: Career, f: FixtureData) -> void:
	var report: MatchReport = f.result.get("report")
	f.result.erase("report")
	f.result.erase("events")   # careers from before there were reports
	if report != null:
		var teams: Array[ClubData] = []
		Managers.each_in_turn(career, func() -> void: teams.append(SeriesRules.team_of(career)))
		SeasonStats.add_match(career.season, f.home, f.away, report)
		if f.home in teams or f.away in teams:
			f.report = report


## Other clubs pick their best team for next week. A person's own is left alone, except
## that someone has to stand in for an injured player.
static func _pick_teams(career: Career) -> void:
	var clubs_play := ClubChampionship.round_at(career, career.current_round + 1) > 0
	for club in career.clubs + career.county_clubs:
		if club.county_id != 0 and not clubs_play:
			continue
		if not Managers.is_run_by_a_person(career, club):
			SquadRules.pick_best(club)
			continue
		if ClubChampionship.is_on(career) and club.county_id == 0:
			continue   # no matches to be ready for
		for change in SquadRules.replace_unavailable(club):
			Inbox.team_news(career, club, "%s comes in" % change[1].display_name,
					"%s takes the place of %s in the team. You can change that on the Line-up screen." % [
					change[1].display_name, change[0].display_name])
