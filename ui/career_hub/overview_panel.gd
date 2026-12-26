extends HBoxContainer
## The career's front page: the next match, the last results and the table. When the season
## is over it sums it up instead.

signal play_requested
signal watch_requested
signal simulate_requested
signal next_season_requested
## A sacked manager wants to see who will have them.
signal jobs_requested

const LONGEST_TITLE := 26


func show_career(career: Career, fixture: FixtureData) -> void:
	var club := career.managed_club
	if career.is_sacked:
		_show_sacked(career)
	elif LeagueRules.is_season_over(career):
		_show_season_over(career)
	elif fixture != null:
		_show_match(career, fixture)
	else:
		_show_no_match(career)
	%Play.visible = fixture != null and not career.is_sacked
	%Watch.visible = fixture != null and not career.is_sacked
	%Simulate.visible = not LeagueRules.is_season_over(career) and not career.is_sacked
	%Jobs.visible = career.is_sacked
	%Simulate.text = "Simulate" if fixture != null \
			else "Simulate %s" % LeagueRules.round_name(career, career.current_round).to_lower()
	%NextSeason.visible = LeagueRules.is_season_over(career)
	%NextSeason.text = "Start %d season" % (career.season + 1)

	# Long club names would push everything else off the panel at the size of a title.
	%Match.theme_type_variation = &"TitleLabel" if %Match.text.length() <= LONGEST_TITLE \
			else &"HeadingLabel"

	var last_round := career.current_round - 1
	%ResultsHeading.text = "%s results" % LeagueRules.round_name(career, last_round) \
			if last_round >= 1 else "Round 1"
	%ResultList.show_fixtures(LeagueRules.week_fixtures(career, maxi(last_round, 1),
			club.division), club)
	%TableHeading.text = LeagueRules.league_of(career, club).league_name
	%LeagueTable.show_rows(LeagueRules.table(career, club.division), club)


## The button a controller should start on.
func focus_first() -> void:
	for button: Button in [%Play, %NextSeason, %Simulate, %Jobs]:
		if button.visible:
			button.grab_focus()
			return


func _show_match(career: Career, f: FixtureData) -> void:
	var club := career.managed_club
	var opponent := f.away if f.home == club else f.home
	%Heading.text = f.competition if f.is_final \
			else "%s: round %d of %d" % [Calendar.date_text(career, f.day), f.round_number,
			LeagueRules.league_rounds(career)]
	%Match.text = "%s v %s" % [f.home.club_name, f.away.club_name]
	var detail := "Team ratings: %s %d, %s %d." % [club.club_name, SquadRules.team_rating(club),
			opponent.club_name, SquadRules.team_rating(opponent)]
	if career.current_round > 1 and opponent.division == club.division:
		detail += " %s are %s in the table." % [opponent.club_name,
				PlayerWords.ordinal(LeagueRules.position_of(career, opponent))]
	if f.is_final:
		detail += (" If it ends level, %s win for finishing higher." if f.division != 0 \
				else " If it ends level, %s go through as the better seed.") % f.home.club_name
	%Detail.text = detail


func _show_sacked(career: Career) -> void:
	%Heading.text = "%s have sacked you" % career.managed_club.club_name
	%Match.text = "Time for a new club"
	%Detail.text = "There are clubs that would be glad to have you. Pick one to carry on."


## The season is still going, but without the managed club.
func _show_no_match(career: Career) -> void:
	var club := career.managed_club
	var matches := LeagueRules.week_fixtures(career, career.current_round, club.division)
	var names: Array[String] = []
	for f in matches:
		names.append("%s v %s" % [f.home.club_name, f.away.club_name])
	%Heading.text = matches[0].competition if not matches.is_empty() else ""
	%Match.text = "\n".join(names)
	%Detail.text = "You finished %s in the league. " \
			% PlayerWords.ordinal(LeagueRules.position_of(career, club))
	if career.world == Career.COUNTY:
		%Detail.text += "The top two play in the final."
	elif club in CupRules.seeds(career):
		%Detail.text += "You have been knocked out of the cup."
	else:
		%Detail.text += "The champions of each top league play in the World Club Cup, with the runners-up from Ireland, Britain and North America."


func _show_season_over(career: Career) -> void:
	var club := career.managed_club
	var champion := LeagueRules.champion(career, club.division)
	%Heading.text = "The %d season is over" % career.season
	var league := LeagueRules.league_of(career, club)
	%Match.text = "%s are %s champions" % [champion.club_name, league.league_name]
	var next: int = LeagueRules.next_divisions(career)[club]
	var move := "Next season you play in %s." % LeagueRules.league(career, next).league_name
	if next == league.above:
		move = "You are promoted! " + move
	elif next == league.below:
		move = "You are relegated. " + move
	var opening := "You are the champions!" if champion == club else ""
	if league.has_final:
		var final := LeagueRules.round_fixtures(career, LeagueRules.last_round(career),
				club.division)[0]
		if LeagueRules.home_total(final) == LeagueRules.away_total(final):
			opening += " The final ended level, and %s finished higher." % champion.club_name
	var cup_winner := CupRules.winner(career)
	if cup_winner == club:
		opening += " You won the World Club Cup!"
	elif cup_winner != null:
		move += " %s won the World Club Cup." % cup_winner.club_name
	%Detail.text = ("%s You finished %s in the table. %s" % [opening,
			PlayerWords.ordinal(LeagueRules.position_of(career, club)), move]).strip_edges()


func _on_play_pressed() -> void:
	play_requested.emit()


func _on_watch_pressed() -> void:
	watch_requested.emit()


func _on_simulate_pressed() -> void:
	simulate_requested.emit()


func _on_jobs_pressed() -> void:
	jobs_requested.emit()


func _on_next_season_pressed() -> void:
	next_season_requested.emit()
