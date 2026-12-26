extends VBoxContainer
## The people sharing a career, how their clubs stand and what they have won. Somebody can be
## given a club here, renamed, or their club handed back to the computer.

signal added(manager_name: String, club_id: int)
signal removed(seat: int)
signal name_changed(seat: int, to: String)

const HEADINGS: Array[String] = ["Manager", "Club", "League", "Place", "This week", "Won"]
const REMOVE_TEXT := "Hand club to the computer"

var _career: Career = null
var _choices: Array[ClubData] = []   # in the order of %Club


func _ready() -> void:
	for i in HEADINGS.size():
		%People.set_column_title(i, HEADINGS[i])
		%People.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
	%People.set_column_expand_ratio(1, 2)
	%People.set_column_expand_ratio(2, 2)
	%People.set_column_expand_ratio(5, 2)


func show_career(career: Career) -> void:
	if career.world != Career.PRO:
		return
	_career = career
	_fill_people()
	var is_shared := Managers.is_shared(career)
	%Intro.text = "Everyone takes a turn at this computer. The week is played once all of you have finished it." \
			if is_shared else "Share this career with friends on this computer. Each of you runs a club, and you take turns through the week."
	%Rename.text = "Rename"
	if %League.item_count == 0:
		for league in career.leagues:
			%League.add_item(league.league_name)
		%League.select(career.managed_club.division - 1)
	_fill_clubs()
	%AddRow.visible = career.managers.size() < Managers.MOST


func _fill_people() -> void:
	%People.clear()
	%People.create_item()
	for seat in _career.managers.size():
		var m := _career.managers[seat]
		var item: TreeItem = %People.create_item()
		var cells: Array[String] = [Managers.name_of(_career, seat), m.club.club_name,
				LeagueRules.league_of(_career, m.club).league_name,
				PlayerWords.ordinal(LeagueRules.position_of(_career, m.club)),
				"Finished" if m.is_ready else "Not yet", "%d" % m.honours.size()]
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
	%Remove.visible = Managers.is_shared(_career)
	%PickedName.text = Managers.name_of(_career, _picked_seat())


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
