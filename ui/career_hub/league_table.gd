extends Tree
## A league table. The managed club's row is highlighted.

const TITLES: Array[String] = ["", "", "P", "W", "D", "L", "+/-", "Pts"]
const NUMBER_WIDTH := 58
## Columns a compact table leaves out: won, drawn, lost.
const DETAIL_COLUMNS: Array[int] = [3, 4, 5]

## Leave some columns out, to make room for the names where the table is narrow.
@export var compact := false
## What stands over the names.
@export var names_title := "Team"

var _shown: Array[int] = []   # places in TITLES


func _ready() -> void:
	_shown.assign(range(TITLES.size()).filter(func(c: int) -> bool:
		return not (compact and c in DETAIL_COLUMNS)))
	columns = _shown.size()
	column_titles_visible = true
	for i in _shown.size():
		var c := _shown[i]
		set_column_title(i, TITLES[c] if c != 1 else names_title)
		set_column_title_alignment(i, _alignment(c))
		set_column_expand(i, c == 1)
		set_column_custom_minimum_width(i, NUMBER_WIDTH if c != 6 else NUMBER_WIDTH + 24)


func show_rows(rows: Array[LeagueRow], managed: ClubData) -> void:
	clear()
	create_item()
	for i in rows.size():
		var row := rows[i]
		var item := create_item()
		var cells := [i + 1, row.club.club_name, row.played, row.won, row.drawn, row.lost,
				"%+d" % row.difference() if row.difference() != 0 else "0", row.league_points()]
		for c in _shown.size():
			item.set_text(c, str(cells[_shown[c]]))
			item.set_text_alignment(c, _alignment(_shown[c]))
		if row.club == managed:
			item.select(0)


func _alignment(column: int) -> HorizontalAlignment:
	match column:
		0: return HORIZONTAL_ALIGNMENT_CENTER
		1: return HORIZONTAL_ALIGNMENT_LEFT
	return HORIZONTAL_ALIGNMENT_RIGHT
