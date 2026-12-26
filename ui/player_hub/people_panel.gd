extends VBoxContainer
## The people sharing a Player Career and how their players are doing. Somebody can join with a new
## player here, or leave theirs to the computer.

signal join_requested
signal removed(seat: int)

const HEADINGS: Array[String] = ["Player", "Club", "League", "Rated", "Matches", "Awards", "This week"]
const REMOVE_TEXT := "Take them out of the career"

var _career: Career = null


func _ready() -> void:
	for i in HEADINGS.size():
		%People.set_column_title(i, HEADINGS[i])
		%People.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		%People.set_column_expand_ratio(i, 2 if i < 3 else 1)


func show_career(career: Career) -> void:
	_career = career
	%People.clear()
	%People.create_item()
	Managers.each_in_turn(career, func() -> void: _add_row(career))
	%People.get_root().get_child(career.seat).select(0)
	var is_full := career.managers.size() >= Managers.MOST
	var is_between := LeagueRules.is_season_over(career)
	%Join.disabled = is_full or is_between
	%JoinNote.text = "This career has as many people as it can take." if is_full \
			else "Somebody new can join once the next season has started." if is_between \
			else "They start at 18, as you did, at any club that will have them."
	%Intro.text = "The week is played once all of you have finished it. If you are in the same match, the last of you to finish starts it, and you play it together." \
			if Managers.is_shared(career) \
			else "Friends at this computer can join your career, each with a player of their own. You take turns through the week. In the same match you play together, on the same side or against each other."


func _add_row(career: Career) -> void:
	var p := career.controlled_player
	var item: TreeItem = %People.create_item()
	var club := career.managed_club
	var awards := 0
	for record in career.player_life.records:
		awards += record.honours.size()
	var cells: Array[String] = [p.display_name, club.club_name,
			LeagueRules.league_of(career, club).league_name, str(SquadRules.natural_rating(p)),
			str(PlayerLife.totals(career).appearances), str(awards),
			"Retired" if career.player_life.has_retired \
			else "Finished" if career.managers[career.seat].is_ready else "Not yet"]
	for i in cells.size():
		item.set_text(i, cells[i])


func _picked_seat() -> int:
	var item: TreeItem = %People.get_selected()
	return item.get_index() if item != null else _career.seat


## Somebody has to be left to play on.
func _show_picked() -> void:
	%Remove.text = REMOVE_TEXT
	var picked := _picked_seat()
	var others := range(_career.managers.size()).filter(func(seat: int) -> bool:
		return seat != picked and not _career.managers[seat].life.has_retired)
	%Remove.visible = not others.is_empty()


func _on_person_selected() -> void:
	_show_picked()


func _on_join_pressed() -> void:
	join_requested.emit()


func _on_remove_pressed() -> void:
	if %Remove.text == REMOVE_TEXT:
		%Remove.text = "Really? Press again"
		return
	removed.emit(_picked_seat())
