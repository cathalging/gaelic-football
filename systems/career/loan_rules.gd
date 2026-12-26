class_name LoanRules
extends RefCounted
## LoanRules — borrowing players until the end of the season, and lending them out to play. For
## professional careers.
##
## A borrowed player is in the squad of the club they play for, which pays their wages, and
## PlayerData.loan_from says whose they are. They can't be sold, released or given a contract
## until they are back. Two managers in the same career can't lend to each other.

## Clubs lend players up to this age, and older ones they want to be rid of.
const _YOUNG := 23
const MOST_BORROWED := 3
## Chance that a club nobody manages lends somebody out in a week of a window.
const _LENDS := 0.12
## Borrowed players must be at most this far above a club's reputation to come.
const _TOO_GOOD := 6


static func owner_of(career: Career, p: PlayerData) -> ClubData:
	return DecisionRules.club_by_id(career, p.loan_from) if p.loan_from != 0 else null


static func borrowed(club: ClubData) -> Array[PlayerData]:
	return club.squad.filter(func(p: PlayerData) -> bool: return p.loan_from != 0)


## Whether `owner` would lend a player to `club` now, and `club` can take them.
static func can_borrow(career: Career, p: PlayerData, owner: ClubData, club: ClubData) -> bool:
	return owner != null and owner != club and p.loan_from == 0 \
			and not Managers.is_run_by_a_person(career, owner) \
			and TransferRules.is_window_open(career) \
			and (p.age <= _YOUNG or p.is_listed) and p.injury_weeks == 0 \
			and p.contract_until >= career.season \
			and TransferRules.can_spare(owner, p) and not _is_starter(owner, p) \
			and SquadRules.natural_rating(p) <= club.reputation + _TOO_GOOD \
			and club.squad.size() < TransferRules.MOST_PLAYERS \
			and borrowed(club).size() < MOST_BORROWED \
			and p.wage <= Finance.wage_room(club)


## Borrow a player for the managed club. Returns false, having changed nothing, if their club
## won't have it.
static func borrow(career: Career, p: PlayerData, club: ClubData) -> bool:
	var owner := TransferRules.club_of(career, p.id)
	if not can_borrow(career, p, owner, club):
		return false
	lend(p, owner, club)
	var talk := TransferRules.talk_with(career, p.id, true)
	talk.is_signing = true
	talk.answer = "%s has joined you on loan until the end of the season." % p.display_name
	return true


## The clubs nobody manages lend each other young players who aren't getting a game. Call in a
## transfer window.
static func between_clubs(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "loans"])
	for owner in career.clubs:
		if Managers.is_run_by_a_person(career, owner) or rng.randf() >= _LENDS:
			continue
		var best: PlayerData = null
		for p in owner.squad.slice(SquadRules.STARTERS):
			if p.age <= _YOUNG and Managers.owner_of(career, p) == null and TransferRules.can_spare(owner, p) \
					and (best == null or p.potential > best.potential):
				best = p
		var club := _best_club(career, best, owner) if best != null else null
		if club != null:
			lend(best, owner, club)
			SquadRules.pick_best(club)


## The club where one of the managed club's young players would get the best football, or null
## if they can't go or nobody would play them.
static func best_club_for(career: Career, p: PlayerData) -> ClubData:
	return _best_club(career, p, career.managed_club)


static func _best_club(career: Career, p: PlayerData, owner: ClubData) -> ClubData:
	if p.age > _YOUNG or p not in owner.squad or p.injury_weeks > 0 or p.loan_from != 0 \
			or not TransferRules.is_window_open(career) or not TransferRules.can_spare(owner, p):
		return null
	var best: ClubData = null
	for club in career.clubs:
		if club == owner or club.balance < 0 or Managers.is_run_by_a_person(career, club) or club.squad.size() >= TransferRules.MOST_PLAYERS \
				or borrowed(club).size() >= MOST_BORROWED or p.wage > Finance.wage_room(club):
			continue
		if SquadRules.natural_rating(p) > ClubAI.weakest_starter(club, p.position) + 1 \
				and p.position in SquadRules.line_up(club) \
				and (best == null or club.reputation > best.reputation):
			best = club
	return best


## Send one of the managed club's players on loan. Returns false, having changed nothing, if
## nobody would play them.
static func send(career: Career, p: PlayerData) -> bool:
	var club := best_club_for(career, p)
	if club == null:
		return false
	lend(p, career.managed_club, club)
	SquadRules.pick_best(club)
	Inbox.post(career, Inbox.NEWS, "%s goes to %s on loan" % [p.display_name, club.club_name],
			"%s will play for %s until the end of the season. They pay the wages, and regular football should bring the player on.\n\nYou can see how it is going under Out on loan on the Transfers screen." % [
			p.display_name, club.club_name])
	return true


## Move a player to `club` until the end of the season.
static func lend(p: PlayerData, owner: ClubData, club: ClubData) -> void:
	p.loan_from = owner.id
	_change_squad(p, owner, club)


static func _change_squad(p: PlayerData, from: ClubData, to: ClubData) -> void:
	SquadRules.remove(from, p)
	to.squad.append(p)
	p.is_listed = false
	p.weeks_out = 0
	p.promise_weeks = 0
	p.promised_starts = 0


## Send every borrowed player home. Returns everyone who went home.
static func end_all(career: Career) -> Array[PlayerData]:
	var back: Array[PlayerData] = []
	for club in career.clubs:
		for p in borrowed(club):
			var owner := owner_of(career, p)
			p.loan_from = 0
			_change_squad(p, club, owner)
			back.append(p)
	return back


static func _is_starter(club: ClubData, p: PlayerData) -> bool:
	return club.squad.find(p) < SquadRules.STARTERS
