extends HBoxContainer
## What a county's board asks for this season and how it sees the manager, beside what they can
## ask of it. County careers only: professional clubs have the club panel.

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
	%Requests.show_club(career, club)


func _progress(career: Career, club: ClubData) -> String:
	if ChampionshipRules.cup_of(career, club) not in [ChampionshipRules.ALL_IRELAND,
			ChampionshipRules.TAILTEANN]:
		return "It starts after the provinces."
	return "So far: %s." % CountyBoard.reached_text(CountyBoard.reached(career, club))


## With a capital, and the rest left alone.
func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _on_sacking_toggled(on: bool) -> void:
	sacking_chosen.emit(on)
