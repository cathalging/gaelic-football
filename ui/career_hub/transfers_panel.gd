extends VBoxContainer
## The transfer market: a list of players at other clubs and without one, narrowed down by the
## choices along the top, and dealings with the one pointed at underneath.

enum Who { EVERYONE, FOR_SALE, FREE_AGENTS, IN_TALKS, SCOUTED, OUT_ON_LOAN, ENDING, AGREED }

const WHO_NAMES: Array[String] = ["Everyone", "For sale", "Free agents", "In talks", "Scouted", "Out on loan", "Contract ending",
		"Joining you"]
const POSITION_NAMES: Array[String] = ["Any position", "Goalkeepers", "Backs", "Midfielders", "Forwards"]
const AGE_NAMES: Array[String] = ["Any age", "Under 21", "Under 25", "Under 30"]
const AGE_LIMITS: Array[int] = [99, 21, 25, 30]
const MOST_LISTED := 100

var _career: Career = null
var _is_stale := true
var _clubs: Dictionary[int, ClubData] = {}


func _ready() -> void:
	for pair: Array in [[%Who, WHO_NAMES], [%Position, POSITION_NAMES], [%Age, AGE_NAMES]]:
		for option: String in pair[1]:
			pair[0].add_item(option)
	visibility_changed.connect(_refill_if_shown)
	%Players.item_activated.connect(%Deal.focus_first)   # Enter, A or a double click


## Take a changed career. The list is only worked out once it is on screen.
func show_career(career: Career) -> void:
	_career = career
	_is_stale = true
	_refill_if_shown()


func _refill_if_shown() -> void:
	if not _is_stale or _career == null or _career.world != Career.PRO or not is_visible_in_tree():
		return
	_is_stale = false
	var club := _career.managed_club
	%Money.text = "Budget %s     Wages %s of %s a week" % [
			PlayerMarket.money_text(club.transfer_budget),
			PlayerMarket.money_text(Finance.wages(club)), PlayerMarket.money_text(club.wage_budget)]
	%Window.text = TransferRules.window_text(_career)
	var found := _search()
	%Players.show_players(found, _career, _clubs)
	var latest := _latest_signing()
	%Note.text = latest if latest != "" or not found.is_empty() \
			else "Nobody fits. Try other choices, or turn off Within reach."
	%Note.visible = %Note.text != ""


## What the last player signed this window said, as they are no longer in the list.
func _latest_signing() -> String:
	for i in range(_career.talks.size() - 1, -1, -1):
		var talk := _career.talks[i]
		if talk.is_signing and DecisionRules.place_of(_career.managed_club, talk.player_id) != -1:
			return talk.answer
	return ""


func _search() -> Array[PlayerData]:
	_clubs.clear()
	var found: Array[PlayerData] = []
	if %Who.selected != Who.FREE_AGENTS:
		for club in _career.clubs:
			if club == _career.managed_club:
				continue
			for p in club.squad:
				if _is_wanted(p, club):
					found.append(p)
					_clubs[p.id] = club
	if %Who.selected != Who.FOR_SALE:
		for p in _career.free_agents:
			if _is_wanted(p, null):
				found.append(p)
	var looks: Dictionary[int, int] = {}   # how good each one seems, from what is known
	for p in found:
		var between := Scouting.rating(_career, p, _clubs.get(p.id))
		looks[p.id] = between.x + between.y
	found.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return looks[a.id] > looks[b.id] if looks[a.id] != looks[b.id] else a.id < b.id)
	return found.slice(0, MOST_LISTED)


func _is_wanted(p: PlayerData, club: ClubData) -> bool:
	if %Position.selected > 0 and p.position != SquadRules.ROLES[%Position.selected - 1]:
		return false
	if p.age >= AGE_LIMITS[%Age.selected] or (%Who.selected == Who.FOR_SALE and not p.is_listed):
		return false
	if %Who.selected == Who.IN_TALKS:
		return TransferRules.talk_with(_career, p.id) != null
	if %Who.selected == Who.OUT_ON_LOAN:
		return p.loan_from == _career.managed_club.id
	if %Who.selected == Who.AGREED:
		return p.next_club == _career.managed_club.id
	if %Who.selected == Who.ENDING and (club == null or p.contract_until > _career.season or p.next_club != 0):
		return false
	if %Who.selected == Who.SCOUTED:
		return Scouting.report_on(_career.managed_club, p.id) != null
	return not %InReach.button_pressed or Scouting.can_afford(_career, p, club)


func _on_player_selected(player_id: int) -> void:
	var p := TransferRules.player_by_id(_career, player_id) if player_id != 0 else null
	%Deal.show_player(_career, p, _clubs.get(player_id))


func _on_filter_changed(_value: Variant) -> void:
	_is_stale = true
	_refill_if_shown()
