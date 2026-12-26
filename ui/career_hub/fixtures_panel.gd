extends HBoxContainer
## The managed club's season, beside every match of one round in their division.

var _career: Career = null
var _shown := 1


func show_career(career: Career) -> void:
	_career = career
	_shown = mini(career.current_round, _last_round())
	%ClubList.show_fixtures(LeagueRules.club_fixtures(career, career.managed_club),
			career.managed_club, true)
	_refresh()


func _refresh() -> void:
	%RoundName.text = "Final" if _shown == LeagueRules.FINAL_ROUND else "Round %d" % _shown
	var club := _career.managed_club
	%RoundList.show_fixtures(LeagueRules.round_fixtures(_career, _shown, club.division), club)


## The final only exists once the league rounds are done.
func _last_round() -> int:
	return LeagueRules.LEAGUE_ROUNDS if _career.current_round <= LeagueRules.LEAGUE_ROUNDS \
			else LeagueRules.FINAL_ROUND


func _step(by: int) -> void:
	_shown = wrapi(_shown + by, 1, _last_round() + 1)
	_refresh()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)
