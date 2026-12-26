extends Tree
## A list of fixtures and results. The managed club's matches are highlighted, unless every
## match in the list is theirs.


func _ready() -> void:
	columns = 4
	set_column_expand(0, false)
	set_column_custom_minimum_width(0, 72)
	set_column_expand_ratio(1, 3)
	set_column_expand_ratio(2, 3)
	set_column_expand_ratio(3, 3)


## Show fixtures. `with_round` puts each one's round in the first column.
func show_fixtures(fixtures: Array[FixtureData], managed: ClubData, with_round: bool = false) -> void:
	clear()
	create_item()
	for f in fixtures:
		var item := create_item()
		if with_round:
			item.set_text(0, "F" if f.is_final else str(f.round_number))
		item.set_text(1, f.home.club_name)
		item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_text(2, LeagueRules.score_text(f))
		item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		item.set_text(3, f.away.club_name)
		if not with_round and (f.home == managed or f.away == managed):
			item.select(0)
