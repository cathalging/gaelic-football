extends VBoxContainer
## The people sharing a career, how their clubs stand and what they have won. Somebody can be
## given a club here, renamed, or their club handed back to the computer. It does the same for friends in a
## championship on its own, in other words.

signal added(manager_name: String, club_id: int)
signal removed(seat: int)
## Let friends join from other computers, or stop.
signal sharing_wanted(on: bool)
signal name_changed(seat: int, to: String)
## In a championship: somebody in the list was picked, or whoever's turn it is wants another county.
signal person_picked(seat: int)
signal county_wanted(club_id: int)

const HEADINGS: Array[String] = ["Manager", "Club", "League", "Place", "This week", "Won", "Where"]
const FRIENDS_HEADINGS: Array[String] = ["Player", "County", "Rated", "Now", "Where"]
const REMOVE_TEXT := "Hand club to the computer"
const REMOVE_FRIEND_TEXT := "Hand county to the computer"

var _career: Career = null
var _is_guest := false
var _is_sharing := false
var _is_here: Array[bool] = []   # by seat
var _choices: Array[ClubData] = []   # in the order of %Club


func _ready() -> void:
	_set_headings(HEADINGS)
	%People.set_column_expand_ratio(1, 2)
	%People.set_column_expand_ratio(2, 2)
	%People.set_column_expand_ratio(5, 2)


func _set_headings(headings: Array[String]) -> void:
	%People.columns = headings.size()
	for i in headings.size():
		%People.set_column_title(i, headings[i])
		%People.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)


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
	if career.is_championship_only:
		_show_friends()


## What is different in a championship.
func _show_friends() -> void:
	$Heading.text = "Playing in this championship"
	%Intro.text = "Each of you takes a county. Add friends at this computer, or let them join from their own. Then start." \
			if _career.is_gathering else "A round is over once everybody with a match has played it or had it simulated. Friends can still join, with a county that isn't out." \
			if not LeagueRules.is_season_over(_career) else "The championship is over."
	if _is_guest and _career.is_gathering:
		%Intro.text = "The championship starts when %s is ready. Until then you can change your county." % Managers.name_of(_career, 0)
	%Switch.visible = _career.is_gathering
	%Switch.text = "Change county"
	%Switch.tooltip_text = "Move %s to the county chosen here" % Managers.name_of(_career, _career.seat)
	%Add.custom_minimum_size.x = 120
	%AddHeading.text = "Add a friend here, or change %s's county" % Managers.name_of(_career, _career.seat) \
			if _career.is_gathering else "Add a friend here"
	for only_to_add: Control in [%AddHeading, %NewName, %Add]:
		only_to_add.visible = not _is_guest and _career.managers.size() < Managers.MOST
	%AddRow.visible = (%Add.visible or %Switch.visible) and not LeagueRules.is_season_over(_career)
	%AddHeading.visible = %AddHeading.visible and %AddRow.visible
	%Add.disabled = _choices.is_empty()
	%Switch.disabled = _choices.is_empty()


func _show_sharing(code: String) -> void:
	%Sharing.visible = not _is_guest
	%Share.text = "Stop sharing" if code != "" else "Let friends join from other computers"
	_is_sharing = code != ""
	if _is_sharing:
		var addresses := CareerLink.own_addresses()
		%SharingNote.text = "Friends choose Join a friend on the %s screen.\nAddress %s   Code %s\nIn another house: your tunnel's address, same code." % [
				"Championship" if _career.is_championship_only else "Manager Career",
				" or ".join(addresses.slice(0, 2)) if not addresses.is_empty() else "unknown", code]
	else:
		%SharingNote.text = "Friends in another house need a tunnel to your PC, which the READ ME explains. Windows may ask to let the game through its firewall."


## Something went wrong with sharing.
func show_problem(text: String) -> void:
	%SharingNote.text = text


func _fill_people() -> void:
	if _career.is_championship_only:
		_fill_friends()
		return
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


func _fill_friends() -> void:
	%People.clear()
	_set_headings(FRIENDS_HEADINGS)
	%People.set_column_expand_ratio(2, 1)
	%People.set_column_expand_ratio(3, 4)
	%People.create_item()
	for seat in _career.managers.size():
		var m := _career.managers[seat]
		var item: TreeItem = %People.create_item()
		var cells: Array[String] = [Managers.name_of(_career, seat), m.club.club_name,
				"%d" % SquadRules.team_rating(m.club), QuickChampionship.standing(_career, m.club),
				"Here" if _is_here[seat] else "Online"]
		for i in cells.size():
			item.set_text(i, cells[i])
		if seat == _career.seat:
			item.select(0)
	_show_picked()


## Clubs of the chosen league that nobody runs.
func _fill_clubs() -> void:
	var kept: int = _choices[%Club.selected].id if %Club.selected in range(_choices.size()) else 0
	%Club.clear()
	_choices.clear()
	for club in LeagueRules.clubs_in(_career, %League.selected + 1):
		if Managers.problem(_career, club) == "" or (_career.is_gathering \
				and not Managers.is_run_by_a_person(_career, club)):   # when full, they can still change
			_choices.append(club)
			%Club.add_item("%s (%d)" % [club.club_name, SquadRules.team_rating(club)])
			if club.id == kept:
				%Club.select(_choices.size() - 1)


func _picked_seat() -> int:
	var item: TreeItem = %People.get_selected()
	return item.get_index() if item != null else _career.seat


func _show_picked() -> void:
	%Remove.text = _remove_text()
	# Somebody has to be left at this computer.
	%Remove.visible = Managers.is_shared(_career) \
			and not (_is_here[_picked_seat()] and _is_here.count(true) == 1)
	%PickedName.text = Managers.name_of(_career, _picked_seat())


func _remove_text() -> String:
	return REMOVE_FRIEND_TEXT if _career.is_championship_only else REMOVE_TEXT


func _on_share_pressed() -> void:
	sharing_wanted.emit(not _is_sharing)


func _on_person_selected() -> void:
	_show_picked()
	if _career.is_championship_only and _picked_seat() != _career.seat:
		person_picked.emit.call_deferred(_picked_seat())   # which fills the list in again


func _on_switch_pressed() -> void:
	if %Club.selected != -1:
		county_wanted.emit(_choices[%Club.selected].id)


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
	if %Remove.text == _remove_text():
		%Remove.text = "Really? Press again"
		return
	removed.emit(_picked_seat())
