extends VBoxContainer
## The player's career so far, a tab at a time: what they are going for now, a line for each season and
## where they stand among the best in the world, who won the awards, and the days they won't forget.

const TABS: Array[String] = ["This season", "Every season", "Awards", "Your story"]
const MOST_AHEAD := 4

const TITLES: Array[String] = ["Season", "Club", "League", "Place", "Rated", "Apps", "Score", "Assists", "Average"]
## What a goalkeeper has in place of the score and assists.
const KEEPER_TITLES: Array[String] = ["Season", "Club", "League", "Place", "Rated", "Apps", "Saves", "Clean", "Average"]
const WIDE: Array[int] = [1, 2]
const RANKED := 20

@onready var _tabs: Array[Control] = [%NowTab, %SeasonsTab, %AwardsTab, %StoryTab]


func _ready() -> void:
	%Tabs.set_options(TABS, true)
	%Tabs.chosen.connect(_open_tab)
	_open_tab(0)
	for i in 3:
		%Moments.set_column_expand(i, i == 2)
		%Moments.set_column_clip_content(i, true)
		%Moments.set_column_custom_minimum_width(i, [90, 420, 200][i])
	_set_up(%Ranking, ["", "Player", "Club", "Average"], [1, 2])


func _open_tab(tab: int) -> void:
	for i in _tabs.size():
		_tabs[i].visible = i == tab


func show_career(career: Career) -> void:
	_show_now(career)
	_show_seasons(career)
	%AwardsTab.show_career(career)
	_show_story(career)


# ── This season ────────────────────────────────────────────────────────────────

func _show_now(career: Career) -> void:
	var life := career.player_life
	var is_playing := not PlayerLife.is_over(career)
	_empty(%Ambition)
	var want := Ambitions.now_text(career) if life.ambition_season == career.season else ""
	if want == "":
		_add_text(%Ambition, "You haven't said. The manager asks before the first matches of a season, in your inbox.")
	else:
		var note := Ambitions.progress_text(career) + "."
		if life.has_met_ambition:
			_add_goal(%Ambition, want, 1, 1, note)
		elif Ambitions.is_counted(life.ambition as Ambitions.Kind):
			_add_goal(%Ambition, want, Ambitions.done(career), life.ambition_amount, note)
		else:
			_add_text(%Ambition, "%s\n%s" % [want, note])
	_empty(%Next)
	for row in PlayerStory.ahead(career).slice(0, MOST_AHEAD if is_playing else 0):
		_add_goal(%Next, row[0], row[1], row[2], "%d of %d." % [row[1], row[2]] if row[2] > 1 else "Still to come.")
	var club := career.managed_club
	%ClubHeading.text = "Records at %s" % club.club_name
	_empty(%Records)
	for record in ClubLegends.for_position(career.controlled_player.position):
		var own := ClubLegends.own(career, club, record)
		var best := ClubLegends.amount(career, club, record)
		var is_yours := own > best
		_add_goal(%Records, "%s: %s" % [ClubLegends.NAMES[record], ClubLegends.amount_text(record, own if is_yours else best)],
				own, best, "Yours. It was %d, by %s." % [best, ClubLegends.holder(career, club, record)] if is_yours \
				else "%s. You have %d." % [ClubLegends.holder(career, club, record), own])


## Something to reach, with a bar for how much of it is done.
func _add_goal(to: Control, title: String, have: int, wanted: int, note: String) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override(&"separation", 0)
	_add_text(row, title)
	var bar := ProgressBar.new()
	bar.max_value = wanted
	bar.value = have
	bar.show_percentage = false
	bar.custom_minimum_size.y = 22
	row.add_child(bar)
	_add_text(row, note, &"SmallLabel")
	to.add_child(row)


func _add_text(to: Control, text: String, look: StringName = &"") -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = look
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to.add_child(label)


func _empty(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


# ── Your story ─────────────────────────────────────────────────────────────────

## Newest first. Seasons from before days were kept have only their medals.
func _show_story(career: Career) -> void:
	var life := career.player_life
	var tree: Tree = %Moments
	tree.clear()
	tree.create_item()
	for i in range(life.moments.size() - 1, -1, -1):
		var m := life.moments[i]
		_add_moment(tree, m.season, m.title, m.text)
	var first := life.moments[0].season if not life.moments.is_empty() else career.season + 1
	for i in range(life.records.size() - 1, -1, -1):
		var r := life.records[i]
		if r.season < first:
			for honour in r.honours:
				_add_moment(tree, r.season, honour, "With %s." % r.club_name)
	_empty(%Bests)
	for i in PlayerStory.BESTS.size():
		_add_text(%Bests, PlayerStory.BESTS[i], &"HeadingLabel")
		var memory := life.bests[i] if i < life.bests.size() else null
		if memory == null or memory.score == "":
			_add_text(%Bests, "None yet")
			continue
		_add_text(%Bests, PlayerStory.best_text(i, memory))
		_add_text(%Bests, "%s  %s  %s\n%s, %d" % [memory.club_name, memory.score, memory.rival_name,
				memory.competition, memory.season], &"SmallLabel")


func _add_moment(tree: Tree, season: int, title: String, text: String) -> void:
	var item := tree.create_item()
	for i in 3:
		item.set_text(i, [str(season), title, text][i])
		item.set_tooltip_text(i, [str(season), title, text][i])


# ── Every season ───────────────────────────────────────────────────────────────

func _show_seasons(career: Career) -> void:
	var records := career.player_life.records
	var totals := PlayerLife.totals(career)
	var caps := PlayerLife.caps(career)
	var is_keeper := career.controlled_player.position == "GK"
	_set_up(%Seasons, KEEPER_TITLES if is_keeper else TITLES, WIDE)
	%Totals.text = "%s, %s" % ["1 match" if totals.appearances == 1 else "%d matches" % totals.appearances,
			PlayerWords.record_text(is_keeper, totals.goals, totals.points, totals.assists, totals.saves,
			totals.clean_sheets)]
	if caps > 0:
		%Totals.text += ". %d for %s" % [caps, SeriesRules.name_of_team(career, career.controlled_player)]
	%Seasons.clear()
	%Seasons.create_item()
	var honours: Array[String] = []
	for i in range(records.size() - 1, -1, -1):
		var r := records[i]
		_add_row(%Seasons, [r.season, r.club_name, r.league_name, PlayerWords.ordinal(r.league_position),
				r.rating, r.appearances, r.saves if is_keeper else "%d-%02d" % [r.goals, r.points],
				r.clean_sheets if is_keeper else r.assists,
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
