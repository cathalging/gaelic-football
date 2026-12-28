extends VBoxContainer
## The people sharing a Player Career and how their players are doing. Somebody can join with a new
## player here, or leave theirs to the computer.

signal join_requested
signal removed(seat: int)
## Let friends join from other computers, or stop.
signal sharing_wanted(on: bool)

const HEADINGS: Array[String] = ["Player", "Club", "League", "Rated", "Matches", "Awards", "This week", "Where"]
const REMOVE_TEXT := "Take them out of the career"

var _career: Career = null
var _is_guest := false
var _is_sharing := false
var _is_here: Array[bool] = []   # by seat


func _ready() -> void:
	for i in HEADINGS.size():
		%People.set_column_title(i, HEADINGS[i])
		%People.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		%People.set_column_expand_ratio(i, 4 if i < 3 else 2)
		%People.set_column_custom_minimum_width(i, 190 if i < 3 else 0)


## `is_here` is whether each person is at this computer. A guest can only look. `code` is what friends
## need to join, or "" if they can't.
func show_career(career: Career, is_here: Array, is_guest: bool, code: String) -> void:
	_career = career
	_is_guest = is_guest
	_is_here.assign(is_here)
	_show_sharing(code)
	%People.clear()
	%People.create_item()
	Managers.each_in_turn(career, func() -> void: _add_row(career))
	%People.get_root().get_child(career.seat).select(0)
	var problem := PlayerCareerFactory.problem(career)
	%Joining.visible = not is_guest
	%Join.disabled = problem != ""
	%JoinNote.text = problem if problem != "" \
			else "They start at 18, as you did, at any club that will have them."
	%Intro.text = "The week is played once all of you have finished it. If you are in the same match, the last of you to finish starts it. You play it together at one computer, and the game plays for anyone at another." \
			if Managers.is_shared(career) \
			else "Friends can join your career, each with a player of their own, here or at their own computers. At one computer you take turns through the week, and play together when you are in the same match."


func _show_sharing(code: String) -> void:
	%Sharing.visible = not _is_guest
	_is_sharing = code != ""
	%Share.text = "Stop sharing" if _is_sharing else "Let friends join from other computers"
	if _is_sharing:
		var addresses := CareerLink.own_addresses()
		%SharingNote.text = "Friends choose Join a friend on the Player Career screen.\nAddress %s   Code %s\nIn another house: your tunnel's address, same code." % [
				" or ".join(addresses.slice(0, 2)) if not addresses.is_empty() else "unknown", code]
	else:
		%SharingNote.text = "Friends in another house need a tunnel to your PC, which the READ ME explains. Windows may ask to let the game through its firewall."


## Something went wrong with sharing.
func show_problem(text: String) -> void:
	%SharingNote.text = text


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
			else "Finished" if career.managers[career.seat].is_ready else "Not yet",
			"Here" if _is_here[career.seat] else "Online"]
	for i in cells.size():
		item.set_text(i, cells[i])


func _picked_seat() -> int:
	var item: TreeItem = %People.get_selected()
	return item.get_index() if item != null else _career.seat


## Somebody has to be left to play on, and at this computer.
func _show_picked() -> void:
	%Remove.text = REMOVE_TEXT
	var picked := _picked_seat()
	var others := range(_career.managers.size()).filter(func(seat: int) -> bool:
		return seat != picked and not _career.managers[seat].life.has_retired)
	%Remove.visible = not _is_guest and not others.is_empty() \
			and not (_is_here[picked] and _is_here.count(true) == 1)


func _on_person_selected() -> void:
	_show_picked()


func _on_share_pressed() -> void:
	sharing_wanted.emit(not _is_sharing)


func _on_join_pressed() -> void:
	join_requested.emit()


func _on_remove_pressed() -> void:
	if %Remove.text == REMOVE_TEXT:
		%Remove.text = "Really? Press again"
		return
	removed.emit(_picked_seat())
