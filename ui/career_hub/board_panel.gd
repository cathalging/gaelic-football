extends HBoxContainer
## What a county's board asks for this season and how it sees the manager, beside how earlier
## seasons went. County careers only: professional clubs have the club panel.

signal sacking_chosen(allowed: bool)


func show_career(career: Career) -> void:
	if career.world != Career.COUNTY:
		return
	var club := CountyClubs.own_county(career)
	%League.text = "In %s: %s.\nYou are %s." % [LeagueRules.league_of(career, club).league_name,
			Finance.aim_text(club).to_lower(),
			PlayerWords.ordinal(LeagueRules.position_of(career, club))]
	%Championship.text = "%s.\n%s" % [_sentence(CountyBoard.championship_aim_text(club)),
			_progress(career, club)]
	%Mood.text = "The board is: %s" % Finance.confidence_text(club).to_lower()
	%Confidence.value = club.board_confidence
	%Sacking.set_pressed_no_signal(career.can_be_sacked)
	_fill_seasons(career)


func _progress(career: Career, club: ClubData) -> String:
	if ChampionshipRules.cup_of(career, club) not in [ChampionshipRules.ALL_IRELAND,
			ChampionshipRules.TAILTEANN]:
		return "It starts after the provinces."
	return "So far: %s." % CountyBoard.reached_text(CountyBoard.reached(career, club))


func _fill_seasons(career: Career) -> void:
	%Seasons.clear()
	%Seasons.create_item()
	for i in range(career.history.size() - 1, -1, -1):
		var record := career.history[i]
		if record.managed_club == null:   # from before this was kept
			continue
		var results: Array[String] = ["%s in %s" % [PlayerWords.ordinal(record.managed_position),
				career.leagues[record.managed_division - 1].league_name]]
		if record.managed_club in record.provincial_champions:
			results.append("won %s" % CountyWorld.province_of(record.managed_club))
		if record.cup_winner != null:   # there was a championship
			results.append(CountyBoard.reached_text(record.managed_championship))
		_add_line("%d  %s" % [record.season, record.managed_club.club_name], true)
		for result in results:
			_add_line(_sentence(result), false)
	%NoSeasons.visible = %Seasons.get_root().get_child_count() == 0


func _add_line(text: String, is_heading: bool) -> void:
	var item: TreeItem = %Seasons.create_item()
	item.set_text(0, text)
	if is_heading:
		item.set_custom_color(0, get_theme_color(&"font_color", &"HeadingLabel"))


## With a capital, and the rest left alone.
func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _on_sacking_toggled(on: bool) -> void:
	sacking_chosen.emit(on)
