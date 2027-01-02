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
## The club's tactics now, kept under a name, which is the only word.
const SAVE_TACTICS := "save_tactics"
## A place in ClubData.saved_tactics. RENAME_TACTICS also takes the new name.
const USE_TACTICS := "use_tactics"
const DELETE_TACTICS := "delete_tactics"
const RENAME_TACTICS := "rename_tactics"
## A SquadLife.Intensity, and a place in SquadLife.FOCUS_NAMES.
const SET_TRAINING := "set_training"
## An InboxMessage id, and the place of the answer in its choices.
const ANSWER := "answer"
## 1 when the manager has finished with this week, or 0 to go back to it. The week is played, or
## the next season started, once everyone has.
const READY := "ready"
## The id of another county, before a championship with friends starts (see QuickChampionship).
const CHANGE_COUNTY := "change_county"
## Who the manager is: a ManagerForm.
const SET_PROFILE := "set_profile"
## A place in Bainisteoir.SKILLS, to spend a point on.
const LEARN := "learn"
## The place of an answer to the question a reporter is asking.
const PRESS_ANSWER := "press_answer"
## Nothing with it: the assistant goes to the interview instead.
const SKIP_PRESS := "skip_press"
## A player id, and a ManManagement.Talk.
const TALK := "talk"
## A place in ManManagement.TEAM_TALKS.
const TEAM_TALK := "team_talk"
## A player id, and what they work on by themselves: PlayerData.own_training.
const OWN_TRAINING := "own_training"
## A place in Backroom.JOBS, and its new level.
const HIRE := "hire"
## A player id, or 0 for nobody.
const SET_CAPTAIN := "set_captain"
## The id of a young player, and of who they learn from, or 0 for nobody.
const SET_TEACHER := "set_teacher"
## A Delegation.Task, and 1 to leave it to the assistant or 0 to take it back.
const LEAVE_TO_ASSISTANT := "leave_to_assistant"
## A Facilities.Work.
const BUILD := "build"
## A BoardFavours.Favour.
const ASK_BOARD := "ask_board"
# TacticsEdits.KINDS are kinds too: changes to the club's tactics.

const MAX_SAVED := 8
const LONGEST_NAME := 24
## 1 if the board may sack the manager, or 0 for a career without that.
const SET_SACKING := "set_sacking"

# Dealings, in professional careers. Each starts with a player id.
const BID := "bid"                    ## and the fee
const OFFER_CONTRACT := "offer_contract"   ## and the weekly wage, and the last season
const LIST_PLAYER := "list_player"    ## and 1 to put them up for sale, or 0 not to
const RELEASE := "release"
const LOAN_IN := "loan_in"
## To the club that suits the player best.
const LOAN_OUT := "loan_out"
const SCOUT := "scout"                ## and 1 to have them watched, or 0 to stop

# In county careers. Each has a player id (see CountyClubs).
const CALL_UP := "call_up"
const DROP_PLAYER := "drop_player"


## Carry out the decision, as the manager of the club it is for. Returns false, with the career
## unchanged, if it isn't allowed.
static func apply(career: Career, d: ManagerDecision) -> bool:
	var club := club_by_id(career, d.club_id)
	return club != null and Managers.as_manager_of(career, club, _apply.bind(career, club, d))


