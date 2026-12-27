extends VBoxContainer
## The player's whole career so far: a line for each season, what they won, and where they stand
## among the best in the world.

const TITLES: Array[String] = ["Season", "Club", "League", "Place", "Rated", "Apps", "Score", "Assists", "Average"]
const WIDE: Array[int] = [1, 2]
const RANKED := 20


func _ready() -> void:
	_set_up(%Seasons, TITLES, WIDE)
	_set_up(%Ranking, ["", "Player", "Club", "Average"], [1, 2])


func show_career(career: Career) -> void:
	var records := career.player_life.records
	var totals := PlayerLife.totals(career)
	var caps := PlayerLife.caps(career)
	%Totals.text = "%d %s, %d-%02d, %d %s" % [totals.appearances,
			"match" if totals.appearances == 1 else "matches", totals.goals,
			totals.points, totals.assists, "assist" if totals.assists == 1 else "assists"]
	if caps > 0:
		%Totals.text += ". %d for %s" % [caps, SeriesRules.name_of_team(career, career.controlled_player)]
	%Seasons.clear()
	%Seasons.create_item()
	var honours: Array[String] = []
	for i in range(records.size() - 1, -1, -1):
		var r := records[i]
		_add_row(%Seasons, [r.season, r.club_name, r.league_name, PlayerWords.ordinal(r.league_position),
				r.rating, r.appearances, "%d-%02d" % [r.goals, r.points], r.assists,
				"%.2f" % r.average if r.appearances > 0 else ""], WIDE)
		for honour in r.honours:
			honours.append("%d  %s" % [r.season, honour])
	%HonoursList.text = "\n".join(honours) if not honours.is_empty() else "None yet"
	%Ranking.clear()
	%Ranking.create_item()
	var best := AwardRules.world_ranking(career, RANKED)
	for i in best.size():
		var latest := SeasonStats.of(best[i], career.season, TransferRules.club_of(career, best[i].id))
		var row := _add_row(%Ranking, [i + 1, best[i].display_name, latest.club.club_name,
				"%.2f" % latest.average_rating()], [1, 2])
		if best[i] == career.controlled_player:
			for column in %Ranking.columns:
				row.set_custom_color(column, MatchReportView.GOOD)


func _set_up(tree: Tree, titles: Array[String], wide: Array[int]) -> void:
	tree.columns = titles.size()
	tree.column_titles_visible = true
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_expand(i, i in wide)
		tree.set_column_custom_minimum_width(i, 110)


func _add_row(tree: Tree, cells: Array, wide: Array[int]) -> TreeItem:
	var item := tree.create_item()
	for i in cells.size():
		item.set_text(i, str(cells[i]))
		if i not in wide:
			item.set_text_alignment(i, HORIZONTAL_ALIGNMENT_CENTER)
	return item
