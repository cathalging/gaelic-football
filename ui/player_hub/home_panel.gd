extends HBoxContainer
## The front page of a Player Career: the next match and whether the player is in the team, what
## last week changed, and the table. At the end of a season, or of the career, it sums it up.

## ClubData.id of the club to manage, once they have retired.
signal job_picked(club_id: int)
signal play_requested
signal simulate_requested
signal next_season_requested
## Go through the weeks that have no match for them.
signal skip_requested
## How much of the manager's target to go for, a MatchTargets.Level.
signal aim_chosen(level: int)
## This week's training session.
signal session_requested
## The player's contract is up, and they want to see who will have them.
signal offers_requested
## Someone who has finished wants to go back to their week.
signal reopen_requested
## A page worth opening, by the name of the hub button that does.
signal page_picked(button_name: String)

## Longer names than these take a smaller size, to stay on one line.
const LONGEST_TITLE := 18
const LONGEST_SUBTITLE := 30
const NEWS_HEIGHT := 130.0
const NEWS_BESIDE_GUIDE := 60.0
const PLAY := "Play match"
const PLAY_FROM_BENCH := "Start on the bench"

var _is_waiting := false


func _ready() -> void:
	%WeekGuide.page_picked.connect(page_picked.emit)
	for button: Button in %Play.get_parent().get_children():
		button.focus_entered.connect(_explain.bind(button))
		button.mouse_entered.connect(_explain.bind(button))
	%Aim.set_options(MatchTargets.LEVEL_NAMES, true)
	%Aim.chosen.connect(func(level: int) -> void: aim_chosen.emit(level))


## What to tell somebody new this week, or null. Call before show_career().
func show_guide(week: CareerGuide.Week) -> void:
	%WeekGuide.show_week(week)


## Say what a button would do while it is pointed at or has the focus.
func _explain(button: Button) -> void:
	%ActionHelp.text = _action_text(button)


## One line about each way to go on.
func _action_text(button: Button) -> String:
	match str(button.name) if button != null else "":
		"Play":
			if %Play.text == PLAY:
				return "You control only your own player. Press pass to call for the ball."
			return "You watch until the manager brings you on, and then you play." if %Play.text == PLAY_FROM_BENCH \
					else "You aren't in the squad this week, so there is only watching to do."
		"Simulate":
			if _is_waiting or %Simulate.text == "Finish my week":
				return ""
			return "The result at once. How you do comes from your ratings." if %Play.visible \
					else "A week of training goes by, as planned on Your week."
		"Practise": return "One drill a week. Do well and you improve faster this week."
		"Skip": return "Through the weeks up to your next match."
	return ""


