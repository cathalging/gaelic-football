extends VBoxContainer
## The league table of any league, starting with the managed club's.

var _career: Career = null
var _shown := 1


func show_career(career: Career) -> void:
	_career = career
	_shown = CountyClubs.own_county(career).division
	_refresh()


func _refresh() -> void:
	var league := LeagueRules.league(_career, _shown)
	%Division.text = league.league_name
	%LeagueTable.show_rows(LeagueRules.table(_career, _shown), CountyClubs.own_county(_career))
	var notes: Array[String] = ["The top two play the final." if league.has_final \
			else "The top of the table is champion."]
	if league.above != 0:
		notes.append("The top two go up.")
	if league.below != 0:
		notes.append("The bottom two go down.")
	%Note.text = " ".join(notes)


func _step(by: int) -> void:
	_shown = wrapi(_shown + by, 1, _career.leagues.size() + 1)
	_refresh()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)
