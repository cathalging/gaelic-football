extends HBoxContainer
## The career's front page: the next match, the last results and the table. When the season
## is over it sums it up instead.

signal play_requested
signal watch_requested
signal simulate_requested
signal next_season_requested

const LONGEST_TITLE := 26


func show_career(career: Career, fixture: FixtureData) -> void:
	var club := career.managed_club
	if LeagueRules.is_season_over(career):
		_show_season_over(career)
	elif fixture != null:
		_show_match(career, fixture)
	else:
		_show_missed_final(career)
	%Play.visible = fixture != null
	%Watch.visible = fixture != null
	%Simulate.visible = not LeagueRules.is_season_over(career)
	%Simulate.text = "Simulate" if fixture != null else "Simulate final"
	%NextSeason.visible = LeagueRules.is_season_over(career)
	%NextSeason.text = "Start %d season" % (career.season + 1)

	# Long club names would push everything else off the panel at the size of a title.
	%Match.theme_type_variation = &"TitleLabel" if %Match.text.length() <= LONGEST_TITLE \
			else &"HeadingLabel"

	var last_round := career.current_round - 1
	%ResultsHeading.text = "%s results" % LeagueRules.round_name(career, last_round) \
			if last_round >= 1 else "Round 1"
	%ResultList.show_fixtures(LeagueRules.round_fixtures(career, maxi(last_round, 1),
			club.division), club)
	%TableHeading.text = LeagueRules.league_of(career, club).league_name
	%LeagueTable.show_rows(LeagueRules.table(career, club.division), club)


## The button a controller should start on.
func focus_first() -> void:
	for button: Button in [%Play, %NextSeason, %Simulate]:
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
	if career.current_round > 1:
		detail += " %s are %s in the table." % [opponent.club_name,
				_ordinal(LeagueRules.position_of(career, opponent))]
	if f.is_final:
		detail += " If it ends level, %s win for finishing higher." % f.home.club_name
	%Detail.text = detail


func _show_missed_final(career: Career) -> void:
	var f := LeagueRules.round_fixtures(career, career.current_round,
			career.managed_club.division)[0]
	%Heading.text = f.competition
	%Match.text = "%s v %s" % [f.home.club_name, f.away.club_name]
	%Detail.text = "%s finished %s, so you are not in the final. The top two play in it." % [
		career.managed_club.club_name,
		_ordinal(LeagueRules.position_of(career, career.managed_club)),
	]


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
	%Detail.text = ("%s You finished %s in the table. %s" % [opening,
			_ordinal(LeagueRules.position_of(career, club)), move]).strip_edges()


func _ordinal(n: int) -> String:
	return str(n) + ({1: "st", 2: "nd", 3: "rd"}.get(n, "th") as String)


func _on_play_pressed() -> void:
	play_requested.emit()


func _on_watch_pressed() -> void:
	watch_requested.emit()


func _on_simulate_pressed() -> void:
	simulate_requested.emit()


func _on_next_season_pressed() -> void:
	next_season_requested.emit()
