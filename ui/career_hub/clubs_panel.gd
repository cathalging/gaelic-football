extends VBoxContainer
## The clubs of the managed county: their players, who can be called up to the county's panel or let
## go from it, and the championship they play in the autumn.

signal called_up(player_id: int)
signal dropped(player_id: int)

enum Who { OUTSIDE, PANEL, EVERYONE }

const WHO_NAMES: Array[String] = ["Outside your panel", "In your panel", "Everyone"]
const POSITION_NAMES: Array[String] = ["Any position", "Goalkeepers", "Backs", "Midfielders", "Forwards"]

const TERMS_TITLES: Array[String] = ["Club", "Rating", "In panel", "    Terms with you"]

var _career: Career = null
var _is_stale := true
var _clubs: Dictionary[int, ClubData] = {}   # by player id
var _shown: PlayerData = null

## Tab button → the page it opens.
@onready var _pages: Dictionary[Button, Control] = {
	%PlayersTab: %PlayersPage, %TermsTab: %TermsPage, %ChampionshipTab: %ChampionshipPage,
}


func _ready() -> void:
	for pair: Array in [[%Who, WHO_NAMES], [%Position, POSITION_NAMES]]:
		for option: String in pair[1]:
			pair[0].add_item(option)
	for button in _pages:
		button.pressed.connect(_open.bind(button))
	visibility_changed.connect(_refill_if_shown)
	_set_up_terms()
	_open(%PlayersTab)


## Take a changed career. The lists are only worked out once they are on screen.
func show_career(career: Career) -> void:
	_career = career
	_is_stale = true
	_refill_if_shown()


func _open(button: Button) -> void:
	for other in _pages:
		other.button_pressed = other == button
		_pages[other].visible = other == button


func _refill_if_shown() -> void:
	if not _is_stale or _career == null or _career.world != Career.COUNTY or not is_visible_in_tree():
		return
	_is_stale = false
	_fill_clubs()
	_fill_players()
	_fill_championship()
	_fill_terms()


func _fill_clubs() -> void:
	var at: int = maxi(%Club.selected, 0)
	%Club.clear()
	%Club.add_item("All clubs")
	for club in _own_clubs():
		%Club.add_item(club.club_name)
	%Club.select(mini(at, %Club.item_count - 1))


func _own_clubs() -> Array[ClubData]:
	return CountyClubs.of_county(_career, _county())


## The manager's county, also while they are at one of its clubs.
func _county() -> ClubData:
	return CountyClubs.own_county(_career)


func _fill_players() -> void:
	var county := _county()
	_clubs.clear()
	var found: Array[PlayerData] = []
	var clubs := _own_clubs()
	for i in clubs.size():
		if %Club.selected > 0 and i != %Club.selected - 1:
			continue
		for p in clubs[i].squad:
			if (%Position.selected > 0 and p.position != SquadRules.ROLES[%Position.selected - 1]) \
					or (%Who.selected == Who.OUTSIDE and p in county.squad) \
					or (%Who.selected == Who.PANEL and p not in county.squad):
				continue
			found.append(p)
			_clubs[p.id] = clubs[i]
	var looks: Dictionary[int, int] = {}   # how good each one seems, from what is known
	for p in found:
		var between := Scouting.rating(_career, p, _clubs[p.id])
		looks[p.id] = between.x + between.y
	found.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return looks[a.id] > looks[b.id] if looks[a.id] != looks[b.id] else a.id < b.id)
	%PanelSize.text = "Your panel: %d players, room for %d" % [county.squad.size(), CountyClubs.LARGEST_PANEL]
	%Players.show_players(found, _career, _clubs)


func _on_player_selected(player_id: int) -> void:
	_shown = null
	if _clubs.has(player_id):
		_shown = _clubs[player_id].squad[DecisionRules.place_of(_clubs[player_id], player_id)]
	%Summary.text = "Nobody fits. Try other choices." if _shown == null else "%s\n%s" % [_shown.display_name,
			PlayerWords.scouted_summary(_career, _shown, _clubs[player_id])]
	%Change.visible = _shown != null
	%Why.text = ""
	if _shown == null:
		return
	var county := _county()
	var is_in := _shown in county.squad
	%Change.text = "Let go" if is_in else "Call up"
	%Why.text = CountyClubs.drop_problem(_career, county, _shown) if is_in \
			else CountyClubs.call_up_problem(_career, county, _shown)
	%Change.disabled = %Why.text != ""


func _fill_championship() -> void:
	var county := _county()
	var fixtures := ClubChampionship.fixtures(_career, county)
	%Groups.visible = not fixtures.is_empty()
	var champion := ClubChampionship.winner(_career, county)
	if champion != null:
		%State.text = "%s are the champions of %s." % [champion.club_name, county.club_name]
	elif not fixtures.is_empty():
		%State.text = "The best two of each group play in the semi-finals."
	else:
		var last := "" if _career.history.is_empty() else _career.history[-1].club_champions
		%State.text = "The clubs of %s play for the county title in the autumn, when the county season is over.%s" % [
				county.club_name, "\nLast year's champions: %s." % last if last != "" else ""]
	if fixtures.is_empty():
		return
	%FirstGroup.show_rows(ClubChampionship.table(_career, county, 0), _career.managed_club)
	%SecondGroup.show_rows(ClubChampionship.table(_career, county, 1), _career.managed_club)
	fixtures.append_array(ProvincialClubs.fixtures(_career))
	%Matches.show_club_rounds(_career, fixtures, _career.managed_club)


func _set_up_terms() -> void:
	for i in TERMS_TITLES.size():
		%Terms.set_column_title(i, TERMS_TITLES[i])
		%Terms.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i in [0, 3] else HORIZONTAL_ALIGNMENT_RIGHT)
		%Terms.set_column_expand(i, i in [0, 3])
		%Terms.set_column_custom_minimum_width(i, 190)


## How each club gets on with the manager.
func _fill_terms() -> void:
	%Terms.clear()
	%Terms.create_item()
	for club in _own_clubs():
		var item: TreeItem = %Terms.create_item()
		var from_panel := club.squad.filter(func(p: PlayerData) -> bool: return p in _county().squad).size()
		var cells := [club.club_name, SquadRules.team_rating(club), from_panel, "    " + ClubTerms.words(club)]
		for i in cells.size():
			item.set_text(i, str(cells[i]))
			if i in [1, 2]:
				item.set_text_alignment(i, HORIZONTAL_ALIGNMENT_RIGHT)
		if club.goodwill < ClubTerms.BAD or club.goodwill >= ClubTerms.GOOD:
			item.set_custom_color(3, PlayerTable.BAD if club.goodwill < ClubTerms.BAD else PlayerTable.GOOD)


func _on_filter_changed(_value: int) -> void:
	_fill_players()


func _on_change_pressed() -> void:
	(dropped if _shown in _county().squad else called_up).emit(_shown.id)
