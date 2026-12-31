class_name ClubAI
extends RefCounted
## ClubAI — how the clubs nobody manages do business in a transfer window: finding what they
## lack, buying it if they can afford to, and bidding for the managers' players.
##
## Prices, wages and who will join are the same rules as for a manager (TransferRules and
## ContractRules).

## Chance that a club looks for a player in a week of a window.
const _ACTIVE := 0.35
const _LOOKED_AT := 60         ## most candidates a club considers at a time
const _OVER_THE_HILL := 31     ## clubs don't pay fees for players older than this
## How much better than their weakest starter a signing must be, and the widest gap they dream of.
const _IMPROVES_BY := 2
const _REACH := 12
const _BACKS_WITHIN := 3
const _HEADLINES := 6          ## biggest deals told of in the news
## Rounds of business before a season starts.
const PRE_SEASON_ROUNDS := 3


## A week of business. `bids_allowed` = the manager would still have time to answer a bid.
static func do_business(career: Career, tick: String, bids_allowed: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "transfers", tick])
	var market := _market(career)
	var deals: Array[Array] = []   # [player, from, to, fee]
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club) or rng.randf() >= _ACTIVE \
				or club.squad.size() >= TransferRules.MOST_PLAYERS - 2:
			continue
		var found := _find_signing(career, club, market, rng)
		if found.is_empty():
			continue
		var p: PlayerData = found[1]
		var seller: ClubData = found[2]
		if Managers.is_run_by_a_person(career, seller):
			if bids_allowed:
				Managers.as_manager_of(career, seller, _bid_for.bind(career, p, club, found[3]))
			continue
		_sign(career, p, seller, club, found[3], rng)
		deals.append([p, seller, club, found[3]])
		found[2] = club   # where the rest of the week's shoppers will find them
	_tell_news(career, deals)


