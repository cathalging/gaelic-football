class_name TransferRules
extends RefCounted
## TransferRules — moving players between clubs: when it is allowed, what clubs ask for, bids,
## and carrying a transfer out. For professional careers.

## First and last week of each window. The time before a season counts as its first week.
const WINDOWS: Array[Array] = [[1, 2], [10, 12]]
const FEWEST_PLAYERS := 20
const MOST_PLAYERS := 32
## Fewest a club keeps of each role.
const FEWEST_OF := {"GK": 2, "DEF": 7, "MID": 3, "FWD": 7}
const _PATIENCE := 3   ## bids turned down before a club stops listening
## A bid this far under the asking price insults them.
const _INSULT := 0.7


# ── Finding people ─────────────────────────────────────────────────────────────

## The club a player is at, or null for a free agent.
static func club_of(career: Career, player_id: int) -> ClubData:
	for club in career.clubs:
		for p in club.squad:
			if p.id == player_id:
				return club
	return null


static func player_by_id(career: Career, player_id: int) -> PlayerData:
	for club in career.clubs:
		for p in club.squad:
			if p.id == player_id:
				return p
	for p in career.free_agents:
		if p.id == player_id:
			return p
	return null


static func talk_with(career: Career, player_id: int, start_one: bool = false) -> TransferTalk:
	for talk in career.talks:
		if talk.player_id == player_id:
			return talk
	if not start_one:
		return null
	var talk := TransferTalk.new()
	talk.player_id = player_id
	career.talks.append(talk)
	return talk


# ── Windows ────────────────────────────────────────────────────────────────────

static func is_window_open(career: Career) -> bool:
	return is_window_open_in(career.current_round)


static func is_window_open_in(round_number: int) -> bool:
	return WINDOWS.any(func(w: Array) -> bool: return round_number >= w[0] and round_number <= w[1])


## "Transfer window open until round 2", or when the next one opens.
static func window_text(career: Career) -> String:
	for w in WINDOWS:
		if career.current_round <= w[1]:
			if career.current_round < w[0]:
				return "The transfer window opens before round %d." % w[0]
			return "The transfer window is open until round %d is played." % w[1]
	return "The window is closed. Look for contracts ending."


# ── Bids ───────────────────────────────────────────────────────────────────────

## What a player's club wants for them.
static func asking_price(career: Career, p: PlayerData, club: ClubData) -> int:
	if club == null:
		return 0
	var better := 0
	for other in club.squad:
		better += int(SquadRules.natural_rating(other) > SquadRules.natural_rating(p))
	var price := float(PlayerMarket.value(p, career.season))
	if p.is_listed:
		price *= 0.8
	elif better < 3:
		price *= 1.6
	elif better < SquadRules.STARTERS:
		price *= 1.25
	return PlayerMarket.rounded(price * ContractRules.whim(career, p, "price", 0.08))


static func can_spare(club: ClubData, p: PlayerData) -> bool:
	if club.squad.size() <= FEWEST_PLAYERS or p.loan_from != 0 or p.next_club != 0:
		return false
	var same := club.squad.filter(func(o: PlayerData) -> bool: return o.position == p.position)
	return same.size() > FEWEST_OF[p.position]


## Why a bid can't be made, or "" if it can.
static func problem(career: Career, p: PlayerData, buyer: ClubData, fee: int) -> String:
	var seller := club_of(career, p.id)
	var talk := talk_with(career, p.id)
	if seller == null or seller == buyer:
		return "There is nobody to bid to."
	if p.loan_from == buyer.id:
		return "They are yours, and back at the end of the season."
	if p.loan_from != 0:
		return "They are on loan from %s." % LoanRules.owner_of(career, p).club_name
	if not is_window_open(career):
		return window_text(career)
	if talk != null and talk.is_over:
		return "They won't talk to you again until the next window."
	if fee <= 0 or fee > buyer.transfer_budget:
		return "That is more than your transfer budget."
	if buyer.squad.size() >= MOST_PLAYERS:
		return "Your squad is full."
	if Managers.is_run_by_a_person(career, seller):
		return ManagerBids.problem(career, p, buyer, seller)
	return ""


## Bid for a player. The club answers at once, in the talk, unless a person manages it. Returns false, having changed
## nothing, if the bid can't be made.
static func bid(career: Career, p: PlayerData, buyer: ClubData, fee: int) -> bool:
	if problem(career, p, buyer, fee) != "":
		return false
	var seller := club_of(career, p.id)
	var talk := talk_with(career, p.id, true)
	if Managers.is_run_by_a_person(career, seller):
		ManagerBids.make(career, p, buyer, seller, fee)
		return true
	var price := asking_price(career, p, seller)
	if not can_spare(seller, p):
		talk.is_over = true
		talk.answer = "%s can't spare them." % seller.club_name
	elif fee >= price * 0.95:
		talk.fee = fee
		talk.refusals = 0
		talk.answer = "%s accept %s. Now agree a contract." % [seller.club_name,
				PlayerMarket.money_text(fee)]
	else:
		talk.refusals += 2 if fee < price * _INSULT else 1
		if talk.refusals >= _PATIENCE:
			talk.is_over = true
			talk.answer = "%s have stopped listening." % seller.club_name
		else:
			talk.answer = "%s turn it down. They want about %s." % [seller.club_name,
					PlayerMarket.money_text(price)]
	return true


# ── Moving ─────────────────────────────────────────────────────────────────────

## Move a player between clubs, and the fee the other way. Either club can be null.
static func move(career: Career, p: PlayerData, from: ClubData, to: ClubData, fee: int) -> void:
	if from != null:
		SquadRules.remove(from, p)
		Scouting.remember(career, from, p)
		from.balance += fee
		from.accounts.sales += fee
		from.transfer_budget += roundi(fee * 0.8)   # the board keeps a little
	else:
		career.free_agents.erase(p)
	to.squad.append(p)
	to.balance -= fee
	to.accounts.fees += fee
	to.transfer_budget = maxi(to.transfer_budget - fee, 0)
	p.joined_season = career.season
	p.is_listed = false
	p.weeks_out = 0
	p.promise_weeks = 0
	p.promised_starts = 0
	p.morale = clampi(p.morale + 10, 55, 100)


## Talks end when a window closes.
static func after_week(career: Career) -> void:
	for w in WINDOWS:
		if career.current_round == w[1]:
			career.talks.clear()
