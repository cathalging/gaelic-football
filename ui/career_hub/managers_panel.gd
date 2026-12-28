extends VBoxContainer
## The people sharing a career, how their clubs stand and what they have won. Somebody can be
## given a club here, renamed, or their club handed back to the computer.

signal added(manager_name: String, club_id: int)
signal removed(seat: int)
## Let friends join from other computers, or stop.
signal sharing_wanted(on: bool)
signal name_changed(seat: int, to: String)

const HEADINGS: Array[String] = ["Manager", "Club", "League", "Place", "This week", "Won", "Where"]
const REMOVE_TEXT := "Hand club to the computer"

var _career: Career = null
var _is_guest := false
var _is_sharing := false
var _is_here: Array[bool] = []   # by seat
var _choices: Array[ClubData] = []   # in the order of %Club


func _ready() -> void:
	for i in HEADINGS.size():
		%People.set_column_title(i, HEADINGS[i])
		%People.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
	%People.set_column_expand_ratio(1, 2)
	%People.set_column_expand_ratio(2, 2)
	%People.set_column_expand_ratio(5, 2)


## `is_here` is whether each manager is at this computer. A guest can only look. `code` is what
## friends need to join, or "" if they can't.
func show_career(career: Career, is_here: Array, is_guest: bool, code: String) -> void:
	_career = career
	_is_guest = is_guest
	_is_here.assign(is_here)
	_fill_people()
	_show_sharing(code)
	var is_shared := Managers.is_shared(career)
	%Intro.text = "The week is played once all of you have finished it." \
			if is_shared else "Share this career with friends, here or at their own computers. Each of you runs a club, and the week is played once you have all finished it."
	%Rename.text = "Rename"
	if %League.item_count == 0:
		for league in career.leagues:
			%League.add_item(league.league_name)
		%League.select(CountyClubs.own_county(career).division - 1)
	_fill_clubs()
	%AddRow.visible = career.managers.size() < Managers.MOST and not is_guest
	%AddHeading.visible = %AddRow.visible
	%PickedRow.visible = not is_guest


func _show_sharing(code: String) -> void:
	%Sharing.visible = not _is_guest
	%Share.text = "Stop sharing" if code != "" else "Let friends join from other computers"
	_is_sharing = code != ""
	if _is_sharing:
		var addresses := CareerLink.own_addresses()
		%SharingNote.text = "Friends choose Join a friend on the Manager Career screen.\nAddress %s   Code %s\nIn another house: your tunnel's address, same code." % [
				" or ".join(addresses.slice(0, 2)) if not addresses.is_empty() else "unknown", code]
	else:
		%SharingNote.text = "Friends in another house need a tunnel to your PC, which the READ ME explains. Windows may ask to let the game through its firewall."


## Something went wrong with sharing.
func show_problem(text: String) -> void:
	%SharingNote.text = text


func _fill_people() -> void:
	%People.clear()
	%People.create_item()
	for seat in _career.managers.size():
		var m := _career.managers[seat]
		var item: TreeItem = %People.create_item()
		var cells: Array[String] = [Managers.name_of(_career, seat), m.club.club_name,
				LeagueRules.competition_name(_career, m.club),
				PlayerWords.ordinal(LeagueRules.position_of(_career, m.club)),
				"Finished" if m.is_ready else "Not yet", "%d" % m.honours.size(),
				"Here" if _is_here[seat] else "Online"]
		if m.is_sacked:
			cells[1] = "Between jobs"
		for i in cells.size():
			item.set_text(i, cells[i])
		if not m.honours.is_empty():
			item.set_tooltip_text(5, "\n".join(m.honours))
		if seat == _career.seat:
			item.select(0)
	_show_picked()


## Clubs of the chosen league that nobody runs.
func _fill_clubs() -> void:
	var kept: int = _choices[%Club.selected].id if %Club.selected in range(_choices.size()) else 0
	%Club.clear()
	_choices.clear()
	for club in LeagueRules.clubs_in(_career, %League.selected + 1):
		if not Managers.is_run_by_a_person(_career, club):
			_choices.append(club)
			%Club.add_item("%s (%d)" % [club.club_name, SquadRules.team_rating(club)])
			if club.id == kept:
				%Club.select(_choices.size() - 1)


func _picked_seat() -> int:
	var item: TreeItem = %People.get_selected()
	return item.get_index() if item != null else _career.seat


func _show_picked() -> void:
	%Remove.text = REMOVE_TEXT
	# Somebody has to be left at this computer.
	%Remove.visible = Managers.is_shared(_career) \
			and not (_is_here[_picked_seat()] and _is_here.count(true) == 1)
	%PickedName.text = Managers.name_of(_career, _picked_seat())


func _on_share_pressed() -> void:
	sharing_wanted.emit(not _is_sharing)


func _on_person_selected() -> void:
	_show_picked()


func _on_league_selected(_index: int) -> void:
	_fill_clubs()


func _on_add_pressed() -> void:
	if %Club.selected == -1:
		return
	var new_name: String = %NewName.text
	%NewName.text = ""
	added.emit(new_name, _choices[%Club.selected].id)


func _on_rename_pressed() -> void:
	name_changed.emit(_picked_seat(), %PickedName.text)


func _on_remove_pressed() -> void:
	if %Remove.text == REMOVE_TEXT:
		%Remove.text = "Really? Press again"
		return
	removed.emit(_picked_seat())
