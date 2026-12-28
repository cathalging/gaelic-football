extends VBoxContainer
## The season in numbers: the managed squad's totals, the best players in the league, and
## the report of each match the club has played.

const SQUAD_TITLES: Array[String] = ["Player", "", "Apps", "Score", "Assists", "Average"]
const RANK_TITLES: Array[String] = ["", "Player", "Club", "Apps", ""]
const RANKED := 15

var _career: Career = null
var _played: Array[FixtureData] = []   # the club's matches with a report
var _shown := 0

## Tab button → the page it opens.
@onready var _pages: Dictionary[Button, Control] = {
	%SquadTab: %Squad, %RankTab: %Ranks, %MatchTab: %Matches,
}


func _ready() -> void:
	for button in _pages:
		button.pressed.connect(_open.bind(button))
	_set_up(%Squad, SQUAD_TITLES, 0)
	_set_up(%Scorers, RANK_TITLES, 1)
	_set_up(%Rated, RANK_TITLES, 1)
	_open(%SquadTab)


func show_career(career: Career) -> void:
	_career = career
	_played.assign(LeagueRules.club_fixtures(career, career.managed_club).filter(
			func(f: FixtureData) -> bool: return f.report != null))
	_shown = _played.size() - 1
	_show_squad()
	var clubs := career.clubs if career.is_championship_only \
			else LeagueRules.rivals_of(career, career.managed_club)
	if career.is_championship_only:
		%RankTab.text = "Best in the championship"
	_show_ranks(%Scorers, SeasonStats.top_scorers(clubs, career.season, RANKED),
			func(t: PlayerSeasonStats) -> String: return "%d-%02d" % [t.goals, t.points])
	_show_ranks(%Rated, SeasonStats.top_rated(clubs, career.season, RANKED),
			func(t: PlayerSeasonStats) -> String: return "%.2f" % t.average_rating())
	_show_match()


func _open(button: Button) -> void:
	for other in _pages:
		other.button_pressed = other == button
		_pages[other].visible = other == button


func _set_up(tree: Tree, titles: Array[String], wide: int) -> void:
	tree.columns = titles.size()
	tree.column_titles_visible = true
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		if i == wide:
			tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		tree.set_column_expand(i, i == wide or titles[i] == "Club")
		tree.set_column_custom_minimum_width(i, 50 if titles[i] == "" and i == 0 else 110)
		tree.set_column_expand_ratio(i, 2 if i == wide else 1)


func _show_squad() -> void:
	%Squad.clear()
	%Squad.create_item()
	for p in _career.managed_club.squad:
		var total := SeasonStats.of(p, _career.season, _career.managed_club)
		var item: TreeItem = %Squad.create_item()
		var cells := [p.display_name, p.position, "0", "", "", ""]
		if total != null:
			cells = [p.display_name, p.position, total.appearances,
					"%d-%02d" % [total.goals, total.points], total.assists,
					"%.2f" % total.average_rating()]
		_fill(item, cells, 0)
		if p == _career.controlled_player:
			for column: int in %Squad.columns:
				item.set_custom_color(column, MatchReportView.GOOD)


func _show_ranks(tree: Tree, rows: Array[Array], value: Callable) -> void:
	tree.clear()
	tree.create_item()
	for i in rows.size():
		var p: PlayerData = rows[i][0]
		var total: PlayerSeasonStats = rows[i][1]
		var item := tree.create_item()
		_fill(item, [i + 1, p.display_name, total.club.club_name, total.appearances, value.call(total)], 1)
		if total.club == _career.managed_club:
			for column in tree.columns:
				item.set_custom_color(column, MatchReportView.GOOD)


func _fill(item: TreeItem, cells: Array, left: int) -> void:
	for i in cells.size():
		item.set_text(i, str(cells[i]))
		if i != left:
			item.set_text_alignment(i, HORIZONTAL_ALIGNMENT_CENTER)


func _show_match() -> void:
	%Report.visible = not _played.is_empty()
	%Previous.disabled = _shown <= 0
	%Next.disabled = _shown >= _played.size() - 1
	if _played.is_empty():
		%MatchName.text = "No matches played yet"
		return
	var f := _played[_shown]
	%MatchName.text = "%s %s %s%s" % [f.home.club_name, LeagueRules.score_text(f), f.away.club_name,
			MatchEnding.text(f.result)]
	%Report.show_report("", f.report, [] as Array[Color], true,
			[f.home, f.away].find(_career.managed_club))


func _step(by: int) -> void:
	_shown = clampi(_shown + by, 0, _played.size() - 1)
	_show_match()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)
