class_name MatchReportView
extends VBoxContainer
## A match report: both teams' players with their ratings, the scores as they came and the
## team totals. Shown at full time, in the match menu and in the career hub.

const TITLES: Array[String] = ["", "", "Score", "Rating"]
## Name, and the numbers in PlayerMatchStats to add up for each team.
const TOTALS: Array[Array] = [
	["Two-pointers", &"two_pointers"], ["Shots", &"shots"], ["Passes", &"passes"], ["Tackles won", &"tackles"],
	["Interceptions", &"interceptions"], ["High catches", &"catches"], ["Saves", &"saves"],
	["Fouls", &"fouls"],
]
const GOOD_RATING := 7.5
const POOR_RATING := 5.5
const GOOD := Color8(140, 224, 120)
const POOR := Color8(240, 130, 110)


func _ready() -> void:
	%Page.set_options(["Players and scores", "How tactics worked"] as Array[String], true)
	%Page.selected = 0
	%Page.chosen.connect(_open_page)
	for tree: Tree in [%Home, %Away]:
		tree.columns = TITLES.size()
		tree.column_titles_visible = true
		for i in TITLES.size():
			tree.set_column_title(i, TITLES[i])
			tree.set_column_expand(i, i == 1)
			tree.set_column_custom_minimum_width(i, [44, 0, 84, 92][i])
	%Events.columns = 2
	%Events.set_column_expand(0, false)
	%Events.set_column_custom_minimum_width(0, 56)


## `heading` is the score line, or "" to leave it out. `colors` are the teams' own, or empty.
## `team` is the side of whoever reads it, 0 for home, or -1.
func show_report(heading: String, report: MatchReport, colors: Array[Color] = [], is_over: bool = true,
		team: int = -1) -> void:
	%Page.visible = TacticsReview.has_numbers(report)
	if %Page.visible:
		%Tactics.show_report(report, team)
	else:
		%Page.selected = 0
	_open_page(%Page.selected)
	%Heading.text = heading
	%Heading.visible = heading != ""
	_show_players(%Home, report, 0)
	_show_players(%Away, report, 1)
	_show_totals(report)
	_show_events(report, colors)
	var best := report.player_of_the_match()
	%Best.text = "%s: %s, %.1f" % ["Player of the match" if is_over else "Best so far",
			best.player_name, best.rating] \
			if best != null and best.minutes > 0 else ""


func _open_page(page: int) -> void:
	%Columns.visible = page == 0
	%Tactics.visible = page == 1


func _show_players(tree: Tree, report: MatchReport, team: int) -> void:
	tree.clear()
	tree.create_item()
	for s in report.of_team(team):
		var item := tree.create_item()
		item.set_text(0, str(s.shirt))
		item.set_text(1, s.player_name if s.came_on == 0 else "%s (%d')" % [short_name(s.player_name), s.came_on])
		for card in s.cards:   # the last one says it all
			item.set_icon(1, MatchSprites.card(MatchOfficial.CARD_COLORS[card]))
			item.set_icon_max_width(1, 14)
		if s.injury_weeks > 0:
			item.set_text(1, item.get_text(1) + ", hurt")
		if s.goals + s.points > 0:
			item.set_text(2, "%d-%02d" % [s.goals, s.points])
		item.set_text(3, "%.1f" % s.rating)
		if s.rating >= GOOD_RATING:
			item.set_custom_color(3, GOOD)
		elif s.rating <= POOR_RATING:
			item.set_custom_color(3, POOR)
		for column in [0, 2, 3]:
			item.set_text_alignment(column, HORIZONTAL_ALIGNMENT_CENTER)


func _show_totals(report: MatchReport) -> void:
	for child in %Totals.get_children():
		child.queue_free()
	_add_total("%d%%" % report.home_possession, "Possession", "%d%%" % (100 - report.home_possession))
	for row in TOTALS:
		_add_total(str(report.total(0, row[1])), row[0], str(report.total(1, row[1])))


func _add_total(home: String, title: String, away: String) -> void:
	for text: String in [home, title, away]:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if text == title:
			label.theme_type_variation = &"SmallLabel"
			label.size_flags_stretch_ratio = 2.0
		%Totals.add_child(label)


func _show_events(report: MatchReport, colors: Array[Color]) -> void:
	%Events.clear()
	%Events.create_item()
	var last: TreeItem = null
	for event in report.events:
		last = %Events.create_item()
		last.set_text(0, "%d'" % event.minute)
		last.set_text(1, _describe(event))
		if colors.size() == 2:
			last.set_custom_color(1, colors[event.team])
	if last != null:
		%Events.scroll_to_item(last)


func _describe(event: MatchEvent) -> String:
	match event.kind:
		MatchEvent.Kind.GOAL: return "GOAL  %s" % event.player_name
		MatchEvent.Kind.TWO_POINTS: return "2 points  %s" % event.player_name
		MatchEvent.Kind.POINT: return "Point  %s" % event.player_name
		MatchEvent.Kind.YELLOW_CARD: return "Yellow card  %s" % event.player_name
		MatchEvent.Kind.BLACK_CARD: return "Black card  %s" % event.player_name
		MatchEvent.Kind.RED_CARD: return "RED CARD  %s" % event.player_name
		MatchEvent.Kind.INJURY: return "Hurt  %s" % event.player_name
	return "On %s, off %s" % [short_name(event.player_name), short_name(event.other_name)]


## "S. Murphy", for where a full name doesn't fit.
static func short_name(full_name: String) -> String:
	if full_name.begins_with("No. "):
		return full_name   # nobody made up a name for them
	return "%s. %s" % [full_name.left(1), full_name.get_slice(" ", 1)] if " " in full_name else full_name
