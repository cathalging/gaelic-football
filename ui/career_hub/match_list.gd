extends Tree
## A list of fixtures and results.


func _ready() -> void:
	columns = 4
	set_column_expand(0, false)
	set_column_expand_ratio(1, 3)
	set_column_expand(2, false)
	set_column_custom_minimum_width(2, 176)
	set_column_expand_ratio(3, 3)


## Show matches as home, score and away, with the managed club's marked.
func show_fixtures(fixtures: Array[FixtureData], managed: ClubData) -> void:
	clear()
	create_item()
	for f in fixtures:
		var item := create_item()
		item.set_text(1, f.home.club_name)
		item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_text(2, LeagueRules.score_text(f))
		item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		item.set_text(3, f.away.club_name)
		if f.home == managed or f.away == managed:
			item.select(0)


## Show one club's season as round, opponent, score and where it is played.
func show_season(fixtures: Array[FixtureData], club: ClubData) -> void:
	clear()
	create_item()
	set_column_custom_minimum_width(0, 56)
	set_column_expand(3, false)
	set_column_custom_minimum_width(3, 100)
	for f in fixtures:
		var item := create_item()
		item.set_text(0, "F" if f.is_final else str(f.round_number))
		item.set_text(1, f.away.club_name if f.home == club else f.home.club_name)
		item.set_text(2, LeagueRules.score_text(f))
		item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		item.set_text(3, "Home" if f.home == club else "Away")
