class_name Backroom
extends RefCounted
## Backroom — the people a manager hires to help. Each job has a level from 0, which is somebody giving a hand when they can, to MOST, kept in
## ClubData.staff. A professional club pays them every week; a county board pays for so many levels in all.
##
## Clubs run by the computer hire nobody, and a level of 0 changes nothing.

const COACH := 0
const PHYSIO := 1
const YOUTH := 2
const MIND := 3
const SCOUT := 4
const MOST := 5
## The job in People, who they are to a manager, what each level does, and how much of it.
const JOBS: Array[Array] = [
	[People.COACH, "Runs training.", "Everyone improves %d%% faster.", 5],
	[People.PHYSIO, "Keeps them on the pitch.", "%d%% fewer injuries, and quicker recovery.", 6],
	[People.ACADEMY, "Brings on the youngsters.", "Players of 21 and under improve %d%% faster.", 8],
	[People.PSYCHOLOGIST, "Keeps heads up.", "Morale settles %d points higher when nothing else moves it.", 3],
	[People.SCOUT, "Finds players elsewhere.", "%d more to send out watching.", 1],
]
const _RECOVERY := 0.012
## A week's pay for each level, as a share of what the club's squad would ordinarily earn.
const _PAY := 0.012
## Levels every county board pays for, one more for each of this much reputation, and one more for a happy board.
const _COUNTY_LEVELS := 2
const _REPUTATION_PER_LEVEL := 20
const _HAPPY := 70


static func level(club: ClubData, job: int) -> int:
	return club.staff[job] if job < club.staff.size() else 0


## Every job there is at a club: amateurs sign nobody, so a county has no use for scouts.
## Helpers stay with the county when its manager takes a club for the autumn.
static func jobs_at(club: ClubData) -> Array:
	if club.county_id != 0:   # one of the clubs in a county, for the autumn
		return []
	return range(JOBS.size() - 1) if club.is_county else range(JOBS.size())


static func levels_used(club: ClubData) -> int:
	var sum := 0
	for level_of_job in club.staff:
		sum += level_of_job
	return sum


## How many levels a county's board pays for.
static func levels_allowed(club: ClubData) -> int:
	return _COUNTY_LEVELS + club.reputation / _REPUTATION_PER_LEVEL + int(club.board_confidence >= _HAPPY) \
			+ club.extra_helpers


## What one level costs a professional club a week.
static func pay(club: ClubData) -> int:
	return roundi(Finance.ordinary_wages(club.reputation) * _PAY)


static func weekly_cost(club: ClubData) -> int:
	return 0 if club.is_county else pay(club) * levels_used(club)


## Why a job can't be given one more level, or "" if it can.
static func problem(club: ClubData, job: int) -> String:
	if level(club, job) >= MOST:
		return "The best there is."
	if club.is_county and levels_used(club) >= levels_allowed(club):
		return "The board won't pay for any more help."
	if not club.is_county and club.balance < 0:
		return "The club is in debt."
	return ""


## Change who does a job. Returns false, having changed nothing, if that can't be done.
static func hire(club: ClubData, job: int, new_level: int) -> bool:
	if job not in jobs_at(club) or new_level < 0 or new_level > MOST or absi(new_level - level(club, job)) != 1:
		return false
	if new_level > level(club, job) and problem(club, job) != "":
		return false
	while club.staff.size() < JOBS.size():
		club.staff.append(0)
	club.staff[job] = new_level
	# Scouts who have gone stop watching.
	if job == SCOUT:
		for report in club.scouting:
			if Scouting.free_scouts(club) >= 0:
				break
			report.is_watched = false
	return true


static func effect_text(job: int, at_level: int) -> String:
	return JOBS[job][2] % (JOBS[job][3] * at_level) if at_level > 0 else "No effect yet."


# ── What they do ───────────────────────────────────────────────────────────────

static func training_rate(club: ClubData, p: PlayerData) -> float:
	var rate := 1.0 + JOBS[COACH][3] * level(club, COACH) / 100.0
	return rate + JOBS[YOUTH][3] * level(club, YOUTH) / 100.0 if p.age <= Bainisteoir.YOUNG else rate


static func injury_rate(club: ClubData) -> float:
	return 1.0 - JOBS[PHYSIO][3] * level(club, PHYSIO) / 100.0


static func extra_recovery(club: ClubData) -> float:
	return _RECOVERY * level(club, PHYSIO)


## Where morale settles, above the middle.
static func extra_morale(club: ClubData) -> int:
	return JOBS[MIND][3] * level(club, MIND)


static func scouts(club: ClubData) -> int:
	return Scouting.SCOUTS + level(club, SCOUT)
