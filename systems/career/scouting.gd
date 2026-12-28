class_name Scouting
extends RefCounted
## Scouting — how much a manager knows about players at other clubs. What isn't known is shown
## as a range that always has the truth in it, and narrows as a scout watches the player.
## Only what is shown is vague: prices, bids and matches use the real numbers.
##
## Potential is only ever given in words, for a manager's own players too.

## Players a club can have watched at once.
const SCOUTS := 3
const COMPLETE := 100
## What everybody knows, about their own league, about players without a club, and elsewhere.
const _OWN_LEAGUE := 45
const _FREE_AGENT := 35
const _ELSEWHERE := 20
## A county manager, about the clubs of the county, and about one on good terms.
const _OWN_COUNTY := 60
const _FRIENDS := 80
const _LEARNT_PER_WEEK := 30
const _FORGOTTEN_PER_SEASON := 40
## Width of a range when nothing at all is known.
const _WIDEST := 14.0
## Enough to say how good a player could get.
const _KNOWS_POTENTIAL := 70
## Idle scouts suggest somebody every so many weeks, starting in the first.
const _SUGGESTS_EVERY := 4
const _SUGGESTS_UP_TO_AGE := 28


# ── What is known ──────────────────────────────────────────────────────────────

static func report_on(club: ClubData, player_id: int) -> ScoutReport:
	for r in club.scouting:
		if r.player_id == player_id:
			return r
	return null


## How well the manager knows a player (0–100). `home` is the player's club, or null for a
## free agent.
static func knowledge(career: Career, p: PlayerData, home: ClubData) -> int:
	var club := career.managed_club
	if home == club or p in club.squad or p.loan_from == club.id:
		return COMPLETE
	var known := _FREE_AGENT if home == null \
			else (_OWN_LEAGUE if home.division == club.division else _ELSEWHERE)
	if home != null and home.county_id != 0 and home.county_id in [club.id, club.county_id]:
		known = _FRIENDS if home.goodwill >= ClubTerms.GOOD else _OWN_COUNTY
	var report := report_on(club, p.id)
	return maxi(known, report.knowledge) if report != null else known


## Lowest and highest a number about a player could be, as far as the manager knows. `about`
## names the number, so that each one is off by a different amount.
static func estimate(career: Career, p: PlayerData, known: int, about: String, truth: int) -> Vector2i:
	var width := roundi((COMPLETE - known) / 100.0 * _WIDEST)
	if width == 0:
		return Vector2i(truth, truth)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.managed_club.id, p.id, about])
	var low := truth - roundi(width * rng.randf())
	return Vector2i(maxi(low, 1), mini(low + width, 99))


static func rating(career: Career, p: PlayerData, home: ClubData) -> Vector2i:
	return estimate(career, p, knowledge(career, p, home), "rating", SquadRules.natural_rating(p))


## "57", or "54-62".
static func range_text(between: Vector2i) -> String:
	return str(between.x) if between.x == between.y else "%d-%d" % [between.x, between.y]


static func knows_potential(known: int) -> bool:
	return known >= _KNOWS_POTENTIAL


# ── Sending scouts ─────────────────────────────────────────────────────────────

static func is_watched(club: ClubData, player_id: int) -> bool:
	var report := report_on(club, player_id)
	return report != null and report.is_watched


static func free_scouts(club: ClubData) -> int:
	return Backroom.scouts(club) - club.scouting.filter(func(r: ScoutReport) -> bool: return r.is_watched).size()


## Weeks of watching until everything is known.
static func weeks_needed(known: int) -> int:
	return ceili(float(COMPLETE - known) / _LEARNT_PER_WEEK)


## Send a scout to watch a player, or call them back. Returns false, having changed nothing,
## if that can't be done.
static func watch(career: Career, club: ClubData, p: PlayerData, start: bool) -> bool:
	if club != career.managed_club or is_watched(club, p.id) == start:
		return false
	if not start:
		report_on(club, p.id).is_watched = false
		return true
	var known := knowledge(career, p, TransferRules.club_of(career, p.id))
	if known >= COMPLETE or free_scouts(club) <= 0:
		return false
	_learn(club, p, known).is_watched = true
	return true


## A manager still knows a player who has just left.
static func remember(career: Career, club: ClubData, p: PlayerData) -> void:
	if Managers.is_run_by_a_person(career, club):
		_learn(club, p, COMPLETE)


static func _learn(club: ClubData, p: PlayerData, known: int) -> ScoutReport:
	var report := report_on(club, p.id)
	if report == null:
		report = ScoutReport.new()
		report.player_id = p.id
		club.scouting.append(report)
	report.knowledge = maxi(report.knowledge, known)
	return report


