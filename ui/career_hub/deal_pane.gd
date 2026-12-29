extends HBoxContainer
## One player and what the manager can do about them: bid, offer a contract, put them up for
## sale or let them go. Sits under a list of players. Reports presses as signals, and shows
## what came of them the next time it is filled.

signal bid_made(player_id: int, fee: int)
signal contract_offered(player_id: int, wage: int, until: int)
signal listed(player_id: int, for_sale: bool)
signal released(player_id: int)
signal borrowed(player_id: int)
signal lent(player_id: int)
signal scouted(player_id: int, watch: bool)

## A press of + or - changes a sum by this much.
const STEP := 1.05

var _career: Career = null
var _player: PlayerData = null
var _home: ClubData = null
var _fee := 0
var _wage := 0
var _until := 0
## The player and stage the sums were filled in for. They are kept until it changes.
var _filled_for := ""
var _release_confirmed := false


## Show a player, or nothing for null. `home` is their club, or null for a free agent.
func show_player(career: Career, p: PlayerData, home: ClubData) -> void:
	_career = career
	_player = p
	_home = home
	_release_confirmed = false
	%PlayerName.text = p.display_name if p != null else ""
	if p == null:
		%Summary.text = ""
	elif home == career.managed_club:
		%Summary.text = PlayerWords.summary(p, career.season)
	else:
		%Summary.text = PlayerWords.place_in_squad(career, p, home) + "\n" + PlayerWords.scouted_summary(career, p, home)
	%Actions.visible = p != null and career.world == Career.PRO
	if %Actions.visible:
		_refresh()


## Go to what can be done about them, from the list of players.
func focus_first() -> void:
	for control: Control in [%Bid, %Offer, %FeeDown, %WageDown, %Scout]:
		if control.is_visible_in_tree() and not control.disabled:
			control.grab_focus()
			return


func _refresh() -> void:
	var club := _career.managed_club
	var talk := TransferRules.talk_with(_career, _player.id)
	var is_ours := _home == club
	var is_early := EarlyDeals.can_approach(_career, _player, club, _home)
	var must_bid := _home != null and not is_ours and (talk == null or talk.fee < 0) \
			and not is_early and _player.next_club == 0
	_fill_in(must_bid)

	%BidRow.visible = must_bid
	%ContractRow.visible = not must_bid
	%OwnRow.visible = is_ours
	%ScoutRow.visible = not is_ours
	if not is_ours:
		_show_scouts(club)
	%Fee.text = "Fee %s" % PlayerMarket.money_text(_fee)
	%Wage.text = "%s a week" % PlayerMarket.money_text(_wage)
	%Until.text = "until %d" % _until
	%List.text = "Take off the market" if _player.is_listed else "Put up for sale"
	%Release.text = "Really pay %s?" % PlayerMarket.money_text(
			ContractRules.payoff(_career, _player)) if _release_confirmed else "Release"
	%Borrow.visible = LoanRules.can_borrow(_career, _player, _home, club)
	if is_ours:
		var loan_club := LoanRules.best_club_for(_career, _player)
		%Lend.visible = loan_club != null
		%Lend.tooltip_text = "%s would play them" % loan_club.club_name if loan_club != null else ""
		%List.disabled = _player.loan_from != 0
		%Release.disabled = not TransferRules.can_spare(club, _player)

	var problem := TransferRules.problem(_career, _player, club, _fee) if must_bid \
			else ContractRules.problem(_career, _player, club, _wage, _until)
	%Bid.disabled = problem != ""
	%Offer.disabled = problem != ""
	var said := talk.answer if talk != null else ""
	if _player.loan_from != 0 or _player.next_club != 0:
		said = problem
	elif said == "" and is_early:
		said = "Their contract is ending, so they can agree to join you next season for no fee."
	elif said == "":
		said = _opening(must_bid, is_ours)
	%Status.text = said if problem == "" or problem in said else "%s %s" % [said, problem]


func _show_scouts(club: ClubData) -> void:
	var known := Scouting.knowledge(_career, _player, _home)
	var watched := Scouting.is_watched(club, _player.id)
	var free := Scouting.free_scouts(club)
	%Scout.text = "Call scout back" if watched else "Send a scout"
	%Scout.disabled = not watched and (known >= Scouting.COMPLETE or free == 0)
	var weeks := SquadLife.weeks_text(Scouting.weeks_needed(known))
	if known >= Scouting.COMPLETE:
		%ScoutNote.text = "You know all there is to know."
	elif watched:
		%ScoutNote.text = "Full report in %s." % weeks
	elif free == 0:
		%ScoutNote.text = "All your scouts are busy."
	else:
		%ScoutNote.text = "Takes %s. %d of %d scouts free." % [weeks, free, Backroom.scouts(club)]


## What there is to say before any talks.
func _opening(must_bid: bool, is_ours: bool) -> String:
	if must_bid:
		return "%s want about %s." % [_home.club_name,
				PlayerMarket.money_text(TransferRules.asking_price(_career, _player, _home))]
	if is_ours:
		return "" if ContractRules.is_interested(_player, _career.managed_club, _home) \
				else "They are too unhappy to talk about a new contract."
	return "A free agent, who can sign at any time."


## Start the sums at what is likely to be accepted.
func _fill_in(must_bid: bool) -> void:
	var stage := "%d %s %d" % [_player.id, must_bid, _player.contract_until]
	if stage == _filled_for:
		return
	_filled_for = stage
	_fee = TransferRules.asking_price(_career, _player, _home) if must_bid else 0
	_until = maxi(_career.season + 2, _player.contract_until + 1 if not must_bid else 0)
	_until = mini(_until, _career.season + ContractRules.LONGEST - 1)
	_wage = _demand()


func _demand() -> int:
	return ContractRules.wage_demand(_career, _player, _career.managed_club,
			_until - _career.season + 1, _home)


func _change_fee(up: bool) -> void:
	_fee = maxi(PlayerMarket.rounded(_fee * (STEP if up else 1.0 / STEP)), 1000)
	_refresh()


func _change_wage(up: bool) -> void:
	_wage = maxi(PlayerMarket.rounded(_wage * (STEP if up else 1.0 / STEP)), PlayerMarket.MIN_WAGE)
	_refresh()


func _change_until(by: int) -> void:
	_until = clampi(_until + by, _career.season, _career.season + ContractRules.LONGEST - 1)
	_wage = _demand()
	_refresh()


func _on_bid_pressed() -> void:
	bid_made.emit(_player.id, _fee)


func _on_offer_pressed() -> void:
	contract_offered.emit(_player.id, _wage, _until)


func _on_list_pressed() -> void:
	listed.emit(_player.id, not _player.is_listed)


func _on_borrow_pressed() -> void:
	borrowed.emit(_player.id)


func _on_lend_pressed() -> void:
	lent.emit(_player.id)


func _on_scout_pressed() -> void:
	scouted.emit(_player.id, not Scouting.is_watched(_career.managed_club, _player.id))


func _on_release_pressed() -> void:
	if _release_confirmed:
		released.emit(_player.id)
		return
	_release_confirmed = true
	_refresh()
