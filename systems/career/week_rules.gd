class_name WeekRules
extends RefCounted
## WeekRules — what happens when a week of a career is finished, in one step. Everyone's
## decisions for the week are in by then.
##
## Matches that already have a result keep it. The rest get an instant one.


static func finish_week(career: Career) -> void:
	var appearances: Dictionary[int, PlayerMatchStats] = {}   # by player id
	for f in career.fixtures:
		if f.round_number != career.current_round:
			continue
		if not f.played:
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed)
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
		Managers.each_in_turn(career, func() -> void:
			TransferRules.after_week(career)
			ProSeason.after_week(career)
			if is_managed:
				Scouting.after_week(career))
	else:
		CountyBoard.after_week(career)
	if is_managed:
		Managers.each_in_turn(career, func() -> void:
			JobRules.after_week(career, confidence[career.seat]))
	else:
		PlayerLife.after_week(career, appearances)
	LeagueRules.add_fixtures_after(career, career.current_round)
	Managers.each_in_turn(career, WorldNews.after_week.bind(career))
	_pick_teams(career)
	SeriesRules.after_week(career)
	Managers.new_week(career)
	career.current_round += 1
	career.current_day = Calendar.day_of_round(career.world, career.current_round)


## Add a finished match to the players' seasons, once. Only the matches of the clubs that
## people manage or play for keep the whole report, because it is most of the size of a save.
static func file_report(career: Career, f: FixtureData) -> void:
	var report: MatchReport = f.result.get("report")
	f.result.erase("report")
	f.result.erase("events")   # careers from before there were reports
	if report != null:
		SeasonStats.add_match(career.season, f.home, f.away, report)
		if career.managers.any(func(m: ManagerData) -> bool: return m.club in [f.home, f.away]) \
				or SeriesRules.team_of(career) in [f.home, f.away]:
			f.report = report


## Other clubs pick their best team for next week. A person's own is left alone, except
## that someone has to stand in for an injured player.
static func _pick_teams(career: Career) -> void:
	for club in career.clubs:
		var manager := Managers.of(career, club)
		if manager == null:
			SquadRules.pick_best(club)
			continue
		for change in SquadRules.replace_unavailable(club):
			# The message about the injury was written a moment ago, so say it there.
			for m in manager.inbox:
				if m.week == career.current_round and m.player_id == change[0].id:
					m.text += "\n\n%s comes into the team. You can change that on the Line-up screen." \
							% change[1].display_name
					break
