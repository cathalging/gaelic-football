class_name ProSeason
extends RefCounted
## ProSeason — what happens to professional squads between seasons: players retire, contracts
## run out, youngsters come up from the academy, and clubs trim what they don't need.

const _INTAKE := 3
const _INTAKE_AGES := Vector2i(16, 18)
## Best and worst potential of a youngster, around the club's reputation, and what each academy
## level above or below the middle adds.
const _YOUTH_SPREAD := Vector2i(-16, 6)
const _ACADEMY_WORTH := 1.5
## Clubs keep about this many.
const _COMFORTABLE := 27
const _FREE_AGENTS_KEPT := 90
## Weeks into a season when the manager is told whose contracts are running out.
const CONTRACT_WARNINGS: Array[int] = [6, 12]


## What happened to one club's squad between seasons, to tell its manager.
class SquadChanges:
	var retired: Array[PlayerData] = []
	var left: Array[PlayerData] = []
	var joined: Array[PlayerData] = []
	var back: Array[PlayerData] = []
	var intake: Array[PlayerData] = []


## Turn every squad over into the career's new season.
static func turn_over(career: Career, rng: RandomNumberGenerator) -> void:
	var changes: Dictionary[ClubData, SquadChanges] = {}   # for the clubs that people run
	if not career.is_player_career():
		for m in career.managers:
			changes[m.club] = SquadChanges.new()
	var back := LoanRules.end_all(career)
	var old_free_agents := career.free_agents.duplicate()
	var leaving: Array[Array] = []   # [player, club] of those who agreed to join another
	for club in career.clubs:
		for p: PlayerData in club.squad.duplicate():
			p.age += 1
			SquadLife.new_season(p)
			if p.age >= PlayerGrowth.RETIRES_AT:
				SquadRules.remove(club, p)
				if changes.has(club):
					changes[club].retired.append(p)
			elif p.next_club != 0:
				leaving.append([p, club])
			elif p.contract_until < career.season and Managers.owner_of(career, p) == null:
				if not changes.has(club) and is_worth_keeping(club, p):
					ContractRules.sign_player(p, PlayerMarket.fair_wage(p),
							career.season + rng.randi_range(1, ContractRules.LONGEST - 1))
				else:
					ContractRules.let_go(career, p, club)
					if changes.has(club):
						changes[club].left.append(p)
	for row in leaving:
		var p: PlayerData = row[0]
		var from: ClubData = row[1]
		var to := EarlyDeals.carry_out(career, p, from)
		if changes.has(from):
			changes[from].left.append(p)
		if changes.has(to):
			changes[to].joined.append(p)
	_thin_free_agents(career, career.free_agents.filter(func(p: PlayerData) -> bool:
		return p not in old_free_agents))
	for club in career.clubs:
		var youngsters := _bring_up(career, club, rng)
		if changes.has(club):
			changes[club].intake = youngsters
			changes[club].back.assign(back.filter(func(p: PlayerData) -> bool: return p in club.squad))
		else:
			_trim(career, club)
			SquadRules.pick_best(club)
	career.free_agents.resize(mini(career.free_agents.size(), _FREE_AGENTS_KEPT * 2))
	if not career.is_player_career():
		Managers.each_in_turn(career, func() -> void:
			_tell_manager(career, changes[career.managed_club]))


static func after_week(career: Career) -> void:
	if career.is_player_career() or career.current_round not in CONTRACT_WARNINGS:
		return
	var names: Array[String] = []
	for p in career.managed_club.squad:
		if p.contract_until == career.season and p.loan_from == 0 and p.next_club == 0:
			names.append("%s, %d, rated %d" % [p.display_name, p.age, SquadRules.natural_rating(p)])
	if not names.is_empty():
		Inbox.ask(career, Inbox.CONTRACTS, ("%d contracts run out this season" % names.size()) if names.size() > 1 \
				else "A contract runs out this season",
				"These players leave for nothing at the end of the season unless they get a new contract, and other clubs can sign them for next season once the last transfer window has closed. You can deal with each one on the Squad screen.\n\n%s" \
				% "\n".join(names), ["Offer them all what they ask for", "I'll see to it"], 30)


