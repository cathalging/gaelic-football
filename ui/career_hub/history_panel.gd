extends VBoxContainer
## What there is to look back on: the manager's seasons, who won the awards, records, and past champions.

## The rows of a team on the field, from the goalkeeper out.
const LINES: Array[int] = [1, 3, 3, 2, 3, 3]
const TABS: Array[String] = ["Your seasons", "Awards", "Records", "Champions"]
const SEASON_TITLES: Array[String] = ["Season", "Team", "League", "W-D-L", "Cup"]
const SEASON_WIDTHS: Array[int] = [90, 260, 440, 110, 400]
const SERVANT_TITLES: Array[String] = ["Player", "Matches", "Scored"]
const MOST_SERVANTS := 15
## Anything of the manager's own team, as good news is in lists of players.
const OURS := Color8(122, 214, 110)

var _career: Career = null
var _pages: Array[int] = []   # seasons with awards, newest first; 0 = the latest week
var _page := 0

@onready var _tabs: Array[Control] = [%SeasonsTab, %AwardsTab, %RecordsTab, %ChampionsTab]


func _ready() -> void:
	%Tabs.set_options(TABS, true)
	%Tabs.chosen.connect(_open)
	_set_columns(%Seasons, SEASON_TITLES, SEASON_WIDTHS)
	_set_columns(%Servants, SERVANT_TITLES, [260, 100, 120])
	%AwardList.set_column_clip_content(0, true)
	_open(0)


func show_career(career: Career) -> void:
	_career = career
	_fill_seasons()
	_fill_records()
	_fill_champions()
	var weeks := career.awards.filter(func(a: AwardRecord) -> bool: return a.kind == AwardRecord.Kind.WEEK)
	_pages.assign([0] if not weeks.is_empty() else [])
	for i in range(career.awards.size() - 1, -1, -1):
		var a := career.awards[i]
		if a.kind != AwardRecord.Kind.WEEK and a.season not in _pages:
			_pages.append(a.season)
	_page = 0
	_show_awards()


func _open(tab: int) -> void:
	for i in _tabs.size():
		_tabs[i].visible = i == tab


func _set_columns(tree: Tree, titles: Array[String], widths: Array[int]) -> void:
	tree.columns = titles.size()
	tree.column_titles_visible = true
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		tree.set_column_custom_minimum_width(i, widths[i])
		tree.set_column_clip_content(i, true)


func _add_row(tree: Tree, cells: Array, is_heading: bool = false, is_ours: bool = false) -> void:
	var item := tree.create_item()
	for i in cells.size():
		item.set_text(i, str(cells[i]))
		item.set_tooltip_text(i, str(cells[i]))
		if is_heading:
			item.set_custom_color(i, get_theme_color(&"font_color", &"HeadingLabel"))
		elif is_ours:
			item.set_custom_color(i, OURS)


# ── Your seasons ───────────────────────────────────────────────────────────────

func _fill_seasons() -> void:
	var tree: Tree = %Seasons
	tree.clear()
	tree.create_item()
	var seasons := _career.managers[_career.seat].seasons
	var now := CareerHistory.this_season(_career)
	_add_season(now, true)
	var total: Array[int] = [now.won, now.drawn, now.lost]
	for i in range(seasons.size() - 1, -1, -1):
		var s := seasons[i]
		_add_season(s, false)
		total[0] += s.won
		total[1] += s.drawn
		total[2] += s.lost
	# Seasons from before all this was kept, when there was only one manager to have had them.
	var first := seasons[0].season if not seasons.is_empty() else _career.season
	for i in range(_career.history.size() - 1, -1, -1):
		var old := _career.history[i]
		if old.season < first and old.managed_club != null and _career.managers.size() == 1:
			_add_row(tree, [old.season, old.managed_club.club_name, "%s in %s" % [PlayerWords.ordinal(old.managed_position),
					_career.leagues[old.managed_division - 1].league_name]])
	var matches := total[0] + total[1] + total[2]
	%Total.text = "No matches yet." if matches == 0 else "%s in all: %d won, %d drawn and %d lost, so %d%% won." % [
			"1 match" if matches == 1 else "%d matches" % matches, total[0], total[1], total[2], roundi(100.0 * total[0] / matches)]


func _add_season(s: ManagerSeason, is_now: bool) -> void:
	_add_row(%Seasons, [s.season, s.club_name, "%s in %s" % [PlayerWords.ordinal(s.position), s.league_name],
			"%d-%d-%d" % [s.won, s.drawn, s.lost], s.cup_run.left(1).to_upper() + s.cup_run.substr(1)],
			false, is_now)
	var tip := "Tipped for %s" % PlayerWords.ordinal(s.tipped) if s.tipped > 0 else ""
	if s.best_player != "":
		_add_row(%Seasons, ["", "Best: " + s.best_player, "Top scorer: " + s.top_scorer, "", tip], false, is_now)


# ── Awards ─────────────────────────────────────────────────────────────────────

