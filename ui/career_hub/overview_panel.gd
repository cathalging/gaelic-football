extends HBoxContainer
## The career's front page: the next match, the last results and the table. When the season
## is over it sums it up instead.

signal play_requested
signal watch_requested
signal simulate_requested
signal next_season_requested
## Play out the rest of the year, which has no matches for the manager.
signal skip_requested
## A manager who has finished wants to go back to their week.
signal reopen_requested
## A sacked manager wants to see who will have them.
signal jobs_requested
## Something on the list of things to do before the match: the name of the hub button that opens it.
signal job_picked(button_name: String)

## Longer than this wouldn't fit on one line at the size of a title.
const LONGEST_TITLE := 14
## Energy at which a starter is worth resting.
const TIRED := 80
## As many as fit on two lines.
const MOST_JOBS := 4
## Beside the guide to the first weeks there is only room for one line.
const JOBS_BESIDE_GUIDE := 2

var _is_waiting := false


func _ready() -> void:
	%WeekGuide.page_picked.connect(job_picked.emit)
	for button: Button in %Play.get_parent().get_children():
		button.focus_entered.connect(_explain.bind(button))
		button.mouse_entered.connect(_explain.bind(button))


## What to tell somebody new this week, or null. Call before show_career().
func show_guide(week: CareerGuide.Week) -> void:
	%WeekGuide.show_week(week)


## Say what a button would do while it is pointed at or has the focus.
func _explain(button: Button) -> void:
	%ActionHelp.text = _action_text(button)


## One line about each way to go on.
func _action_text(button: Button) -> String:
	match str(button.name) if button != null else "":
		"Play": return "You control the team. Pause for tactics and substitutes."
		"Watch": return "The computer plays it. Speed it up, or pause to change things."
		"Skip": return "Straight to next season, past the rest of the autumn."
		"Simulate":
			if _is_waiting or %Simulate.text == "Finish my week":
				return ""
			return "The result at once, using your line-up and tactics." if %Play.visible \
					else "The week goes by, with everybody else's matches."
	return ""


## `can_kick_off` = the match can be played or watched now. `is_opponent_here` = if the other side
## has a manager, they are at this computer.
func show_career(career: Career, fixture: FixtureData, can_kick_off: bool,
		is_opponent_here: bool = true) -> void:
	var club := career.managed_club
	var is_shared := Managers.is_shared(career)
	var opponent := Managers.opponent_in(career, fixture, club)
	if career.is_sacked:
		_show_sacked(career)
	elif LeagueRules.is_season_over(career):
		_show_season_over(career)
	elif fixture != null:
		_show_match(career, fixture)
	else:
		_show_no_match(career)
	if opponent != null and not career.is_sacked:
		_add_meeting(Managers.name_of(career, career.managers.find(opponent)), can_kick_off, is_opponent_here)
	%Play.visible = can_kick_off
	%Watch.visible = can_kick_off
	%Simulate.visible = not LeagueRules.is_season_over(career) and not career.is_sacked
	%Jobs.visible = career.is_sacked
	%Simulate.text = "Simulate" if fixture != null \
			else "Simulate %s" % LeagueRules.round_name_in_text(career, career.current_round)
	if ClubChampionship.is_on(career) and fixture == null:
		%Simulate.text = "Simulate %s" % ClubChampionship.short_name(
				ClubChampionship.round_at(career, career.current_round)).to_lower()
	%Skip.visible = not is_shared and ClubChampionship.can_skip(career)
	if is_shared and not can_kick_off:
		%Simulate.text = "Finish my week"
	%NextSeason.visible = LeagueRules.is_season_over(career)
	%NextSeason.text = ("Ready for %d" if is_shared else "Start %d season") % (career.season + 1)

	_is_waiting = is_shared and career.managers[career.seat].is_ready
	if _is_waiting:
		_show_waiting(career, fixture)

	# Long club names, or several matches, would push everything else off the panel at the size of a title.
	%Match.theme_type_variation = &"TitleLabel" if %Match.text.length() <= LONGEST_TITLE \
			else &"" if "\n" in %Match.text else &"SubtitleLabel"

	var last_round := career.current_round - 1
	%ResultsHeading.text = _results_heading(career, last_round) if last_round >= 1 else "Round 1"
	var results := LeagueRules.followed_fixtures(career, maxi(last_round, 1), club)
	var own := results.filter(func(f: FixtureData) -> bool: return club in [f.home, f.away])
	for f: FixtureData in own:   # the manager's comes first, in sight without scrolling
		if f.cup == results[0].cup:
			results.erase(f)
			results.push_front(f)
	%ResultList.show_fixtures(results, club)
	%ResultList.visible = not %WeekGuide.visible
	%ResultsHeading.visible = %ResultList.visible or last_round >= 1
	_show_jobs(career)
	_explain(_first_action())
	%Aim.visible = club.county_id == 0 and not ClubChampionship.is_on(career)
	%Aim.text = "The board's target: %s" % (CountyBoard.championship_aim_text(club) if club.is_county \
			and career.current_round > LeagueRules.league_rounds(career) + 1 else Finance.aim_text(club).to_lower())
	%TableHeading.text = LeagueRules.competition_name(career, club) if club.county_id == 0 else "Your group"
	%LeagueTable.show_rows(LeagueRules.table_of(career, club), club)