## Youngsters for a club: a yearly intake, and enough to fill any role that is short.
static func _bring_up(career: Career, club: ClubData, rng: RandomNumberGenerator) -> Array[PlayerData]:
	var roles: Array[String] = []
	for role: String in TransferRules.FEWEST_OF:
		var have := club.squad.filter(func(p: PlayerData) -> bool: return p.position == role).size()
		for _i in TransferRules.FEWEST_OF[role] - have:
			roles.append(role)
	const LIKELY: Array[String] = ["GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "FWD", "FWD", "FWD", "FWD"]
	while roles.size() < _INTAKE + int(club.academy >= 4) \
			or club.squad.size() + roles.size() < TransferRules.FEWEST_PLAYERS + 2:
		roles.append(LIKELY[rng.randi_range(0, LIKELY.size() - 1)])
	var out: Array[PlayerData] = []
	for role in roles:
		var potential := club.reputation + rng.randi_range(_YOUTH_SPREAD.x, _YOUTH_SPREAD.y) \
				+ roundi((club.academy - 3) * _ACADEMY_WORTH)
		var p := PlayerFactory.make(career, club, role, rng.randi_range(_INTAKE_AGES.x, _INTAKE_AGES.y),
				potential, ProWorld.nationality_for(club, rng), rng)
		p.season_start_rating = SquadRules.natural_rating(p)
		ContractRules.sign_player(p, PlayerMarket.fair_wage(p), career.season + 2)
		club.squad.append(p)
		out.append(p)
	return out


static func is_worth_keeping(club: ClubData, p: PlayerData) -> bool:
	if p.age < 23:
		return p.potential >= club.reputation - 8
	return SquadRules.natural_rating(p) >= club.reputation - 9


## Let the least useful go until the squad is a comfortable size, and list one or two more.
static func _trim(career: Career, club: ClubData) -> void:
	var by_use := club.squad.duplicate()
	by_use.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		var x := _use(a)
		var y := _use(b)
		return x < y if x != y else a.id < b.id)
	for p: PlayerData in by_use:
		p.is_listed = false
		if club.squad.size() > _COMFORTABLE and Managers.owner_of(career, p) == null \
				and TransferRules.can_spare(club, p):
			ContractRules.let_go(career, p, club)
	if club.balance < 0:   # sell people worth something
		by_use = club.squad.duplicate()
		by_use.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return a.wage > b.wage)
	for p: PlayerData in by_use.slice(0, 4):
		p.is_listed = p in club.squad and p.age >= 22 and Managers.owner_of(career, p) == null


static func _use(p: PlayerData) -> float:
	return SquadRules.natural_rating(p) + maxf(p.potential - SquadRules.natural_rating(p), 0.0) * 0.6 \
			- maxi(p.age - 31, 0) * 2.0


## A year older too. The oldest give up, and only the best of the rest stay on the market.
static func _thin_free_agents(career: Career, new_ones: Array[PlayerData]) -> void:
	var kept: Array[PlayerData] = []
	for p in career.free_agents:
		if p not in new_ones:
			p.age += 1
			SquadLife.new_season(p)
		if p.age < 33:
			kept.append(p)
	kept.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return _use(a) > _use(b) if _use(a) != _use(b) else a.id < b.id)
	career.free_agents.assign(kept.slice(0, _FREE_AGENTS_KEPT))


static func _tell_manager(career: Career, squad: SquadChanges) -> void:
	var parts: Array[String] = []
	for group: Array in [["Retired", squad.retired], ["Left when their contracts ran out", squad.left],
			["Joined from other clubs", squad.joined], ["Back from loan", squad.back], ["Up from the academy", squad.intake]]:
		if not group[1].is_empty():
			parts.append("%s:\n%s" % [group[0], "\n".join(group[1].map(func(p: PlayerData) -> String:
				return "%s, %d, %s, rated %d" % [p.display_name, p.age,
						PlayerWords.ROLE_NAMES[p.position].to_lower(), SquadRules.natural_rating(p)]))])
	Inbox.post(career, Inbox.NEWS, "Your squad for %d" % career.season, "\n\n".join(parts))