# ── Time ───────────────────────────────────────────────────────────────────────

static func after_week(career: Career) -> void:
	var club := career.managed_club
	for report in club.scouting:
		if not report.is_watched:
			continue
		var p := TransferRules.player_by_id(career, report.player_id)
		if p == null or p in club.squad:
			report.is_watched = false
			continue
		report.knowledge = mini(report.knowledge + _LEARNT_PER_WEEK, COMPLETE)
		if report.knowledge == COMPLETE:
			report.is_watched = false
			_post_report(career, "Scout report: %s" % p.display_name, "", p)
	if career.current_round % _SUGGESTS_EVERY == 1 and free_scouts(club) > 0:
		_suggest(career)


## Forget a little, and drop what is no longer worth keeping.
static func new_season(career: Career) -> void:
	var club := career.managed_club
	for report in club.scouting:
		report.knowledge -= _FORGOTTEN_PER_SEASON
	club.scouting.assign(club.scouting.filter(func(r: ScoutReport) -> bool:
		return r.is_watched or (r.knowledge > _ELSEWHERE \
				and TransferRules.player_by_id(career, r.player_id) != null)))


## Point out somebody the club could sign, for the role where it needs it most.
static func _suggest(career: Career) -> void:
	var club := career.managed_club
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "scouts"])
	var role := ClubAI.weakest_role(club, rng)
	var weakest := ClubAI.weakest_starter(club, role)
	var best: PlayerData = null
	var best_score := 0.0
	for home: ClubData in career.clubs + [null]:
		if home == club:
			continue
		for p: PlayerData in home.squad if home != null else career.free_agents:
			if p.position != role or p.age > _SUGGESTS_UP_TO_AGE:
				continue
			var now := SquadRules.natural_rating(p)
			var score := now - weakest + maxf(p.potential - now, 0.0) * 0.4 + rng.randf_range(0.0, 3.0)
			if now <= weakest or score <= best_score or report_on(club, p.id) != null \
					or not can_afford(career, p, home):
				continue
			best = p
			best_score = score
	if best == null:
		return
	_learn(club, best, COMPLETE)
	_post_report(career, "Your scouts like %s" % best.display_name,
			"The weakest %s in your team is rated %d. Your scouts have found a better one you could afford.\n\n" % [
			PlayerWords.ROLE_NAMES[role].to_lower(), weakest], best)


## Whether the managed club could sign a player with the money it has, and they would come.
static func can_afford(career: Career, p: PlayerData, home: ClubData) -> bool:
	var club := career.managed_club
	return p.loan_from == 0 and p.next_club == 0 and ContractRules.is_interested(p, club, home) \
			and (EarlyDeals.can_approach(career, p, club, home) \
			or TransferRules.asking_price(career, p, home) <= club.transfer_budget) \
			and ContractRules.wage_demand(career, p, club, 3, home) <= Finance.wage_room(club)


static func _post_report(career: Career, title: String, opening: String, p: PlayerData) -> void:
	var home := TransferRules.club_of(career, p.id)
	var where := "without a club" if home == null else "at %s" % home.club_name
	var price := TransferRules.asking_price(career, p, home)
	var text := "%s%s is %s and rated %d. Your own %ss are rated %d on average.\n\n%s" % [opening,
			p.display_name, where, SquadRules.natural_rating(p),
			PlayerWords.ROLE_NAMES[p.position].to_lower(), _average(career.managed_club, p.position),
			PlayerWords.summary(p, career.season)]
	if EarlyDeals.can_approach(career, p, career.managed_club, home):
		text += "\n\nTheir contract is nearly up, so they could agree now to join you next season for nothing."
	elif home != null:
		text += "\n\n%s would want about %s." % [home.club_name, PlayerMarket.money_text(price)]
	if not ContractRules.is_interested(p, career.managed_club, home):
		text += "\n\nThey would not join a club like yours, though."
	Inbox.post(career, Inbox.NEWS, title,
			text + "\n\nYou can find them under Scouted on the Transfers screen.", People.SCOUT)


## Average rating of the club's starters in a role.
static func _average(club: ClubData, role: String) -> int:
	var sum := 0
	var count := 0
	var roles := SquadRules.line_up(club)
	for i in SquadRules.STARTERS:
		if roles[i] == role:
			sum += SquadRules.rating(club.squad[i], role)
			count += 1
	return roundi(float(sum) / maxi(count, 1))   # some formations go without a role
