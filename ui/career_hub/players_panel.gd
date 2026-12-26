extends VBoxContainer
## Everyone at the managed club in one list, with more about the one pointed at and, in a
## professional career, their contract.

const COUNTY_COLUMNS: PackedStringArray = ["name", "position", "age", "rating", "change",
		"condition", "form", "morale", "status"]

var _career: Career = null


func show_career(career: Career) -> void:
	_career = career
	if career.world == Career.COUNTY:
		%Players.show_columns(COUNTY_COLUMNS)
	%Players.show_players(career.managed_club.squad, career)


func _on_player_selected(player_id: int) -> void:
	var club := _career.managed_club
	var place := DecisionRules.place_of(club, player_id)
	%Deal.show_player(_career, club.squad[place] if place != -1 else null, club)
