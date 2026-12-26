class_name WeekRules
extends RefCounted
## WeekRules — what happens when a week of a career is finished, in one step. Everyone's
## decisions for the week are in by then.
##
## Matches that already have a result keep it. The rest get an instant one.


static func finish_week(career: Career) -> void:
	for f in career.fixtures:
		if f.round_number == career.current_round and not f.played:
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed)
			f.played = true
		f.result.erase("events")   # not shown anywhere, and most of the size of a save
	Inbox.after_week(career)
	SquadLife.after_week(career)
	LeagueRules.add_fixtures_after(career, career.current_round)
	_pick_teams(career)
	career.current_round += 1
	career.current_day = Calendar.day_of_round(career.current_round)


## Other clubs pick their best team for next week. The manager's own is left alone, except
## that someone has to stand in for an injured player.
static func _pick_teams(career: Career) -> void:
	for club in career.clubs:
		if club != career.managed_club:
			SquadRules.pick_best(club)
			continue
		for change in SquadRules.replace_unavailable(club):
			# The message about the injury was written a moment ago, so say it there.
			for m in career.inbox:
				if m.week == career.current_round and m.player_id == change[0].id:
					m.text += "\n\n%s comes into the team. You can change that on the Line-up screen." \
							% change[1].display_name
					break