## Every player who could move, by role, best first: [rating, player, club, asking price].
static func _market(career: Career) -> Dictionary:
	var out := {}
	for role in SquadRules.ROLES:
		out[role] = []
	for club in career.clubs:
		for p in club.squad:
			if Managers.owner_of(career, p) != null:
				continue   # PlayerDeals brings them their offers
			if p.joined_season == career.season and not p.is_listed:
				continue   # nobody sells somebody they have only just signed
			if p.loan_from == 0 and (p.age <= _OVER_THE_HILL or p.is_listed):
				out[p.position].append([SquadRules.natural_rating(p), p, club, -1])
	for p in career.free_agents:
		out[p.position].append([SquadRules.natural_rating(p), p, null, 0])
	for role in SquadRules.ROLES:
		out[role].sort_custom(func(a: Array, b: Array) -> bool:
			return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	return out


## The best player the club can get for the place it most needs to fill, as a row of the
## market, or nothing.
static func _find_signing(career: Career, club: ClubData, market: Dictionary,
		rng: RandomNumberGenerator) -> Array:
	var role := weakest_role(club, rng)
	if role == "GK" and _backs_keeper(career, club):
		return []
	var weakest := weakest_starter(club, role)
	var room := Finance.wage_room(club)
	var best := []
	var best_score := 0.0
	var looked := 0
	for row: Array in market[role]:
		var rating: int = row[0]
		if rating > weakest + _REACH or row[2] == club:
			continue
		if rating < weakest + _IMPROVES_BY or looked >= _LOOKED_AT:
			break
		looked += 1
		var p: PlayerData = row[1]
		var seller: ClubData = row[2]
		if p.injury_weeks > 4 or not ContractRules.is_interested(p, club, seller):
			continue
		var price := TransferRules.asking_price(career, p, seller)
		if price > club.transfer_budget or (seller != null and not TransferRules.can_spare(seller, p)) \
				or ContractRules.wage_demand(career, p, club, 3, seller) > room:
			continue
		var promise := maxf(p.potential - rating, 0.0) * 0.4 if p.age < 24 else 0.0
		var cost := float(price) / maxi(club.transfer_budget, 1)
		var score := rating - weakest + promise - cost * 4.0 - maxi(p.age - 27, 0) * 0.7 \
				+ rng.randf_range(0.0, 3.0)
		if score > best_score:
			best = row
			best_score = score
			best[3] = price
	return best


## Whether the club has a person's own goalkeeper who is nearly as good as any it has, so that nobody is
## bought to take their place.
static func _backs_keeper(career: Career, club: ClubData) -> bool:
	return career.is_player_career() and club.squad.any(func(p: PlayerData) -> bool:
		return p.position == "GK" and Managers.owner_of(career, p) != null \
				and SquadRules.natural_rating(p) >= weakest_starter(club, "GK") - _BACKS_WITHIN)


## The role where the starters fall furthest short of the rest of the team.
static func weakest_role(club: ClubData, rng: RandomNumberGenerator) -> String:
	var sums := {}
	var roles := SquadRules.line_up(club)
	for i in SquadRules.STARTERS:
		var role := roles[i]
		var so_far: Array = sums.get(role, [0, 0])
		sums[role] = [so_far[0] + SquadRules.rating(club.squad[i], role), so_far[1] + 1]
	var weakest := ""
	var lowest := INF
	for role: String in sums:
		var average: float = float(sums[role][0]) / sums[role][1] + rng.randf_range(-4.0, 4.0)
		if average < lowest:
			weakest = role
			lowest = average
	return weakest


static func weakest_starter(club: ClubData, role: String) -> int:
	var lowest := 100
	var roles := SquadRules.line_up(club)
	for i in SquadRules.STARTERS:
		if roles[i] == role:
			lowest = mini(lowest, SquadRules.rating(club.squad[i], role))
	return lowest


static func _sign(career: Career, p: PlayerData, from: ClubData, to: ClubData, fee: int,
		rng: RandomNumberGenerator) -> void:
	var wage := ContractRules.wage_demand(career, p, to, 3, from)
	TransferRules.move(career, p, from, to, fee)
	ContractRules.sign_player(p, wage, career.season + rng.randi_range(2, ContractRules.LONGEST - 1))
	for club: ClubData in [from, to]:
		if club != null:
			SquadRules.pick_best(club)


static func _bid_for(career: Career, p: PlayerData, buyer: ClubData, fee: int) -> void:
	for m in career.inbox:
		if m.kind == Inbox.BID and m.player_id == p.id and m.season == career.season:
			return   # one club at a time, and none again once turned down
	var offer := PlayerMarket.rounded(fee * 0.95)
	var m := Inbox.ask(career, Inbox.BID, "%s bid %s for %s" % [buyer.club_name,
			PlayerMarket.money_text(offer), p.display_name],
			"%s of the %s want to sign %s, who is rated %d and worth about %s.\n\nYou have a week to answer." % [
			buyer.club_name, LeagueRules.league_of(career, buyer).league_name + " league",
			p.display_name, SquadRules.natural_rating(p),
			PlayerMarket.money_text(PlayerMarket.value(p, career.season))],
			["Accept %s" % PlayerMarket.money_text(offer),
			"Ask for %s" % PlayerMarket.money_text(counter(offer)), "Turn it down"], 1)
	m.player_id = p.id
	m.club_id = buyer.id
	m.amount = offer


static func counter(offer: int) -> int:
	return PlayerMarket.rounded(offer * 1.2)


## Carry out the manager's answer to a bid: 0 accept, 1 ask for more, 2 turn it down. Returns
## false, having changed nothing, if the deal can't be done.
static func answer_bid(career: Career, m: InboxMessage, choice: int) -> bool:
	var seller := career.managed_club
	var buyer := DecisionRules.club_by_id(career, m.club_id)
	var place := DecisionRules.place_of(seller, m.player_id)
	if buyer == null or place == -1:
		return false
	var p := seller.squad[place]
	if Managers.is_run_by_a_person(career, buyer):
		return ManagerBids.answer(career, m, p, buyer, choice)
	if choice == 2:
		if buyer.reputation > seller.reputation + 3:
			p.morale = maxi(p.morale - 10, 0)
			FallingOut.upset(p, FallingOut.Cause.MOVE)
			m.text += "\n\n%s had hoped to go." % p.display_name
		return true
	var fee := m.amount
	if not TransferRules.is_window_open(career) or not TransferRules.can_spare(seller, p):
		return false
	if choice == 1:
		fee = counter(m.amount)
		var limit := m.amount * ContractRules.whim(career, p, "limit", 0.2) * 1.12
		if fee > limit or fee > buyer.transfer_budget:
			m.text += "\n\n%s won't pay that, and have looked elsewhere." % buyer.club_name
			return true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, m.id, "sale"])
	_sign(career, p, seller, buyer, fee, rng)
	m.text += "\n\n%s has joined %s for %s." % [p.display_name, buyer.club_name,
			PlayerMarket.money_text(fee)]
	return true


static func _tell_news(career: Career, deals: Array[Array]) -> void:
	var paid := deals.filter(func(d: Array) -> bool: return d[3] > 0)
	if paid.is_empty():
		return
	paid.sort_custom(func(a: Array, b: Array) -> bool:
		return a[3] > b[3] if a[3] != b[3] else a[0].id < b[0].id)
	var lines: Array[String] = []
	for d in paid.slice(0, _HEADLINES):
		lines.append("%s, %d: %s to %s, %s" % [d[0].display_name, d[0].age, d[1].club_name,
				d[2].club_name, PlayerMarket.money_text(d[3])])
	Inbox.tell_everyone(career, "%s joins %s for %s" % [paid[0][0].display_name,
			paid[0][2].club_name, PlayerMarket.money_text(paid[0][3])],
			"The biggest deals this week:\n\n" + "\n".join(lines))
