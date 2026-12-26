extends VBoxContainer
## Everyone at the managed club in one list, with more about the one pointed at.

var _career: Career = null


func show_career(career: Career) -> void:
	_career = career
	%Players.show_players(career.managed_club.squad, career)


func _on_player_selected(player_id: int) -> void:
	var place := DecisionRules.place_of(_career.managed_club, player_id)
	%PlayerName.text = _career.managed_club.squad[place].display_name if place != -1 else ""
	%Summary.text = PlayerWords.summary(_career.managed_club.squad[place], _career.season) \
			if place != -1 else ""