## `can_kick_off` = the match can be played now, which in a shared career the last person in it does.
## `can_hand_over` = somebody else at this computer still has something to do.
func show_career(career: Career, fixture: FixtureData, can_kick_off: bool,
		can_hand_over: bool = false) -> void:
	var club := SeriesRules.team_of(career)
	var is_over := PlayerLife.is_over(career)
	var must_choose := PlayerDeals.must_choose(career)
	var between_seasons := LeagueRules.is_season_over(career)
	%Jobs.visible = false
	if is_over:
		_show_career_over(career)
		_show_jobs(career)
	elif must_choose:
		%Heading.text = "Your contract is up"
		%Match.text = "Time to choose a club"
		%Detail.text = "The season can't go on until you have signed for somebody. The offers are in your inbox."
	elif between_seasons:
		_show_season_over(career)
	elif fixture != null:
		_show_match(career, fixture)
	elif SeriesRules.week(career) > 0:
		_show_series_without_me(career)
	else:
		%Heading.text = LeagueRules.round_name(career, career.current_round)
		%Match.text = "No match this week"
		%Detail.text = "%s are not involved. A week to train." % club.club_name

	_show_target(career, fixture)
	var can_go_on := not is_over and not must_choose
	var is_shared := Managers.is_shared(career)
	if is_shared and can_go_on and fixture != null:
		_add_friends(career, fixture, can_kick_off)
	%Play.visible = can_go_on and can_kick_off
	%Play.text = _play_text(career)
	%Simulate.visible = can_go_on and not between_seasons
	%Simulate.text = "Finish my week" if is_shared and not can_kick_off \
			else "Simulate" if fixture != null else "Next week"
	%Practise.visible = can_go_on \
			and (PlayerSession.can_train(career) or PlayerSession.has_trained(career))
	%Practise.disabled = PlayerSession.has_trained(career)
	%Practise.text = "Trained: %d of %d" % [career.player_life.session_score, PlayerSession.TRIES] \
			if %Practise.disabled else "Go to training"
	%NextSeason.visible = (can_go_on and between_seasons) or (is_over and Managers.is_shared(career) \
			and (can_hand_over or not PlayerLife.is_everyone_over(career)))
	%NextSeason.text = "Let the others play on" if is_over \
			else ("Ready for %d" if is_shared else "Start %d season") % (career.season + 1)
	%Choose.visible = must_choose and not is_over
	_is_waiting = is_shared and career.managers[career.seat].is_ready
	if _is_waiting:
		_show_waiting(career, fixture)
	# Long club names would push everything else off the panel at the size of a title.
	%Match.theme_type_variation = &"TitleLabel" if %Match.text.length() <= LONGEST_TITLE \
			else &"SubtitleLabel" if %Match.text.length() <= LONGEST_SUBTITLE else &"HeadingLabel"

	_explain(_first_action())
	%ActionHelp.visible = %ActionHelp.text != ""
	var news := career.player_life.last_week
	# With the guide under it there is only room for a little of the news, which scrolls.
	%NewsScroll.visible = not news.is_empty() and not is_over
	%NewsScroll.custom_minimum_size.y = NEWS_BESIDE_GUIDE if %WeekGuide.visible else NEWS_HEIGHT
	%NewsHeading.visible = %NewsScroll.visible and not %WeekGuide.visible
	%News.text = "\n".join(news)
	%Skip.visible = can_go_on and not between_seasons and fixture == null and not is_shared
	_show_standing(career)
	if SeriesRules.week(career) > 0:
		var team := SeriesRules.team_named(career,
				SeriesRules.name_of_team(career, career.controlled_player))
		var group := SeriesRules.group_of(career, team)
		%TableHeading.text = "%s Group %s" % [SeriesRules.NAME, "AB"[group]]
		%LeagueTable.show_rows(SeriesRules.table(career, group), team)
	else:
		%TableHeading.text = LeagueRules.league_of(career, club).league_name
		%LeagueTable.show_rows(LeagueRules.table(career, club.division), club)


## What the manager wants from them in the match, and how much of it they go for.
func _show_target(career: Career, fixture: FixtureData) -> void:
	var what := MatchTargets.kind(career)
	%Target.visible = fixture != null and not fixture.played and what != MatchTargets.Kind.NONE \
			and not career.managers[career.seat].is_ready
	if not %Target.visible:
		return
	var level := career.player_life.aim
	%Asked.text = "Your target: %s. %s" % [MatchTargets.text(what, MatchTargets.amount(career, level)).to_lower(),
			MatchTargets.help(what)]
	%Aim.selected = level
	%AimHelp.text = ClubManagers.aim_help(career, level)
	if %AimHelp.text == "":
		%AimHelp.text = MatchTargets.LEVEL_HELP[level]


## How they are, in a line. The You screen has all of it.
func _show_standing(career: Career) -> void:
	for child in %Facts.get_children():
		%Facts.remove_child(child)
		child.queue_free()
	%Standing.visible = not PlayerLife.is_over(career)
	var p := career.controlled_player
	for fact: Array in [["Rated", str(SquadRules.natural_rating(p))], ["Energy", "%d%%" % p.condition],
			["Form", PlayerWords.form(p)], ["Trust", "%d of 100" % p.trust]]:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", -4)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_stretch_ratio = 1.0 if fact[1].length() < 8 else 1.6
		var title := Label.new()
		title.theme_type_variation = &"SmallLabel"
		title.text = fact[0]
		column.add_child(title)
		var value := Label.new()
		value.text = fact[1]
		value.clip_text = true
		column.add_child(value)
		%Facts.add_child(column)


