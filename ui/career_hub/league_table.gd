extends Tree
## A league table. The managed club's row is highlighted.

const TITLES: Array[String] = ["", "Team", "P", "W", "D", "L", "+/-", "Pts"]
const NUMBER_WIDTH := 58


func _ready() -> void:
	columns = TITLES.size()
	column_titles_visible = true
	for i in TITLES.size():
		set_column_title(i, TITLES[i])
		set_column_title_alignment(i, _alignment(i))
		set_column_expand(i, i == 1)
		set_column_custom_minimum_width(i, NUMBER_WIDTH if i != 6 else NUMBER_WIDTH + 24)


func show_rows(rows: Array[LeagueRow], managed: ClubData) -> void:
	clear()
	create_item()
	for i in rows.size():
		var row := rows[i]
		var item := create_item()
		var cells := [i + 1, row.club.club_name, row.played, row.won, row.drawn, row.lost,
				"%+d" % row.difference() if row.difference() != 0 else "0", row.league_points()]
		for c in cells.size():
			item.set_text(c, str(cells[c]))
			item.set_text_alignment(c, _alignment(c))
		if row.club == managed:
			item.select(0)


func _alignment(column: int) -> HorizontalAlignment:
	match column:
		0: return HORIZONTAL_ALIGNMENT_CENTER
		1: return HORIZONTAL_ALIGNMENT_LEFT
	return HORIZONTAL_ALIGNMENT_RIGHT