func _show_awards() -> void:
	%NoAwards.visible = _pages.is_empty()
	%AwardsBody.visible = not _pages.is_empty()
	%Stepper.visible = _pages.size() > 1
	if _pages.is_empty():
		return
	var season := _pages[_page]
	var seen: Array[AwardRecord] = []
	for a in _career.awards:
		if (a.kind == AwardRecord.Kind.WEEK) == (season == 0) and (season == 0 or a.season == season):
			seen.append(a)
	var own := CountyClubs.own_county(_career).division
	var team := seen.filter(func(a: AwardRecord) -> bool: return a.kind in [AwardRecord.Kind.WEEK, AwardRecord.Kind.TEAM])
	if team.any(func(a: AwardRecord) -> bool: return a.league == own):
		team = team.filter(func(a: AwardRecord) -> bool: return a.league == own)
	%PageName.text = "This week" if season == 0 else "%d" % season
	if season == 0 and not team.is_empty():
		%PageName.text = LeagueRules.round_name(_career, team[0].week) if team[0].season == _career.season \
				else "%d" % team[0].season
	_show_team(team.slice(0, SquadRules.STARTERS))
	var list: Tree = %AwardList
	list.clear()
	list.create_item()
	for a in seen.filter(func(b: AwardRecord) -> bool: return b.kind == AwardRecord.Kind.AWARD) \
			+ seen.filter(func(b: AwardRecord) -> bool: return b.kind == AwardRecord.Kind.MONTH):
		_add_row(list, [a.title + (": " + a.note if a.note != "" else "")], true)
		_add_row(list, ["   %s, %s" % [a.winner, a.club_name]], false, _is_ours(a))
	%AwardList.visible = season != 0


func _is_ours(a: AwardRecord) -> bool:
	return a.club_id == CountyClubs.own_county(_career).id


func _show_team(team: Array) -> void:
	for old in %Field.get_children():
		%Field.remove_child(old)
		old.queue_free()
	%TeamName.text = team[0].title if not team.is_empty() else "The team of the season is picked when it ends."
	if team.size() < SquadRules.STARTERS:
		return
	var next := 0
	for size in LINES:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override(&"separation", 10)
		for i in size:
			line.add_child(_player_box(team[next]))
			next += 1
		%Field.add_child(line)


func _player_box(a: AwardRecord) -> PanelContainer:
	var box := PanelContainer.new()
	box.theme_type_variation = &"HighlightPanel" if _is_ours(a) else &"WellPanel"
	box.custom_minimum_size = Vector2(272, 0)
	var words := VBoxContainer.new()
	words.add_theme_constant_override(&"separation", -4)
	for text: String in [a.winner, "%s, %s" % [a.club_name, a.note]]:
		var label := Label.new()
		label.text = text
		label.clip_text = true
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.theme_type_variation = &"" if words.get_child_count() == 0 else &"SmallLabel"
		words.add_child(label)
	box.add_child(words)
	return box


func _step(by: int) -> void:
	_page = wrapi(_page + by, 0, _pages.size())
	_show_awards()


# ── Records ────────────────────────────────────────────────────────────────────

func _fill_records() -> void:
	var records := _career.managers[_career.seat].records
	for old in %Matches.get_children():
		%Matches.remove_child(old)
		old.queue_free()
	for i in CareerHistory.RECORDS.size():
		var memory := records[i] if i < records.size() else null
		_add_label(CareerHistory.RECORDS[i], &"HeadingLabel")
		if memory == null or memory.score == "":
			_add_label("None yet", &"")
			continue
		_add_label("%s  %s  %s" % [memory.club_name, memory.score, memory.rival_name], &"")
		_add_label("%s, %d" % [memory.competition, memory.season], &"SmallLabel")
	var against := Derbies.record_text(_career.managers[_career.seat])
	if against != "":
		_add_label("Derbies", &"HeadingLabel")
		_add_label(against, &"")
	var servants := CareerHistory.servants(_career)
	servants.sort_custom(func(a: Servant, b: Servant) -> bool:
		return a.appearances > b.appearances if a.appearances != b.appearances else a.scored() > b.scored())
	var tree: Tree = %Servants
	tree.clear()
	tree.create_item()
	for servant in servants.slice(0, MOST_SERVANTS):
		_add_row(tree, [servant.player_name, servant.appearances, "%d-%02d" % [servant.goals, servant.points]])
	servants.sort_custom(func(a: Servant, b: Servant) -> bool:
		return a.scored() > b.scored() if a.scored() != b.scored() else a.player_id < b.player_id)
	%BestScorer.text = "Nobody has scored for you yet." if servants.is_empty() or servants[0].scored() == 0 \
			else "Nobody has scored more for you than %s: %d-%02d." % [servants[0].player_name, servants[0].goals, servants[0].points]


func _add_label(text: String, look: StringName) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = look
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Matches.add_child(label)


# ── Champions ──────────────────────────────────────────────────────────────────

func _fill_champions() -> void:
	var tree: Tree = %Champions
	tree.clear()
	tree.create_item()
	%NoChampions.visible = _career.history.is_empty()
	var is_county := _career.world == Career.COUNTY
	for i in range(_career.history.size() - 1, -1, -1):
		var old := _career.history[i]
		_add_row(tree, [old.season], true)
		_add_champion("All-Ireland" if is_county else "World Club Cup", old.cup_winner)
		_add_champion("Tailteann Cup", old.second_cup_winner)
		for j in old.provincial_champions.size():
			_add_champion(CountyWorld.PROVINCES.keys()[j], old.provincial_champions[j])
		for j in old.champions.size():
			_add_champion(_career.leagues[j].league_name, old.champions[j])
		if old.club_champions != "":
			_add_row(tree, ["   County clubs", old.club_champions])


func _add_champion(title: String, club: ClubData) -> void:
	if club != null:
		_add_row(%Champions, ["   " + title, club.club_name], false, club == CountyClubs.own_county(_career))