## What is worth doing before the match, each a button that goes there.
func _show_jobs(career: Career) -> void:
	for child in %Waiting.get_children():
		%Waiting.remove_child(child)
		child.queue_free()
	if not career.is_sacked and not _is_waiting:
		for job in _jobs(career):
			var button := Button.new()
			button.theme_type_variation = &"SmallButton"
			button.text = job[1]
			button.pressed.connect(job_picked.emit.bind(job[0]))
			%Waiting.add_child(button)
	%Waiting.visible = %Waiting.get_child_count() > 0


## The name of a hub button, and what to do there, the most pressing first.
func _jobs(career: Career) -> Array[Array]:
	var out: Array[Array] = []
	var manager := career.managers[career.seat]
	var club := career.managed_club
	if manager.interview != null:
		out.append(["PressButton", "Meet the press"])
	var questions := career.inbox.filter(func(m: InboxMessage) -> bool:
		return Inbox.can_answer(m) and m.kind != Inbox.BRIEFING).size()   # nobody has to answer that one
	if questions > 0:
		out.append(["InboxButton", "Answer a question" if questions == 1 else "Answer %d questions" % questions])
	if ManManagement.can_talk_to_team(career):
		out.append(["TeamTalkButton", "Give the team talk"])
	var tired := club.squad.slice(0, SquadRules.STARTERS).filter(func(p: PlayerData) -> bool:
		return p.condition < TIRED).size()
	if tired > 0:
		out.append(["SquadButton", "%d tired in your team" % tired])
	# Things to set up once wait their turn, one at a time.
	if DressingRoom.captain(club) == null:
		out.append(["DressingRoomButton", "Pick a captain"])
	elif manager.profile == null:
		out.append(["BainisteoirButton", "Say who you are"])
	elif manager.profile.points > 0:
		out.append(["BainisteoirButton", "Improve a skill"])
	elif club.county_id == 0 and (club.staff.is_empty() or club.is_county and Backroom.levels_used(club) < Backroom.levels_allowed(club)):
		out.append(["BackroomButton", "Hire some help"])
	out = out.filter(func(job: Array) -> bool: return not %WeekGuide.opens(job[0]))
	return out.slice(0, JOBS_BESIDE_GUIDE if %WeekGuide.visible else MOST_JOBS)


## The last round, and how the managed club did in it.
func _results_heading(career: Career, last_round: int) -> String:
	var round_name := LeagueRules.round_name(career, last_round)
	var f := LeagueRules.club_fixture(career, career.managed_club, last_round)
	if f == null or not f.played:
		return "%s results" % round_name
	var margin := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	if f.away == career.managed_club:
		margin = -margin
	if margin == 0:
		var outcome := LeagueRules.outcome(f, career.managed_club)
		return "%s: you %s" % [round_name, "drew" if outcome == 0 \
				else ("won on pens" if outcome > 0 else "lost on pens")]
	return "%s: you %s by %d" % [round_name, "won" if margin > 0 else "lost", absi(margin)]


## The button a controller should start on.
func focus_first() -> void:
	_first_action().grab_focus()


func _first_action() -> Button:
	for button: Button in [%Play, %NextSeason, %Simulate, %Jobs]:
		if button.visible:
			return button
	return %Simulate