static func _apply(career: Career, club: ClubData, d: ManagerDecision) -> bool:
	if career.is_player_career():
		return PlayerDecisions.apply(career, d)
	if d.kind in TacticsEdits.KINDS:
		return TacticsEdits.apply(club.tactics, d.kind, d.numbers)
	match d.kind:
		SWAP_PLAYERS:
			return d.numbers.size() == 2 and _swap(club, d.numbers[0], d.numbers[1])
		PICK_BEST:
			SquadRules.pick_best(club)
			return true
		SAVE_TACTICS:
			return d.words.size() == 1 and _save_tactics(club, d.words[0])
		USE_TACTICS:
			return d.numbers.size() == 1 and _use_tactics(club, d.numbers[0])
		DELETE_TACTICS:
			return d.numbers.size() == 1 and _delete_tactics(club, d.numbers[0])
		RENAME_TACTICS:
			return d.numbers.size() == 1 and d.words.size() == 1 \
					and _rename_tactics(club, d.numbers[0], d.words[0])
		SET_TRAINING:
			return d.numbers.size() == 2 and _set_training(club, d.numbers[0], d.numbers[1])
		ANSWER:
			return d.numbers.size() == 2 and club == career.managed_club \
					and Inbox.answer(career, d.numbers[0], d.numbers[1])
		SET_SACKING:
			if d.numbers.size() != 1 or club != career.managed_club:
				return false
			career.can_be_sacked = d.numbers[0] == 1
			return true
		CALL_UP:
			return d.numbers.size() == 1 and CountyClubs.call_up(career, CountyClubs.own_county(career), d.numbers[0])
		DROP_PLAYER:
			return d.numbers.size() == 1 and CountyClubs.drop(career, CountyClubs.own_county(career), d.numbers[0])
		SET_PROFILE:
			return club == career.managed_club \
					and Bainisteoir.set_profile(career, ManagerForm.from_decision(d))
		LEARN:
			return d.numbers.size() == 1 and club == career.managed_club \
					and Bainisteoir.learn(career, d.numbers[0])
		PRESS_ANSWER:
			return d.numbers.size() == 1 and club == career.managed_club and Press.answer(career, d.numbers[0])
		SKIP_PRESS:
			return club == career.managed_club and Press.send_assistant(career)
		TALK:
			var spoken_to := place_of(club, d.numbers[0]) if d.numbers.size() == 2 else -1
			return spoken_to != -1 and ManManagement.talk_to(career, club.squad[spoken_to], d.numbers[1])
		TEAM_TALK:
			return d.numbers.size() == 1 and club == career.managed_club \
					and ManManagement.talk_to_team(career, d.numbers[0])
		OWN_TRAINING:
			var place := place_of(club, d.numbers[0]) if d.numbers.size() == 2 else -1
			if place == -1 or d.numbers[1] < 0 or d.numbers[1] > PlayerFactory.ATTRIBUTES.size():
				return false
			club.squad[place].own_training = d.numbers[1]
			return true
		SET_CAPTAIN:
			var before := DressingRoom.captain(club)
			if d.numbers.size() != 1 or not DressingRoom.set_captain(club, d.numbers[0]):
				return false
			if before != null:
				FallingOut.upset(before, FallingOut.Cause.CAPTAINCY)
			return true
		SET_TEACHER:
			return d.numbers.size() == 2 and DressingRoom.set_teacher(club, d.numbers[0], d.numbers[1])
		HIRE:
			return d.numbers.size() == 2 and Backroom.hire(club, d.numbers[0], d.numbers[1])
		LEAVE_TO_ASSISTANT:
			return d.numbers.size() == 2 and club == career.managed_club \
					and Delegation.leave(career, d.numbers[0], d.numbers[1] == 1)
		BUILD:
			return d.numbers.size() == 1 and Facilities.build(CountyClubs.own_county(career), d.numbers[0])
		ASK_BOARD:
			return d.numbers.size() == 1 and BoardFavours.ask(career, CountyClubs.own_county(career), d.numbers[0])
		READY:
			return d.numbers.size() == 1 and set_ready(career, d.numbers[0] == 1)
		CHANGE_COUNTY:
			return d.numbers.size() == 1 and QuickChampionship.change_county(career, club_by_id(career, d.numbers[0]))
	return career.world == Career.PRO and _deal(career, club, d)


static func set_ready(career: Career, is_ready: bool) -> bool:
	var m := career.managers[career.seat]
	if is_ready and (Managers.not_ready_because(m) != "" or career.is_gathering):
		return false
	m.is_ready = is_ready
	return true


static func _deal(career: Career, club: ClubData, d: ManagerDecision) -> bool:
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
			if d.numbers.size() != 2 or p not in club.squad or p.loan_from != 0:
				return false
			p.is_listed = d.numbers[1] == 1
			return true
		LOAN_IN:
			return LoanRules.borrow(career, p, club)
		LOAN_OUT:
			return club == career.managed_club and LoanRules.send(career, p)
		SCOUT:
			return d.numbers.size() == 2 \
					and Scouting.watch(career, club, p, d.numbers[1] == 1)
		RELEASE:
			return p in club.squad and ContractRules.release(career, p, club)
	return false


static func club_by_id(career: Career, id: int) -> ClubData:
	for clubs: Array[ClubData] in [career.clubs, career.county_clubs]:
		for club in clubs:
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


## Save a copy of the club's tactics, over any it already has by that name.
static func _save_tactics(club: ClubData, name: String) -> bool:
	name = name.strip_edges()
	if name.is_empty() or name.length() > LONGEST_NAME:
		return false
	var at := saved_place(club, name)
	if at == -1 and club.saved_tactics.size() >= MAX_SAVED:
		return false
	club.tactics.title = name
	var saved := TacticsEdits.copy(club.tactics)
	if at == -1:
		club.saved_tactics.append(saved)
	else:
		club.saved_tactics[at] = saved
	return true


static func _use_tactics(club: ClubData, at: int) -> bool:
	if at < 0 or at >= club.saved_tactics.size():
		return false
	club.tactics = TacticsEdits.copy(club.saved_tactics[at])
	return true


static func _delete_tactics(club: ClubData, at: int) -> bool:
	if at < 0 or at >= club.saved_tactics.size():
		return false
	if club.tactics.title == club.saved_tactics[at].title:
		club.tactics.title = ""
	club.saved_tactics.remove_at(at)
	return true


static func _rename_tactics(club: ClubData, at: int, name: String) -> bool:
	name = name.strip_edges()
	if at < 0 or at >= club.saved_tactics.size() or name.is_empty() \
			or name.length() > LONGEST_NAME or saved_place(club, name) != -1:
		return false
	if club.tactics.title == club.saved_tactics[at].title:
		club.tactics.title = name
	club.saved_tactics[at].title = name
	return true


## Where the club's saved tactics of this name are, or -1.
static func saved_place(club: ClubData, name: String) -> int:
	for i in club.saved_tactics.size():
		if club.saved_tactics[i].title == name:
			return i
	return -1


static func _set_training(club: ClubData, intensity: int, focus: int) -> bool:
	if intensity < 0 or intensity >= SquadLife.INTENSITY_NAMES.size() \
			or focus < 0 or focus >= SquadLife.FOCUS_NAMES.size():
		return false
	club.training_intensity = intensity
	club.training_focus = focus
	return true
