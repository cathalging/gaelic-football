extends HBoxContainer
## The team to play next: who is likely to line out, how they have been going, and where they are stronger or weaker.

signal practice_wanted

const LINES: Array[String] = ["In goal", "Backs", "Midfield", "Forwards"]
const GOOD := Color8(122, 214, 110)
const BAD := Color8(255, 120, 100)
const LAST_MATCHES := 3
## The widest a player's box can be, and a row of them.
const BOX := 262
const ROW := 860


func show_career(career: Career) -> void:
	var club := career.managed_club
	var rival := ManManagement.rival_of(career)
	%Nobody.visible = rival == null
	%Team.visible = rival != null
	%About.visible = rival != null
	if rival == null:
		return
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	%Name.text = "%s, %s" % [rival.club_name, "at home" if f.home == club else "away"]
	%Where.text = "%s  %s%s" % [Occasions.forecast(career, f), Mail.strength_text(
			SquadRules.team_rating(rival) - SquadRules.team_rating(club)), Mail.missing(rival)]
	%Where.text += "\n" + ClubBuilders.about(rival)
	var is_secret := Managers.is_run_by_a_person(career, rival)
	%Secret.visible = is_secret
	%Field.visible = not is_secret
	%Style.text = "Another person picks this team, so its plans are its own." if is_secret \
			else Mail.style_of(rival.tactics)
	%Practise.visible = not is_secret
	_show_lines(club, rival)
	_show_results(career, rival)
	if not is_secret:
		_show_field(career, rival)


func _show_lines(club: ClubData, rival: ClubData) -> void:
	for old in %Lines.get_children():
		%Lines.remove_child(old)
		old.queue_free()
	var ours := SquadRules.line_ratings(club)
	var theirs := SquadRules.line_ratings(rival)
	for text: String in ["", "You", "Them"]:
		_add_cell(text, Color.TRANSPARENT)
	for i in LINES.size():
		_add_cell(LINES[i], Color.TRANSPARENT)
		_add_cell(str(ours[i]) if ours[i] > 0 else "nobody",
				Color.TRANSPARENT if ours[i] == theirs[i] else GOOD if ours[i] > theirs[i] else BAD)
		_add_cell(str(theirs[i]) if theirs[i] > 0 else "nobody", Color.TRANSPARENT)


func _add_cell(text: String, colour: Color) -> void:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if colour != Color.TRANSPARENT:
		label.add_theme_color_override(&"font_color", colour)
	%Lines.add_child(label)


## Their last few matches, and those against the manager's own team this season.
func _show_results(career: Career, rival: ClubData) -> void:
	var lines: Array[String] = []
	for week in range(career.current_round - 1, 0, -1):
		var f := LeagueRules.club_fixture(career, rival, week)
		if f == null or not f.played:
			continue
		var other := Press.other_side(f, rival)
		var was_us := other == career.managed_club
		if was_us and lines.size() == LAST_MATCHES:   # worth more than the third last
			lines.pop_back()
		if lines.size() < LAST_MATCHES:
			lines.append("%s  %s" % [["Lost to", "Drew with", "Beat"][LeagueRules.outcome(f, rival) + 1],
					"%s, %s" % ["you" if was_us else other.club_name, CareerHistory.score_for(f, rival)]])
	%Results.text = "Nothing played yet this season." if lines.is_empty() else "\n".join(lines)


## The team as it stands, attack at the top.
func _show_field(career: Career, rival: ClubData) -> void:
	for old in %Field.get_children():
		%Field.remove_child(old)
		old.queue_free()
	var best := Mail.dangerman(rival)
	for row: Array in Formation.rows_of(rival.tactics):
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override(&"separation", 8)
		for place: int in row:
			line.add_child(_box(career, rival, rival.squad[place], mini(BOX, ROW / row.size() - 8), best))
		%Field.add_child(line)


func _box(career: Career, rival: ClubData, p: PlayerData, width: int, best: PlayerData) -> PanelContainer:
	var box := PanelContainer.new()
	box.theme_type_variation = &"HighlightPanel" if p == best else &"WellPanel"
	box.custom_minimum_size.x = width
	var words := VBoxContainer.new()
	words.add_theme_constant_override(&"separation", -4)
	var totals := SeasonStats.of(p, career.season, rival)
	var scored := ", %d-%02d" % [totals.goals, totals.points] if totals != null and totals.goals + totals.points > 0 else ""
	for text: String in [p.display_name, Scouting.range_text(Scouting.rating(career, p, rival)) + scored]:
		var label := Label.new()
		label.text = text
		label.clip_text = true
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.theme_type_variation = &"SmallLabel"
		words.add_child(label)
	box.add_child(words)
	return box


func _on_practise_pressed() -> void:
	practice_wanted.emit()