## This manager has finished, and others haven't.
func _show_waiting(career: Career, fixture: FixtureData) -> void:
	%Heading.text = "You have finished your week"
	%Match.text = "Waiting for %s" % Managers.waiting_for(career)
	%Detail.text = ""
	if fixture != null and fixture.played:
		%Detail.text = "%s %s %s%s" % [fixture.home.club_name, LeagueRules.score_text(fixture),
				fixture.away.club_name, MatchEnding.text(fixture.result)]
	for button: Button in [%Play, %Watch, %NextSeason, %Jobs]:
		button.visible = false
	%Simulate.visible = true
	%Simulate.text = "Go back to my week"


func _show_match(career: Career, f: FixtureData) -> void:
	var club := career.managed_club
	var opponent := f.away if f.home == club else f.home
	%Heading.text = "%s: %s" % [Calendar.date_text(career, f.day), f.competition] if club.county_id != 0 \
			else f.competition if f.is_final \
			else "%s: round %d of %d" % [Calendar.date_text(career, f.day), f.round_number,
			LeagueRules.league_rounds(career)]
	if Derbies.are_rivals(f.home, f.away):
		%Heading.text += ", a derby"
	%Match.text = "%s v %s" % [f.home.club_name, f.away.club_name]
	var detail := "%s\nTeam ratings: %s %d, %s %d." % [Occasions.forecast(career, f), club.club_name, SquadRules.team_rating(club),
			opponent.club_name, SquadRules.team_rating(opponent)]
	if LeagueRules.table_of(career, club)[0].played > 0 and not (f.is_final and club.county_id != 0) and opponent.division == club.division:
		detail += " %s are %s in the table." % [opponent.club_name,
				PlayerWords.ordinal(LeagueRules.position_of(career, opponent))]
	if ChampionshipRules.ending_of(f) != MatchEnding.Rule.DRAW:
		detail += " If it ends level, there is extra time and then %s." % (
				"a replay" if ChampionshipRules.can_be_replayed(f) else "penalties")
	elif f.is_final:
		detail += (" If it ends level, %s win for finishing higher." if f.division != 0 \
				else " If it ends level, %s go through as the better seed.") % f.home.club_name
	%Detail.text = detail


## The other side has a manager in this career too.
func _add_meeting(their_name: String, can_kick_off: bool, is_here: bool) -> void:
	if not is_here and can_kick_off:
		%Detail.text += " %s manages them from another computer. Press Play or Watch to ask them to play it live." % their_name
	elif can_kick_off:
		%Detail.text += " %s is ready to face you." % their_name
	else:
		%Detail.text += " %s manages them, and decides with you how to play it once you finish your week." % their_name


func _show_sacked(career: Career) -> void:
	%Heading.text = "%s have sacked you" % career.managed_club.club_name
	%Match.text = "Time for a new job"
	%Detail.text = "There are %s that would be glad to have you. Pick one to carry on." \
			% ("counties" if career.managed_club.is_county else "clubs")


## The season is still going, but without the managed club.
func _show_no_match(career: Career) -> void:
	var club := career.managed_club
	var matches := LeagueRules.seen_fixtures(career, career.current_round, club)
	var names: Array[String] = []
	for f in matches:
		names.append("%s v %s" % [f.home.club_name, f.away.club_name])
	%Heading.text = matches[0].competition if not matches.is_empty() else ""
	%Match.text = "\n".join(names)
	if ClubChampionship.is_on(career):
		%Heading.text = "%s: %s" % [Calendar.date_text(career, career.current_day), matches[0].cup \
				if not matches.is_empty() else ClubChampionship.name_in(CountyClubs.own_county(career))]
		if matches.size() != 1:
			%Match.text = ClubChampionship.short_name(ClubChampionship.round_at(career, career.current_round))
		if club.county_id != 0:
			%Detail.text = "%s are out of the championship. You are back with %s when it is over." % [
					club.club_name, CountyClubs.own_county(career).club_name]
			return
		%Detail.text = "The county season is over, and your players are with their clubs. Look out for others who could do a job for you: you can call them up on the Clubs screen."
		return
	if career.world == Career.COUNTY and matches.any(func(f: FixtureData) -> bool: return f.cup != ""):
		_show_championship(career, club, matches)
		return
	%Detail.text = "You finished %s in the league. " \
			% PlayerWords.ordinal(LeagueRules.position_of(career, club))
	if career.world == Career.COUNTY:
		%Detail.text += "The top two play in the final."
	elif club in CupRules.seeds(career):
		%Detail.text += "You have been knocked out of the cup."
	else:
		%Detail.text += "The champions of each top league play in the World Club Cup, with the runners-up from Ireland, Britain and North America."