## This one has finished, and somebody at another computer hasn't.
func _show_waiting(career: Career, fixture: FixtureData) -> void:
	var is_retired := career.player_life.has_retired
	if not is_retired:
		%Heading.text = "You have finished your week"
		%Match.text = "Waiting for %s" % Managers.waiting_for(career)
		%Detail.text = "" if fixture == null or not fixture.played else "%s %s %s" % [
				fixture.home.club_name, LeagueRules.score_text(fixture), fixture.away.club_name]
	for button: Button in [%Play, %NextSeason, %Choose, %Skip, %Practise]:
		button.visible = false
	%Simulate.visible = not is_retired
	%Simulate.text = "Go back to my week"


## Who else has a player in the match, and who starts it.
func _add_friends(career: Career, f: FixtureData, can_kick_off: bool) -> void:
	if f.played:
		%Detail.text = "It finished %s." % LeagueRules.score_text(f)
		return
	var own := SeriesRules.team_of(career)
	var seats := Managers.playing_in(career, f)
	seats.erase(career.seat)
	var names: Array[String] = []
	Managers.each_playing(career, func() -> void:
		if career.seat in seats:
			names.append("%s (%s)" % [career.controlled_player.display_name,
					"your team" if SeriesRules.team_of(career) == own else SeriesRules.team_of(career).club_name]))
	if names.is_empty():
		return
	%Detail.text += "\n%s %s in it too. %s" % [Managers.names_text(names), "is" if names.size() == 1 else "are",
			"Everyone is ready, so you can start it." if can_kick_off \
			else "The last of you to finish the week starts it."]


## The button a controller should start on.
func focus_first() -> void:
	var button := _first_action()
	if button != null:
		button.grab_focus()


func _first_action() -> Button:
	for button: Button in [%Play, %NextSeason, %Choose, %Skip, %Simulate]:
		if button.visible:
			return button
	if %Jobs.visible:
		return %Clubs.get_child(0) as Button
	return null


## Off the pitch there is only watching to do, until they come on.
func _play_text(career: Career) -> String:
	if SeriesRules.team_of(career).squad.find(career.controlled_player) < SquadRules.STARTERS \
			and SquadLife.is_available(career.controlled_player):
		return PLAY
	return PLAY_FROM_BENCH if PlayerLife.is_in_squad(career) else "Watch match"


func _show_match(career: Career, f: FixtureData) -> void:
	var club := SeriesRules.team_of(career)
	var opponent := f.away if f.home == club else f.home
	%Heading.text = f.competition if f.division == 0 \
			else "%s: round %d of %d" % [Calendar.date_text(career, f.day), f.round_number,
			LeagueRules.league_rounds(career)]
	%Match.text = "%s v %s" % [f.home.club_name, f.away.club_name]
	var p := career.controlled_player
	var detail := PlayerLife.selection_text(career)
	if SquadLife.is_available(p) and club.squad.find(p) >= SquadRules.STARTERS:
		var short_by := PlayerLife.bar_to_clear(career, club) - SquadRules.natural_rating(p)
		detail += " The weakest %s ahead of you is rated %d, and you are %d." % [
				PlayerWords.ROLE_NAMES[p.position].to_lower(), PlayerLife.bar_to_clear(career, club),
				SquadRules.natural_rating(p)] if short_by > 0 \
				else " You are good enough. Show the manager that you are ready."
	detail += "\nTeam ratings: %s %d, %s %d." % [club.club_name, SquadRules.team_rating(club),
			opponent.club_name, SquadRules.team_rating(opponent)]
	if not %WeekGuide.visible:   # which needs the room
		detail += "\n%s" % Occasions.forecast(career, f)
	%Detail.text = detail


