extends VBoxContainer
## The transfer market: a list of players at other clubs and without one, narrowed down by the
## choices along the top, and dealings with the one pointed at underneath.

enum Who { EVERYONE, FOR_SALE, FREE_AGENTS, IN_TALKS }

const WHO_NAMES: Array[String] = ["Everyone", "For sale", "Free agents", "In talks"]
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
	found.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		var x := SquadRules.natural_rating(a)
		var y := SquadRules.natural_rating(b)
		return x > y if x != y else a.id < b.id)
	return found.slice(0, MOST_LISTED)


func _is_wanted(p: PlayerData, club: ClubData) -> bool:
	var ours := _career.managed_club
	if %Position.selected > 0 and p.position != SquadRules.ROLES[%Position.selected - 1]:
		return false
	if p.age >= AGE_LIMITS[%Age.selected] or (%Who.selected == Who.FOR_SALE and not p.is_listed):
		return false
	if %Who.selected == Who.IN_TALKS:
		return TransferRules.talk_with(_career, p.id) != null
	if not %InReach.button_pressed:
		return true
	return ContractRules.is_interested(p, ours, club) \
			and TransferRules.asking_price(_career, p, club) <= ours.transfer_budget \
			and ContractRules.wage_demand(_career, p, ours, 3, club) <= Finance.wage_room(ours)


func _on_player_selected(player_id: int) -> void:
	var p := TransferRules.player_by_id(_career, player_id) if player_id != 0 else null
	%Deal.show_player(_career, p, _clubs.get(player_id))


func _on_filter_changed(_value: Variant) -> void:
	_is_stale = true
	_refill_if_shown()