## A week of the championship without the managed county.
func _show_championship(career: Career, club: ClubData, matches: Array[FixtureData]) -> void:
	%Heading.text = "%s: %s" % [Calendar.date_text(career, career.current_day),
			LeagueRules.round_name(career, career.current_round)]
	var cup := ChampionshipRules.cup_of(career, club)
	if career.current_round == ChampionshipRules.provincial_replay_week(career):
		%Match.text = "\n".join(matches.map(func(f: FixtureData) -> String:
			return "%s v %s" % [f.home.club_name, f.away.club_name]))
		%Detail.text = "The All-Ireland series and the Tailteann Cup start next."
		return
	if career.current_round <= ChampionshipRules.week_of(career, ChampionshipRules.PROVINCIAL_FINAL):
		var province := CountyWorld.province_of(club)
		var is_out := cup == province
		%Match.text = "Out of %s" % province if is_out else "No match this week"
		%Detail.text = "Your year isn't over. After the provinces you play in the All-Ireland series or the Tailteann Cup." \
				if is_out else "You are straight into the next round of the %s championship." % province
		return
	var is_alive := matches.any(func(f: FixtureData) -> bool: return f.cup == cup) \
			and not ChampionshipRules.is_out(career, club)
	%Match.text = "A week to rest" if is_alive else "Your championship is over"
	%Detail.text = "You are straight through to the quarter-finals of the %s." % cup if is_alive \
			else "You are out of the %s." % cup


func _show_season_over(career: Career) -> void:
	var club := career.managed_club
	var champion := LeagueRules.champion(career, club.division)
	%Heading.text = "The %d season is over" % career.season
	var league := LeagueRules.league_of(career, club)
	%Match.text = "%s are %s champions" % [champion.club_name, league.league_name]
	var next: int = LeagueRules.next_divisions(career)[club]
	var move := "Next season you play in %s%s." % ["" if club.is_county else "the ",
			LeagueRules.league(career, next).league_name]
	if next == league.above:
		move = "You are promoted! " + move
	elif next == league.below:
		move = "You are relegated. " + move
	var opening := "You are the league champions!" if champion == club else ""
	if league.has_final:
		var final := LeagueRules.round_fixtures(career, LeagueRules.league_rounds(career) + 1,
				club.division)[0]
		if LeagueRules.home_total(final) == LeagueRules.away_total(final):
			opening += " The final ended level, and %s finished higher." % champion.club_name
	if career.world == Career.COUNTY:
		var best := ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND)
		%Match.text = "%s are All-Ireland champions" % best.club_name
		opening = _championship_text(career, club, champion)
	var cup_winner := CupRules.winner(career) if career.world == Career.PRO else null
	if cup_winner == club:
		opening += " You won the World Club Cup!"
	elif cup_winner != null:
		move += " %s won the World Club Cup." % cup_winner.club_name
	%Detail.text = ("%s You finished %s in the table. %s" % [opening,
			PlayerWords.ordinal(LeagueRules.position_of(career, club)), move]).strip_edges()


## What the managed county won, and who won its division.
func _championship_text(career: Career, club: ClubData, league_champion: ClubData) -> String:
	var won: Array[String] = []
	for cup: String in [ChampionshipRules.ALL_IRELAND, ChampionshipRules.TAILTEANN, CountyWorld.province_of(club)]:
		if ChampionshipRules.winner(career, cup) == club:
			won.append("the %s" % cup if cup != CountyWorld.province_of(club) else cup)
	var league := LeagueRules.league_of(career, club).league_name
	if league_champion == club:
		won.append(league)
	if won.is_empty():
		return "%s won %s." % [league_champion.club_name, league]
	var last: String = won.pop_back()
	return "You won %s!" % (last if won.is_empty() else "%s and %s" % [", ".join(won), last])


func _on_play_pressed() -> void:
	play_requested.emit()


func _on_watch_pressed() -> void:
	watch_requested.emit()


func _on_simulate_pressed() -> void:
	if _is_waiting:
		reopen_requested.emit()
	else:
		simulate_requested.emit()


func _on_jobs_pressed() -> void:
	jobs_requested.emit()


func _on_skip_pressed() -> void:
	skip_requested.emit()


func _on_next_season_pressed() -> void:
	next_season_requested.emit()
