class_name Finance
extends RefCounted
## Finance — a professional club's money: what comes in and goes out each week and at the end
## of a season, the budgets the board gives, and what the board thinks of the manager.
##
## Everything scales with ClubData.reputation, by the same rule as wages, so a small club's
## sums look like a big club's with fewer noughts. A year of ordinary wages for a club of that
## reputation is the unit below.

const WEEKS_IN_YEAR := 52
# ── Shares of a year's ordinary wages ──────────────────────────────────────────
const _SPONSORS := 0.78
const _GATES := 0.36            ## over a season's home matches
const _PRIZES := 0.44           ## for winning a league, falling evenly to _LEAST_PRIZE for last
const _LEAST_PRIZE := 0.08
const _CUP_ROUND := 0.05        ## for each World Club Cup match
const _UPKEEP := 0.12
const _ACADEMY := 0.025         ## for each academy level
const _START_BALANCE := 0.25
## A balance above this many years' wages is shared with the owners.
const _KEPT := 1.0
const _OWNERS_SHARE := 0.5

const MAX_ACADEMY := 5
## What the next academy level costs to build, for each level it will have.
const _ACADEMY_BUILD := 0.06

const START_CONFIDENCE := 60
## Below this the board is worried enough to write (see JobRules).
const WORRIED := 30


# ── What a club is worth ───────────────────────────────────────────────────────

## A week's wages for an ordinary squad at a club of this reputation.
static func ordinary_wages(reputation: int) -> int:
	return roundi(PlayerMarket.worth(reputation) / 20.0)


static func wages(club: ClubData) -> int:
	var sum := 0
	for p in club.squad:
		sum += p.wage
	return sum


static func wage_room(club: ClubData) -> int:
	return club.wage_budget - wages(club)


static func academy_cost(club: ClubData) -> int:
	return roundi(_year(club) * _ACADEMY_BUILD * (club.academy + 1))


## Spend on the academy. Returns false if it can't be done.
static func build_academy(club: ClubData) -> bool:
	var cost := academy_cost(club)
	if club.academy >= MAX_ACADEMY or cost > club.balance:
		return false
	club.academy += 1
	club.balance -= cost
	club.accounts.upkeep += cost
	club.transfer_budget = mini(club.transfer_budget, club.balance)
	return true


static func _year(club: ClubData) -> float:
	return float(ordinary_wages(club.reputation) * WEEKS_IN_YEAR)


# ── Seasons ────────────────────────────────────────────────────────────────────

## Give every club its first balance and budgets.
static func set_up(career: Career) -> void:
	for club in career.clubs:
		club.reputation = club.strength
		club.academy = clampi(roundi((club.strength - 30) / 12.0), 1, MAX_ACADEMY)
		club.balance = roundi(_year(club) * _START_BALANCE)
		club.board_confidence = START_CONFIDENCE
	start_season(career)


## New accounts, budgets and aims. Call once squads and leagues are settled.
static func start_season(career: Career) -> void:
	for number in range(1, career.leagues.size() + 1):
		var clubs := LeagueRules.clubs_in(career, number)
		clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool:
			return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
		for i in clubs.size():
			var club := clubs[i]
			club.aim_position = league_aim(i, clubs.size())
			club.last_accounts = club.accounts
			club.accounts = ClubAccounts.new()
			club.accounts.season = career.season
			set_budgets(club)


static func set_budgets(club: ClubData) -> void:
	var trust := 0.45 + club.board_confidence / 200.0
	club.transfer_budget = maxi(PlayerMarket.rounded(club.balance * trust), 0)
	club.wage_budget = PlayerMarket.rounded(maxf(ordinary_wages(club.reputation) * 1.2,
			wages(club) * (1.1 if club.balance > 0 else 0.95)))


## Settle a finished season: prize money, the months without matches, reputations and the
## board's verdict. Call before clubs move between leagues.
static func end_season(career: Career) -> void:
	var settled := {}   # club → its new reputation
	for number in range(1, career.leagues.size() + 1):
		var rows := LeagueRules.table(career, number)
		var reputations := rows.map(func(row: LeagueRow) -> int: return row.club.reputation)
		reputations.sort()
		reputations.reverse()
		for i in rows.size():
			var club := rows[i].club
			var share := lerpf(_PRIZES, _LEAST_PRIZE, float(i) / (rows.size() - 1))
			var prize := roundi(_year(club) * share)
			club.accounts.prizes += prize
			club.balance += prize
			# A club that finishes third moves towards the reputation third best is used to.
			settled[club] = club.reputation + clampi(
					roundi((reputations[i] - club.reputation) * 0.35) + int(i == 0), -4, 4)
			_judge(club, i + 1)
	for club in career.clubs:
		_settle_with_owners(club, Managers.is_run_by_a_person(career, club))
	var idle_weeks := WEEKS_IN_YEAR - LeagueRules.last_round(career)
	for club in career.clubs:
		_pay_weeks(club, idle_weeks)
		club.reputation = clampi(settled[club], 20, 95)
	var winner := CupRules.winner(career)
	if winner != null:
		winner.reputation = mini(winner.reputation + 1, 95)


