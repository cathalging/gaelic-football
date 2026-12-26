class_name DecisionRules
extends RefCounted
## DecisionRules — checks a ManagerDecision and carries it out. This is the only way a
## manager changes a career, so that a host can later do it for players elsewhere.
##
## To add a kind: a constant, and a function here that returns false, having changed nothing,
## if the decision isn't allowed. Never trust the numbers: they may come from another computer.

## Two player ids, who swap places in the squad.
const SWAP_PLAYERS := "swap_players"
const PICK_BEST := "pick_best"
## A choice and an option from TacticsChoices.
const SET_TACTIC := "set_tactic"
## A SquadLife.Intensity, and a place in SquadLife.FOCUS_NAMES.
const SET_TRAINING := "set_training"
## An InboxMessage id, and the place of the answer in its choices.
const ANSWER := "answer"

# Dealings, in professional careers. Each starts with a player id.
const BID := "bid"                    ## and the fee
const OFFER_CONTRACT := "offer_contract"   ## and the weekly wage, and the last season
const LIST_PLAYER := "list_player"    ## and 1 to put them up for sale, or 0 not to
const RELEASE := "release"
const SCOUT := "scout"                ## and 1 to have them watched, or 0 to stop
## Nothing with it: build the academy up a level.
const BUILD_ACADEMY := "build_academy"


## Carry out the decision. Returns false, with the career unchanged, if it isn't allowed.
static func apply(career: Career, d: ManagerDecision) -> bool:
	var club := club_by_id(career, d.club_id)
	if club == null:
		return false
	match d.kind:
		SWAP_PLAYERS:
			return d.numbers.size() == 2 and _swap(club, d.numbers[0], d.numbers[1])
		PICK_BEST:
			SquadRules.pick_best(club)
			return true
		SET_TACTIC:
			return d.numbers.size() == 2 and _set_tactic(club, d.numbers[0], d.numbers[1])
		SET_TRAINING:
			return d.numbers.size() == 2 and _set_training(club, d.numbers[0], d.numbers[1])
		ANSWER:
			return d.numbers.size() == 2 and club == career.managed_club \
					and Inbox.answer(career, d.numbers[0], d.numbers[1])
	return career.world == Career.PRO and _deal(career, club, d)


static func _deal(career: Career, club: ClubData, d: ManagerDecision) -> bool:
	if d.kind == BUILD_ACADEMY:
		return Finance.build_academy(club)
	if d.numbers.is_empty():
		return false
	var p := TransferRules.player_by_id(career, d.numbers[0])
	if p == null:
		return false
	match d.kind:
		BID:
			return d.numbers.size() == 2 and TransferRules.bid(career, p, club, d.numbers[1])
		OFFER_CONTRACT:
			return d.numbers.size() == 3 \
					and ContractRules.offer(career, p, club, d.numbers[1], d.numbers[2])
		LIST_PLAYER:
			if d.numbers.size() != 2 or p not in club.squad:
				return false
			p.is_listed = d.numbers[1] == 1
			return true
		SCOUT:
			return d.numbers.size() == 2 \
					and Scouting.watch(career, club, p, d.numbers[1] == 1)
		RELEASE:
			return p in club.squad and ContractRules.release(career, p, club)
	return false


static func club_by_id(career: Career, id: int) -> ClubData:
	for club in career.clubs:
		if club.id == id:
			return club
	return null


## The player's place in the club's squad, or -1.
static func place_of(club: ClubData, player_id: int) -> int:
	for i in club.squad.size():
		if club.squad[i].id == player_id:
			return i
	return -1


static func _swap(club: ClubData, a: int, b: int) -> bool:
	var i := place_of(club, a)
	var j := place_of(club, b)
	if i == -1 or j == -1:
		return false
	# An injured player can be taken out of the team, but not put into it.
	for pair: Array in [[i, j], [j, i]]:
		if pair[1] < SquadRules.STARTERS and pair[0] >= SquadRules.STARTERS \
				and not SquadLife.is_available(club.squad[pair[0]]):
			return false
	var moved := club.squad[i]
	club.squad[i] = club.squad[j]
	club.squad[j] = moved
	return true


static func _set_tactic(club: ClubData, choice: int, option: int) -> bool:
	if choice < 0 or choice >= TacticsChoices.CHOICES.size() or option < 0 or option > 2:
		return false
	TacticsChoices.apply(club.tactics, choice, option)
	return true


static func _set_training(club: ClubData, intensity: int, focus: int) -> bool:
	if intensity < 0 or intensity >= SquadLife.INTENSITY_NAMES.size() \
			or focus < 0 or focus >= SquadLife.FOCUS_NAMES.size():
		return false
	club.training_intensity = intensity
	club.training_focus = focus
	return true
