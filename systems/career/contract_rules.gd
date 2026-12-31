class_name ContractRules
extends RefCounted
## ContractRules — what players ask for to sign, renewing contracts, and letting players go.
## For professional careers.

## Longest contract, in seasons counting the current one.
const LONGEST := 5
const _PATIENCE := 3              ## offers turned down before they walk away
## A player rated this far above a club's reputation won't join it.
const _TOO_GOOD := 10
const _TOO_GOOD_IF_AVAILABLE := 16
## Share of the rest of a contract paid to a player released early, for up to a year.
const _PAYOFF := 0.4


## The weekly wage they would sign for at a club, for this many seasons. `home` is the club
## they are at now, or null.
static func wage_demand(career: Career, p: PlayerData, club: ClubData, seasons: int,
		home: ClubData) -> int:
	var wage := float(PlayerMarket.fair_wage(p))
	if home == club:
		wage = maxf(wage, p.wage) * (1.0 + (50 - p.morale) * 0.004)
	elif home != null:
		wage = maxf(wage, p.wage * 1.05) * clampf(1.0 + (home.reputation - club.reputation) * 0.025,
				0.9, 1.8)
	wage *= 1.0 + absi(seasons - 3) * 0.03
	return PlayerMarket.rounded(wage * whim(career, p, "wage", 0.06))


## Whether they would think about playing for the club at all.
static func is_interested(p: PlayerData, club: ClubData, home: ClubData) -> bool:
	if home == club:
		return p.morale >= 15 and not p.is_at_odds
	var limit := _TOO_GOOD if home != null and not p.is_listed else _TOO_GOOD_IF_AVAILABLE
	return SquadRules.natural_rating(p) <= club.reputation + limit


## Why a contract can't be offered at all, or "" if it can.
static func problem(career: Career, p: PlayerData, club: ClubData, wage: int, until: int) -> String:
	var home := TransferRules.club_of(career, p.id)
	var talk := TransferRules.talk_with(career, p.id)
	if talk != null and talk.is_over:
		return "%s has broken off talks until the next transfer window." % p.display_name
	if p.loan_from != 0:
		return "They are only on loan from %s." % LoanRules.owner_of(career, p).club_name
	if p.next_club != 0:
		return "They have agreed to join %s when the season ends." % (
				"you" if p.next_club == club.id else DecisionRules.club_by_id(career, p.next_club).club_name)
	if home == club and p.is_at_odds:
		return "%s isn't speaking to you." % p.display_name
	if wage < PlayerMarket.MIN_WAGE or until < career.season or until >= career.season + LONGEST:
		return "That is not a contract."
	if EarlyDeals.can_approach(career, p, club, home):
		return EarlyDeals.problem(career, club, wage, until)
	if wage - (p.wage if home == club else 0) > Finance.wage_room(club):
		return "That would break your wage budget."
	if home == club:
		return "" if until > p.contract_until else "They are already signed until %d." % p.contract_until
	if Managers.is_run_by_a_person(career, home) and not TransferRules.can_spare(home, p):
		return "%s can no longer spare them." % home.club_name
	if club.squad.size() >= TransferRules.MOST_PLAYERS:
		return "Your squad is full."
	if home != null and (talk == null or talk.fee < 0):
		return "Agree a fee with %s first." % home.club_name
	if home != null and not TransferRules.is_window_open(career):
		return "The transfer window is closed."
	if home != null and club.transfer_budget < talk.fee:
		return "You no longer have the budget for the fee."
	return ""


