extends VBoxContainer
## Everyone at the managed club in one list, with more about the one pointed at and, in a
## professional career, their contract. Any of them can be opened on a page of their own.

const COUNTY_COLUMNS: PackedStringArray = ["name", "position", "age", "rating", "change",
		"condition", "form", "morale", "status"]

var _career: Career = null
var _chosen_id := 0


func show_career(career: Career) -> void:
	_career = career
	if career.world == Career.COUNTY:
		%Players.show_columns(COUNTY_COLUMNS)
	%Players.show_players(career.managed_club.squad, career)
	if %Page.visible:
		var place := DecisionRules.place_of(career.managed_club, _chosen_id)
		if place != -1:
			%Page.show_player(career, career.managed_club.squad[place])
		else:   # gone to another club
			show_list()


## Back to everyone. Call when the panel comes into view.
func show_list() -> void:
	%Page.visible = false
	%List.visible = true


func _on_open_pressed() -> void:
	var place := DecisionRules.place_of(_career.managed_club, _chosen_id)
	if place == -1:
		return
	%List.visible = false
	%Page.visible = true
	%Page.show_player(_career, _career.managed_club.squad[place])
	%Page.focus_first()


func _on_page_closed() -> void:
	show_list()
	%Players.grab_focus()


func _on_player_selected(player_id: int) -> void:
	_chosen_id = player_id
	var club := _career.managed_club
	var place := DecisionRules.place_of(club, player_id)
	%Deal.show_player(_career, club.squad[place] if place != -1 else null, club)
