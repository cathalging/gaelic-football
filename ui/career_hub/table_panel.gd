extends VBoxContainer
## The league table of any division, starting with the managed club's.

var _career: Career = null
var _shown := 1


func show_career(career: Career) -> void:
	_career = career
	_shown = career.managed_club.division
	_refresh()


func _refresh() -> void:
	%Division.text = "Division %d" % _shown
	%LeagueTable.show_rows(LeagueRules.table(_career, _shown), _career.managed_club)
	var note := "The top two play the final."
	if _shown > 1:
		note += " Both go up a division."
	if _shown < LeagueRules.DIVISIONS:
		note += " The bottom two go down."
	%Note.text = note


func _step(by: int) -> void:
	_shown = wrapi(_shown + by, 1, LeagueRules.DIVISIONS + 1)
	_refresh()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)