## The owners take a share of what a rich club doesn't use, and pay off part of what a club
## owes, so that money can't pile up or run out for ever. A manager has to sort out their own
## debts.
static func _settle_with_owners(club: ClubData, is_managed: bool) -> void:
	var spare := club.balance - roundi(_year(club) * _KEPT)
	if spare > 0:
		club.accounts.dividends += roundi(spare * _OWNERS_SHARE)
		club.balance -= roundi(spare * _OWNERS_SHARE)
	elif club.balance < 0 and not is_managed:
		club.balance = roundi(club.balance * 0.4)


static func after_week(career: Career) -> void:
	for club in career.clubs:
		_pay_weeks(club, 1)
	for f in career.fixtures:
		if f.round_number != career.current_round or f.cup == SeriesRules.NAME:
			continue   # no club is paid for its players at the World Series
		if f.division == 0:
			for club: ClubData in [f.home, f.away]:
				var prize := roundi(_year(club) * _CUP_ROUND)
				club.accounts.prizes += prize
				club.balance += prize
		var gate := gate_for(career, f)
		f.home.accounts.gates += gate
		f.home.balance += gate
		_board_watches(f)


## Takings from a home match: more for a visitor with a name, and for a side doing well.
static func gate_for(career: Career, f: FixtureData) -> int:
	var home := f.home
	var matches := LeagueRules.rounds_in(career, home.division) / 2.0
	var draw := clampf(1.0 + (f.away.reputation - home.reputation) * 0.015, 0.75, 1.3)
	var mood := 0.85 + home.board_confidence / 400.0
	return roundi(_year(home) * _GATES / matches * draw * mood)


static func _pay_weeks(club: ClubData, weeks: int) -> void:
	var share := _year(club) / WEEKS_IN_YEAR * weeks
	var sponsors := roundi(share * _SPONSORS)
	var upkeep := roundi(share * (_UPKEEP + _ACADEMY * club.academy)) + Backroom.weekly_cost(club) * weeks
	var paid := wages(club) * weeks
	club.accounts.sponsors += sponsors
	club.accounts.upkeep += upkeep
	club.accounts.wages += paid
	club.balance += sponsors - upkeep - paid


# ── The board ──────────────────────────────────────────────────────────────────

static func confidence_text(club: ClubData) -> String:
	if club.board_confidence >= 80:
		return "Delighted"
	if club.board_confidence >= 55:
		return "Happy"
	if club.board_confidence >= WORRIED:
		return "Uneasy"
	return "Losing patience"


## The place a board asks for from the club with this many bigger ones in its league.
static func league_aim(bigger: int, clubs: int) -> int:
	return 1 if bigger == 0 else mini(bigger + 2, clubs - 1)


static func aim_text(club: ClubData) -> String:
	return "Win the league" if club.aim_position == 1 \
			else "Finish %s or better" % PlayerWords.ordinal(club.aim_position)


static func _board_watches(f: FixtureData) -> void:
	var gap := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	for side in 2:
		var club: ClubData = [f.home, f.away][side]
		var other: ClubData = [f.away, f.home][side]
		var won := signi(gap) * (1 if side == 0 else -1)
		var change := won * 2
		if won < 0 and other.reputation > club.reputation + 5:
			change = -1   # nobody minds losing to a much bigger club as much
		if club.balance < 0:
			change -= 1
		club.board_confidence = clampi(club.board_confidence + change, 0, 100)


static func _judge(club: ClubData, position: int) -> void:
	var change := (club.aim_position - position) * 5
	if position == 1:
		change += 20
	# Last season fades, so that one bad year is not held against a manager for ever.
	club.board_confidence = clampi(roundi(lerpf(club.board_confidence, START_CONFIDENCE, 0.4))
			+ change, 0, 100)