## Offer the managed club's contract. They sign at once if it is good enough, moving clubs if
## need be. Returns false, having changed nothing, if it can't be offered.
static func offer(career: Career, p: PlayerData, club: ClubData, wage: int, until: int) -> bool:
	if problem(career, p, club, wage, until) != "":
		return false
	var talk := TransferRules.talk_with(career, p.id, true)
	var home := TransferRules.club_of(career, p.id)
	if not is_interested(p, club, home):
		talk.is_over = true
		talk.answer = "%s doesn't want to play for you." % p.display_name
		return true
	var demand := wage_demand(career, p, club, until - career.season + 1, home)
	if wage < demand:
		_turn_down(talk, p, wage >= demand * 0.88)
		return true
	if EarlyDeals.can_approach(career, p, club, home):
		EarlyDeals.agree(career, p, home, club, wage, until)
		talk.answer = "%s will join you when the season ends." % p.display_name
		return true
	sign_player(p, wage, until)
	if home == club:
		p.morale = mini(p.morale + 10, 100)
		talk.answer = "%s has signed a new contract until %d." % [p.display_name, until]
	else:
		TransferRules.move(career, p, home, club, maxi(talk.fee, 0))
		Inbox.tell(career, home, "%s has joined %s" % [p.display_name, club.club_name],
				"The fee was %s." % PlayerMarket.money_text(maxi(talk.fee, 0)))
		talk.is_signing = true
		talk.answer = "%s has joined you!" % p.display_name
	talk.fee = -1
	talk.refusals = 0
	return true


## Renew every contract at the managed club that ends this season, for what the player asks,
## best players first and as far as the wage budget goes. Returns what came of it.
static func renew_all(career: Career) -> String:
	var club := career.managed_club
	var ending := club.squad.filter(func(p: PlayerData) -> bool:
		return p.contract_until == career.season and p.loan_from == 0)
	ending.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return SquadRules.natural_rating(a) > SquadRules.natural_rating(b))
	var signed: Array[String] = []
	var not_signed: Array[String] = []
	for p: PlayerData in ending:
		var until := career.season + (1 if p.age >= 31 else 2)
		var wage := wage_demand(career, p, club, until - career.season + 1, club)
		if is_interested(p, club, club) and offer(career, p, club, wage, until):
			signed.append(p.display_name)
		else:
			not_signed.append(p.display_name)
	var out := "Signed: %s." % (", ".join(signed) if not signed.is_empty() else "nobody")
	if not not_signed.is_empty():
		out += "\nNot signed: %s." % ", ".join(not_signed)
	return out


static func sign_player(p: PlayerData, wage: int, until: int) -> void:
	p.wage = wage
	p.contract_until = until


static func payoff(career: Career, p: PlayerData) -> int:
	var years := p.contract_until - career.season
	var weeks := maxi(LeagueRules.last_round(career) - career.current_round, 0) if years <= 0 \
			else Finance.WEEKS_IN_YEAR
	return roundi(p.wage * weeks * _PAYOFF)


## End a player's contract early, paying them off. Returns false if the club can't spare them.
static func release(career: Career, p: PlayerData, club: ClubData) -> bool:
	if not TransferRules.can_spare(club, p):
		return false
	var cost := payoff(career, p)
	club.balance -= cost
	club.accounts.payoffs += cost
	let_go(career, p, club)
	return true


## Take a player off a club's books and make them a free agent.
static func let_go(career: Career, p: PlayerData, club: ClubData) -> void:
	SquadRules.remove(club, p)
	Scouting.remember(career, club, p)
	p.is_listed = false
	p.wage = 0
	p.contract_until = 0
	EarlyDeals.forget(p)
	career.free_agents.append(p)


static func _turn_down(talk: TransferTalk, p: PlayerData, was_close: bool) -> void:
	talk.refusals += 1
	if talk.refusals >= _PATIENCE:
		talk.is_over = true
		talk.answer = "%s has had enough and has broken off talks." % p.display_name
	else:
		talk.answer = "%s wants %s more." % [p.display_name, "a little" if was_close else "a good deal"]


## A number near 1 that is always the same for a player in a season, so that a deal can't be
## improved by asking again.
static func whim(career: Career, p: PlayerData, about: String, spread: float) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, p.id, about])
	return rng.randf_range(1.0 - spread, 1.0 + spread)
