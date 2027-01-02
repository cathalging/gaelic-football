class_name Managers
extends RefCounted
## Managers — the people in one career. Any number up to MOST can share one, each with their own
## club or county, or in a Player Career each with a player of their own.
##
## Career.seat says whose turn it is, and Career.managed_club, inbox, talks and so on are that
## manager's. So a rule about "the manager" needs to know nothing about the others: run it with
## each_in_turn(), or as_manager_of() for one club. To ask whether a person decides for a club, use
## is_run_by_a_person(), never a comparison with Career.managed_club.

const MOST := 8
const LONGEST_NAME := 24


## The manager of a club, or null if the computer runs it. A county stays theirs during an autumn with
## one of its clubs. Safe to ask about no club at all,
## which is where free agents are. In a Player Career the computer runs them all.
static func of(career: Career, club: ClubData) -> ManagerData:
	if club != null and not career.is_player_career():
		for m in career.managers:
			if m.club == club or m.county == club:
				return m
	return null


## The county a manager runs, also while they are at one of its clubs. In a professional career, their
## club.
static func county_of(m: ManagerData) -> ClubData:
	return m.county if m.county != null else m.club


static func is_run_by_a_person(career: Career, club: ClubData) -> bool:
	return of(career, club) != null


static func is_shared(career: Career) -> bool:
	return career.managers.size() > 1


## What to call a manager in front of the others.
static func name_of(career: Career, seat: int) -> String:
	var given := called(career.managers[seat])
	return given if given != "" else _number_name(career, seat + 1)


static func _number_name(career: Career, number: int) -> String:
	return "%s %d" % ["Player" if career.is_championship_only else "Manager", number]


## The name of a person, which one who is alone in their career may not have given.
static func called(m: ManagerData) -> String:
	return m.player.display_name if m.player != null else m.manager_name


## The manager a club meets in a match, if a person runs the other side too. null if not.
static func opponent_in(career: Career, f: FixtureData, club: ClubData) -> ManagerData:
	return of(career, f.away if f.home == club else f.home) if f != null else null


## "Ann", "Ann and Ben" or "Ann, Ben and Cara": everyone who hasn't finished their week.
static func waiting_for(career: Career) -> String:
	var names: Array[String] = []
	for i in career.managers.size():
		if not career.managers[i].is_ready:
			names.append(name_of(career, i))
	return names_text(names)


static func names_text(names: Array) -> String:
	if names.size() < 2:
		return "".join(names)
	return "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


## Do something once for every manager, as if it was their turn. `work` takes nothing.
static func each_in_turn(career: Career, work: Callable) -> void:
	var now := career.seat
	for i in career.managers.size():
		career.seat = i
		work.call()
	career.seat = now


## Do something as the manager of a club and return what it returns. A club nobody manages leaves
## the turn where it is.
static func as_manager_of(career: Career, club: ClubData, work: Callable) -> Variant:
	var now := career.seat
	var manager := of(career, club)
	if manager != null:
		career.seat = career.managers.find(manager)
	var out: Variant = work.call()
	career.seat = now
	return out


# ── People with a player of their own ───────────────────────────────────────────

## The person a player belongs to, or null.
static func owner_of(career: Career, p: PlayerData) -> ManagerData:
	for m in career.managers:
		if m.player == p and p != null:
			return m
	return null


## Do something for everyone whose player still plays, as if it was their turn.
static func each_playing(career: Career, work: Callable) -> void:
	each_in_turn(career, func() -> void:
		if career.player_life != null and not career.player_life.has_retired:
			work.call())


## Do something as the person a player belongs to.
static func as_owner_of(career: Career, p: PlayerData, work: Callable) -> void:
	var now := career.seat
	career.seat = career.managers.find(owner_of(career, p))
	work.call()
	career.seat = now


## The seats of everyone whose player is in the squad for a match, on either side.
static func playing_in(career: Career, f: FixtureData) -> Array[int]:
	var out: Array[int] = []
	each_playing(career, func() -> void:
		if f != null and SeriesRules.team_of(career) in [f.home, f.away] and PlayerLife.is_in_squad(career):
			out.append(career.seat))
	return out


# ── Coming and going ───────────────────────────────────────────────────────────

## Why somebody can't take over a club, or "" if they can.
static func problem(career: Career, club: ClubData) -> String:
	if career.managers.size() >= MOST:
		return "This %s." % ("championship is full" if career.is_championship_only \
				else "career has as many managers as it can take")
	if club == null:
		return "There is no such club."
	if is_run_by_a_person(career, club):
		return "%s already have a manager." % club.club_name
	return QuickChampionship.problem(career, club) if career.is_championship_only else ""


## Put another person in charge of a club the computer runs. Returns their seat, or -1, having
## changed nothing, if they can't have it.
static func join(career: Career, manager_name: String, club: ClubData) -> int:
	if problem(career, club) != "":
		return -1
	var m := ManagerData.new()
	m.manager_name = tidy_name(career, manager_name)
	m.club = club
	career.managers.append(m)
	if career.is_championship_only:
		QuickChampionship.take_over(career, club)
		return career.managers.size() - 1
	club.board_confidence = Finance.START_CONFIDENCE
	CountyClubs.ensure(career)
	var seat := career.managers.size() - 1
	as_manager_of(career, club, func() -> void:
		Inbox.post(career, Inbox.NEWS, "Welcome to %s" % club.club_name, JobRules.welcome(career, club), People.CHAIR))
	return seat


## Hand a manager's club back to the computer. The last manager can't leave.
static func leave(career: Career, seat: int) -> bool:
	if not is_shared(career) or seat < 0 or seat >= career.managers.size():
		return false
	if career.managers[seat].player == null:
		JobRules.leave_club(career.managers[seat])
	else:   # from now on just another player
		career.managers[seat].player.trust = 50
	career.managers.remove_at(seat)
	if career.seat > seat or career.seat >= career.managers.size():
		career.seat = maxi(career.seat - 1, 0)
	return true


static func rename(career: Career, seat: int, to: String) -> void:
	career.managers[seat].manager_name = ""   # their own name isn't taken
	career.managers[seat].manager_name = tidy_name(career, to)


## A name no other manager has, and that fits the screen.
static func tidy_name(career: Career, wanted: String) -> String:
	wanted = wanted.strip_edges().strip_escapes().left(LONGEST_NAME)
	if wanted == "":
		wanted = _number_name(career, career.managers.size() + 1)
	var out := wanted
	var number := 2
	while career.managers.any(func(m: ManagerData) -> bool: return m.manager_name == out):
		out = "%s %d" % [wanted, number]
		number += 1
	return out


# ── Everyone's week ────────────────────────────────────────────────────────────

## Why a manager can't finish their week yet, or "" if they can.
static func not_ready_because(m: ManagerData) -> String:
	return "Pick a new club first." if m.is_sacked or PlayerDeals.is_choosing(m) else ""


static func everyone_is_ready(career: Career) -> bool:
	return career.managers.all(func(m: ManagerData) -> bool: return m.is_ready)


static func new_week(career: Career) -> void:
	for m in career.managers:
		m.is_ready = m.life != null and m.life.has_retired   # nothing left to do
