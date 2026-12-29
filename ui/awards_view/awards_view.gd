class_name AwardsView
extends VBoxContainer
## Who won what: the best team of the latest week, and the awards and team of each season, a page at a
## time. Those of the club people here belong to stand out, or in a Player Career those of the person's player.

## The rows of a team on the field, from the goalkeeper out.
const LINES: Array[int] = [1, 3, 3, 2, 3, 3]
## Anything of the person's own, as good news is in lists of players.
const OURS := Color8(122, 214, 110)

var _career: Career = null
var _pages: Array[int] = []   # seasons with awards, newest first; 0 = the latest week
var _page := 0


func _ready() -> void:
	%AwardList.set_column_clip_content(0, true)


func show_career(career: Career) -> void:
	_career = career
	var weeks := career.awards.filter(func(a: AwardRecord) -> bool: return a.kind == AwardRecord.Kind.WEEK)
	_pages.assign([0] if not weeks.is_empty() else [])
	for i in range(career.awards.size() - 1, -1, -1):
		var a := career.awards[i]
		if a.kind != AwardRecord.Kind.WEEK and a.season not in _pages:
			_pages.append(a.season)
	_page = 0
	_show_awards()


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
	if _career.is_player_career():
		return a.winner == _career.controlled_player.display_name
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


func _add_row(tree: Tree, cells: Array, is_heading: bool = false, is_ours: bool = false) -> void:
	var item := tree.create_item()
	for i in cells.size():
		item.set_text(i, str(cells[i]))
		item.set_tooltip_text(i, str(cells[i]))
		if is_heading:
			item.set_custom_color(i, get_theme_color(&"font_color", &"HeadingLabel"))
		elif is_ours:
			item.set_custom_color(i, OURS)
