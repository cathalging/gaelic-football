class_name Facilities
extends RefCounted
## Facilities — what a manager can have built at the club: a bigger stand, a better training ground and a better
## youth academy, one at a time. A professional club pays with money. A county's board pays itself, but
## a manager has to have its confidence, and uses some of it up.
##
## What the computer's clubs build is up to ClubBuilders. A level of 0 changes nothing (an academy starts at 1).

enum Work { STAND, TRAINING_GROUND, ACADEMY }

const MOST := 5
## Name, what each level does, and how many weeks it takes.
const WORKS: Array[Array] = [
	["Stand", "Each level brings in 10% more at the gate, and makes the ground bigger.", 10],
	["Training ground", "Each level has everyone improve 4% faster, with 3% fewer injuries.", 8],
	["Academy", "Each level brings through better youngsters at the end of a season.", 6],
]
## The cost of a first level and what each after it adds, as shares of a year's ordinary wages.
const _COSTS: Array[Vector2] = [Vector2(0.07, 0.02), Vector2(0.05, 0.03), Vector2(0.06, 0.06)]
## What a county's board has to think of the manager to build something, and what it uses up.
const COUNTY_NEEDS := 65
const COUNTY_COST := 15

const _PER_STAND := 0.1
const _TRAINING := 0.04
const _INJURIES := 0.03
## How much bigger a club's ground is for each stand, counted as ClubData.reputation.
const STAND_SIZE := 4


# ── Building ───────────────────────────────────────────────────────────────────

## Amateurs take no gate, and find their players in the county's clubs.
static func works_at(club: ClubData) -> Array:
	return [Work.TRAINING_GROUND] if club.is_county else Work.values()


static func level(club: ClubData, work: int) -> int:
	return [club.stand, club.training_ground, club.academy][work]


## In euro. A county's board pays, so nothing there.
static func cost(club: ClubData, work: int) -> int:
	if club.is_county:
		return 0
	var share := _COSTS[work]
	return PlayerMarket.rounded(Finance.year_of_wages(club) * (share.x + share.y * level(club, work)))


## Why it can't be built now, or "" if it can.
static func problem(club: ClubData, work: int) -> String:
	if level(club, work) >= MOST:
		return "The best there is"
	if club.building_weeks > 0:
		return "Ready in %d weeks" % club.building_weeks if club.building == work and club.building_weeks > 1 \
				else "Ready next week" if club.building == work else "One at a time"
	if club.is_county:
		return "" if club.board_confidence >= COUNTY_NEEDS else "Needs a happier board"
	return "" if cost(club, work) <= club.balance else "Too dear for now"


## Returns false, having changed nothing, if it can't be done.
static func build(club: ClubData, work: int) -> bool:
	if club.county_id != 0 or work not in works_at(club) or problem(club, work) != "":
		return false
	if club.is_county:
		club.board_confidence -= COUNTY_COST
	else:
		var price := cost(club, work)
		club.balance -= price
		club.accounts.building += price
		club.transfer_budget = maxi(mini(club.transfer_budget, club.balance), 0)
	club.building = work
	club.building_weeks = WORKS[work][2]
	return true


## `weeks` is more than one between seasons.
static func after_weeks(career: Career, weeks: int = 1) -> void:
	for club in career.clubs:
		if club.building_weeks == 0:
			continue
		club.building_weeks = maxi(club.building_weeks - weeks, 0)
		if club.building_weeks > 0:
			continue
		match club.building:
			Work.STAND: club.stand += 1
			Work.TRAINING_GROUND: club.training_ground += 1
			Work.ACADEMY: club.academy += 1
		Inbox.tell(career, club, "The builders are finished",
				"%s: level %d of %d is open.\n\n%s" % [WORKS[club.building][0], level(club, club.building), MOST,
				WORKS[club.building][1]], People.CHAIR)


# ── What they do ───────────────────────────────────────────────────────────────

static func gate_rate(club: ClubData) -> float:
	return 1.0 + _PER_STAND * club.stand


static func training_rate(club: ClubData) -> float:
	return 1.0 + _TRAINING * club.training_ground


static func injury_rate(club: ClubData) -> float:
	return 1.0 - _INJURIES * club.training_ground
