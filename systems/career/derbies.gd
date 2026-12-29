class_name Derbies
extends RefCounted
## Derbies — who is whose local rival. A match between rivals draws a bigger crowd, and means more to a manager's
## players and board, whichever way it goes. Nothing about how the match is played changes.

## Counties that have never let each other forget anything.
const COUNTIES: Array[Array] = [
	["Kerry", "Cork"], ["Mayo", "Galway"], ["Dublin", "Meath", "Louth"], ["Armagh", "Tyrone"], ["Donegal", "Derry"],
	["Cavan", "Monaghan", "Fermanagh"], ["Down", "Antrim"], ["Roscommon", "Sligo"], ["Leitrim", "Longford"],
	["Kildare", "Laois"], ["Offaly", "Westmeath"], ["Wexford", "Wicklow", "Carlow"], ["Limerick", "Clare"],
	["Tipperary", "Waterford"],
]
## Morale and board confidence on top of what any result does.
const MORALE := 4
const BOARD := 2


static func are_rivals(a: ClubData, b: ClubData) -> bool:
	return a != b and b.club_name in rivals_of(a)


## By name. Each made-up club has one, who started in the same league. Clubs inside a county have none.
static func rivals_of(club: ClubData) -> Array:
	if club.county_id != 0:
		return []
	if club.is_county:
		for group in COUNTIES:
			if club.club_name in group:
				return group.filter(func(other: String) -> bool: return other != club.club_name)
		return []
	for i in ProWorld.CLUBS.size():
		if ProWorld.CLUBS[i][0] == club.club_name:
			return [ProWorld.CLUBS[i ^ 1][0]]
	return []


## This week's match, for the manager whose turn it is.
static func after_week(career: Career) -> void:
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	if f == null or not f.played or not are_rivals(f.home, f.away):
		return
	var outcome := LeagueRules.outcome(f, club)
	var record := career.managers[career.seat].derbies
	while record.size() < 3:
		record.append(0)
	record[1 - outcome] += 1
	if outcome == 0:
		return
	for p in club.squad:
		p.morale = clampi(p.morale + outcome * MORALE, 0, 100)
	club.board_confidence = clampi(club.board_confidence + outcome * BOARD, 0, 100)
	var rival := Press.other_side(f, club).club_name
	Inbox.post(career, Inbox.NEWS, "Beating %s" % rival if outcome > 0 else "Losing to %s" % rival,
			("There are people singing outside the ground who should have gone home hours ago. Any win is good, but that one will last until the next time." \
			if outcome > 0 else "I have to work beside a %s supporter in the morning. You will understand if I say no more than that." % rival)
			+ "\n\nEveryone's morale %+d, the board %+d, as it was a derby." % [outcome * MORALE, outcome * BOARD], People.SUPPORTER)


## "3 won, 1 drawn, 2 lost", or "".
static func record_text(manager: ManagerData) -> String:
	return "%d won, %d drawn, %d lost" % manager.derbies if manager.derbies.size() == 3 else ""