## The World Series goes on without them.
func _show_series_without_me(career: Career) -> void:
	var team := SeriesRules.team_named(career,
			SeriesRules.name_of_team(career, career.controlled_player))
	%Heading.text = LeagueRules.round_name(career, career.current_round)
	var f := LeagueRules.club_fixture(career, team, career.current_round)
	%Match.text = "%s v %s" % [f.home.club_name, f.away.club_name] if f != null \
			else "%s are out" % team.club_name
	%Detail.text = "You are not with %s this year. Good matches for your club are how to get there. A week to train." \
			% team.club_name


func _show_season_over(career: Career) -> void:
	var record: PlayerCareerRecord = career.player_life.records.back()
	%Heading.text = "The %d season is over" % career.season
	%Match.text = "%s came %s" % [record.club_name, PlayerWords.ordinal(record.league_position)]
	var lines: Array[String] = []
	if record.appearances == 0:
		lines.append("You didn't get a game. You are rated %d." % record.rating)
	else:
		lines.append("You played %s: %s. Your average was %.1f, and you are rated %d." % [
				"once" if record.appearances == 1 else "%d times" % record.appearances,
				PlayerWords.record_text(career.controlled_player.position == "GK", record.goals, record.points,
				record.assists, record.saves, record.clean_sheets), record.average, record.rating])
	if not record.honours.is_empty():
		lines.append("Won: %s." % ", ".join(record.honours))
	if PlayerDecisions.can_retire(career):
		lines.append("You are %d. If you have had enough, you can retire on the You screen." \
				% career.controlled_player.age)
	%Detail.text = "\n".join(lines)


## Clubs that would have them as a manager, now that they have finished playing.
func _show_jobs(career: Career) -> void:
	for old in %Clubs.get_children():
		%Clubs.remove_child(old)
		old.queue_free()
	for club in SecondCareer.clubs(career):
		var button := Button.new()
		button.custom_minimum_size.y = 64
		button.text = "Manage %s, %s in the %s league" % [club.club_name, PlayerWords.ordinal(LeagueRules.position_of(career, club)),
				LeagueRules.league_of(career, club).league_name]
		button.pressed.connect(func() -> void: job_picked.emit(club.id))
		%Clubs.add_child(button)
	%Jobs.visible = %Clubs.get_child_count() > 0


func _show_career_over(career: Career) -> void:
	var caps := PlayerLife.caps(career)
	var records := career.player_life.records
	var totals := PlayerLife.totals(career)
	var honours := 0
	var clubs := {}
	for record in records:
		honours += record.honours.size()
		clubs[record.club_name] = true
	%Heading.text = "The end of a career"
	%Match.text = "%s retires at %d" % [career.controlled_player.display_name, career.controlled_player.age]
	%Detail.text = "%s, %d matches and %s with %s%s. You won %d medals and awards. They are all on the Career screen." % [
			"One season" if records.size() == 1 else "%d seasons" % records.size(), totals.appearances,
			PlayerWords.record_text(career.controlled_player.position == "GK", totals.goals, totals.points, totals.assists,
			totals.saves, totals.clean_sheets),
			"one club" if clubs.size() == 1 else "%d clubs" % clubs.size(),
			", %d of the matches for %s" % [caps, SeriesRules.name_of_team(career, career.controlled_player)] \
			if caps > 0 else "", honours]


func _on_play_pressed() -> void:
	play_requested.emit()


func _on_simulate_pressed() -> void:
	if _is_waiting:
		reopen_requested.emit()
	else:
		simulate_requested.emit()


func _on_skip_pressed() -> void:
	skip_requested.emit()


func _on_practise_pressed() -> void:
	session_requested.emit()


func _on_next_season_pressed() -> void:
	next_season_requested.emit()


func _on_choose_pressed() -> void:
	offers_requested.emit()
