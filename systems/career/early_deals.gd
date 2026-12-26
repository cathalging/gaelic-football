class_name EarlyDeals
extends RefCounted
## EarlyDeals — signing players for next season when their contract is running out. Once a
## season's last transfer window has closed, any club can agree with a player in the last
## season of their contract that they join it for nothing when the season ends. For professional
## careers.
##
## PlayerData.next_club, next_wage and next_until hold what was agreed. The player stays where
## they are until ProSeason.turn_over().

## Chance that a club nobody manages tries to sign somebody in a week.
const _ACTIVE := 0.07
const _SEASONS := 3
## Chance that a club nobody manages ties down a player worth keeping before others can ask.
const _RENEWS := 0.75
## How much better than their weakest starter such a player must be.
const _IMPROVES_BY := 2


static func is_open(career: Career) -> bool:
	return career.world == Career.PRO and career.current_round > TransferRules.WINDOWS[-1][1] \
			and not LeagueRules.is_season_over(career)


## Whether a club may talk to a player of another club about next season.
static func can_approach(career: Career, p: PlayerData, club: ClubData, home: ClubData) -> bool:
	return p.contract_until == career.season and home != null and home != club \
			and p.next_club == 0 and p.loan_from == 0 \
			and p.age + 1 < PlayerGrowth.RETIRES_AT and Managers.owner_of(career, p) == null \
			and is_open(career)


## Everyone who has agreed to join a club.
static func arrivals(career: Career, club: ClubData) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for other in career.clubs:
		for p in other.squad:
			if p.next_club == club.id:
				out.append(p)
	return out


## Why these terms can't be offered, or "" if they can.
static func problem(career: Career, club: ClubData, wage: int, until: int) -> String:
	var coming := arrivals(career, club)
	var promised := 0
	for p in coming:
		promised += p.next_wage
	if until <= career.season:
		return "It has to cover next season."
	if wage + promised > Finance.wage_room(club):
		return "That would break your wage budget."
	if club.squad.size() + coming.size() >= TransferRules.MOST_PLAYERS:
		return "Your squad is full."
	return ""


static func agree(career: Career, p: PlayerData, home: ClubData, club: ClubData, wage: int,
		until: int) -> void:
	p.next_club = club.id
	p.next_wage = wage
	p.next_until = until
	p.is_listed = false
	Inbox.tell(career, home, "%s will leave for %s" % [p.display_name, club.club_name],
			"%s's contract ends this season, and they have agreed to join %s for nothing. They play for you until then." % [
			p.display_name, club.club_name])


## Move a player whose contract has ended to the club they agreed to join.
static func carry_out(career: Career, p: PlayerData, from: ClubData) -> ClubData:
	var club := DecisionRules.club_by_id(career, p.next_club)
	TransferRules.move(career, p, from, club, 0)
	ContractRules.sign_player(p, p.next_wage, p.next_until)
	forget(p)
	return club


static func forget(p: PlayerData) -> void:
	p.next_club = 0
	p.next_wage = 0
	p.next_until = 0


## Other clubs look for somebody to sign for next season.
static func after_week(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "early deals"])
	if career.current_round == TransferRules.WINDOWS[-1][1]:
		_renew(career, rng)
	if not is_open(career):
		return
	var available := _available(career)
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club) or rng.randf() >= _ACTIVE or club.balance < 0:
			continue
		var role := ClubAI.weakest_role(club, rng)
		var weakest := ClubAI.weakest_starter(club, role)
		for row: Array in available:
			var p: PlayerData = row[0]
			var home: ClubData = row[1]
			if row[2] < weakest + _IMPROVES_BY:
				break   # they are in order, and nobody after this is better
			if p.position != role or p.next_club != 0 or home == club \
					or not ContractRules.is_interested(p, club, home):
				continue
			var until := career.season + _SEASONS
			var wage := ContractRules.wage_demand(career, p, club, _SEASONS + 1, home)
			if problem(career, club, wage, until) == "":
				agree(career, p, home, club, wage, until)
				break


## Clubs keep most of the players they want before anyone else can talk to them.
static func _renew(career: Career, rng: RandomNumberGenerator) -> void:
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club):
			continue
		for p in club.squad:
			if p.contract_until == career.season and p.loan_from == 0 and Managers.owner_of(career, p) == null \
					and ProSeason.is_worth_keeping(club, p) and rng.randf() < _RENEWS:
				ContractRules.sign_player(p, PlayerMarket.fair_wage(p),
						career.season + rng.randi_range(1, ContractRules.LONGEST - 1))


## Everyone whose contract is ending, best first: [player, club, rating].
static func _available(career: Career) -> Array[Array]:
	var out: Array[Array] = []
	for club in career.clubs:
		for p in club.squad:
			if can_approach(career, p, null, club):
				out.append([p, club, SquadRules.natural_rating(p)])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[2] > b[2] if a[2] != b[2] else a[0].id < b[0].id)
	return out
