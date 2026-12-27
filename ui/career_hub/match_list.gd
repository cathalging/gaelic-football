extends Tree
## A list of fixtures and results.


func _ready() -> void:
	columns = 4
	set_column_expand(0, false)
	set_column_expand_ratio(1, 3)
	set_column_expand(2, false)
	set_column_custom_minimum_width(2, 176)
	set_column_expand_ratio(3, 3)


## Show matches as home, score and away, with the managed club's marked. Matches of more than one
## championship each get a heading.
func show_fixtures(fixtures: Array[FixtureData], managed: ClubData) -> void:
	clear()
	create_item()
	var cups := {}
	for f in fixtures:
		cups[f.cup] = true
	var cup := ""
	_fit_scores(fixtures)
	for f in fixtures:
		if cups.size() > 1 and f.cup != cup:
			cup = f.cup
			_add_heading(cup)
		_add_match(f, managed)


## The matches of a club championship, with a heading for each round. `fixtures` are in the order they are played.
func show_club_rounds(career: Career, fixtures: Array[FixtureData], managed: ClubData) -> void:
	clear()
	create_item()
	_fit_scores(fixtures)
	var week := 0
	for f in fixtures:
		if f.round_number != week:
			week = f.round_number
			_add_heading(ClubChampionship.SHORT_NAMES[ClubChampionship.round_at(career, week) - 1])
		_add_match(f, managed)


func _add_match(f: FixtureData, managed: ClubData) -> void:
	var item := create_item()
	item.set_text(1, f.home.club_name)
	item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	item.set_text(2, LeagueRules.score_text(f) + MatchEnding.short_text(f.result))
	item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
	item.set_text(3, f.away.club_name)
	if f.home == managed or f.away == managed:
		item.select(0)


## Leave room for how the matches ended, if any went past full time.
func _fit_scores(fixtures: Array[FixtureData]) -> void:
	var longest := 0
	for f in fixtures:
		longest = maxi(longest, MatchEnding.short_text(f.result).length())
	set_column_custom_minimum_width(2, 176 + longest * 12)


func _add_heading(text: String) -> void:
	var item := create_item()
	item.set_text(1, text)
	item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	item.set_custom_color(1, get_theme_color(&"font_color", &"HeadingLabel"))
	for i in columns:
		item.set_selectable(i, false)


## Show one club's season as round, opponent, score and where it is played.
func show_season(fixtures: Array[FixtureData], club: ClubData) -> void:
	clear()
	create_item()
	set_column_custom_minimum_width(0, 88)
	set_column_expand(3, false)
	set_column_custom_minimum_width(3, 100)
	_fit_scores(fixtures)
	for f in fixtures:
		var item := create_item()
		item.set_text(0, LeagueRules.short_round(f))
		item.set_text(1, f.away.club_name if f.home == club else f.home.club_name)
		item.set_text(2, LeagueRules.score_text(f) + MatchEnding.short_text(f.result))
		item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		item.set_text(3, "Home" if f.home == club else "Away")
