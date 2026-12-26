extends HBoxContainer
## The managed club's season, beside every match of one round in their division.

var _career: Career = null
var _shown := 1


func show_career(career: Career) -> void:
	_career = career
	_shown = mini(career.current_round, _last_round())
	%ClubList.show_season(LeagueRules.club_fixtures(career, career.managed_club),
			career.managed_club)
	_refresh()


func _refresh() -> void:
	%RoundName.text = LeagueRules.round_name(_career, _shown)
	var club := _career.managed_club
	%RoundList.show_fixtures(LeagueRules.week_fixtures(_career, _shown, club.division),
			SeriesRules.team_of(_career) if _shown == _career.current_round else club)


## A knockout round only exists once the one before it is done.
func _last_round() -> int:
	return clampi(_career.current_round, LeagueRules.league_rounds(_career),
			LeagueRules.last_round(_career))


func _step(by: int) -> void:
	_shown = wrapi(_shown + by, 1, _last_round() + 1)
	_refresh()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)
