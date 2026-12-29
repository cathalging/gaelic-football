class_name SecondCareer
extends RefCounted
## SecondCareer — a player who has retired goes into management. Their Player Career becomes a Manager Career
## a season on, in the same world: the same clubs, players and records, and whatever they left behind there.
## Only for somebody playing on their own, as people who share a career would no longer be in the same kind.

const _OFFERS := 3
## Reputation of the clubs that would take a chance on somebody nobody has heard of, and what a name and a
## medal add to that.
const _UNKNOWN := 44.0
const _PER_FAME := 0.22
const _PER_HONOUR := 0.8
const _MOST_FOR_HONOURS := 10.0
## Their own club has them back if they were liked, and it isn't this much bigger than the others.
const _LIKED := 50
const _TOO_BIG := 12
const _STAR_FROM := 6           ## medals and awards
## What each Persona.Kind is a little better at.
const _GOOD_AT: Dictionary[Persona.Kind, Bainisteoir.Skill] = {
	Persona.Kind.PROFESSIONAL: Bainisteoir.Skill.COACHING, Persona.Kind.SHOWMAN: Bainisteoir.Skill.MEDIA,
	Persona.Kind.HEART: Bainisteoir.Skill.MOTIVATION,
}


## Clubs that would have them as manager, their own first if it would. Empty if they can't go into management.
static func clubs(career: Career) -> Array[ClubData]:
	var out: Array[ClubData] = []
	if not career.is_player_career() or Managers.is_shared(career) or not PlayerLife.is_over(career):
		return out
	var target := _standing(career)
	var own := career.managed_club
	if career.controlled_player.trust >= _LIKED and own.reputation <= target + _TOO_BIG:
		out.append(own)
	var others := career.clubs.filter(func(c: ClubData) -> bool: return c != own)
	others.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		var x := absf(a.reputation - target)
		var y := absf(b.reputation - target)
		return x < y if x != y else a.id < b.id)
	for club: ClubData in others:   # one from each league, for a choice worth having
		if out.size() < _OFFERS and not out.any(func(c: ClubData) -> bool: return c.division == club.division):
			out.append(club)
	return out


static func _honours(career: Career) -> int:
	var sum := 0
	for record in career.player_life.records:
		sum += record.honours.size()
	return sum


static func _standing(career: Career) -> float:
	return _UNKNOWN + career.player_life.fame * _PER_FAME + minf(_honours(career) * _PER_HONOUR, _MOST_FOR_HONOURS)


## Play on from the season that has finished as the manager of a club. Returns false, having changed nothing, if
## it wouldn't have them.
static func begin(career: Career, club_id: int) -> bool:
	var club := DecisionRules.club_by_id(career, club_id)
	if club == null or club not in clubs(career):
		return false
	var p := career.controlled_player
	var story := _story(career)
	var manager := ManagerData.new()
	manager.club = club
	manager.manager_name = p.display_name
	manager.profile = _profile(career)
	manager.press = clampi(50 + career.player_life.fame / 5, 0, 100)
	CareerFactory.start_next_season(career)   # which has them leave the squad
	career.managers.assign([manager])
	career.seat = 0
	career.series_teams.clear()
	career.save_name = club.club_name
	club.captain = 0   # that is theirs to decide
	club.board_confidence = Finance.START_CONFIDENCE
	SquadRules.replace_unavailable(club)
	Inbox.post(career, Inbox.NEWS, "From the pitch to the line", story, People.PAPER)
	JobRules.first_day(career)
	return true


static func _profile(career: Career) -> ManagerProfile:
	var p := career.controlled_player
	var life := career.player_life
	var out := ManagerProfile.new()
	out.look = Appearance.look_of(p).duplicate()
	out.age = p.age + 1
	out.home = _home(career)
	out.background = "star" if _honours(career) >= _STAR_FROM else "player"
	out.skills.assign(Bainisteoir.BACKGROUNDS[out.background][2])
	if _GOOD_AT.has(Persona.of(life)):
		out.skills[_GOOD_AT[Persona.of(life)]] += 1
	return out


## A county in the province they played for, or the part of the world they are from.
static func _home(career: Career) -> String:
	var from := career.controlled_player.nationality
	var homes := Bainisteoir.homes().filter(func(home: String) -> bool:
		return home == from or (from == "Ireland" and home in CountyWorld.PROVINCES.get(career.player_life.province, [])))
	if homes.is_empty():
		homes = Bainisteoir.homes()
	return homes[posmod(hash([career.career_seed, career.controlled_player.display_name, "home"]), homes.size())]


static func _story(career: Career) -> String:
	var p := career.controlled_player
	var totals := PlayerLife.totals(career)
	var known := Persona.of(career.player_life)
	return "%s played %d matches, for %s, and won %d medals and awards. Now they are a manager.\n\n%sSome of those they shared a dressing room with will be on the other side on match days. The records are still on the wall." % [
			p.display_name, totals.appearances, PlayerWords.record_text(p.position == "GK", totals.goals, totals.points,
			totals.assists, totals.saves, totals.clean_sheets), _honours(career),
			"We knew them as %s. We will see what sort of manager that makes.\n\n" % Persona.KINDS[known][0].to_lower() \
			if known != Persona.Kind.NONE else ""]
