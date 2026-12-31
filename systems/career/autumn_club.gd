class_name AutumnClub
extends RefCounted
## AutumnClub — a county manager taking charge of one of the county's clubs while the county season is
## over. Their ManagerData.club is the club until the year ends, and ManagerData.county the county, so
## every screen and rule about "the managed club" is about the club. Ask Managers.county_of() for the
## county.

const _OFFERS := 3


## When the clubs are drawn: some of them want the manager in the seat.
static func ask(career: Career) -> void:
	var county := career.managed_club
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, county.id, "autumn club"])
	var clubs: Array[ClubData] = CountyClubs.of_county(career, county).filter(func(c: ClubData) -> bool:
		return c.goodwill >= ClubTerms.BAD)
	if clubs.is_empty():
		return
	var chosen: Array[ClubData] = clubs.filter(func(c: ClubData) -> bool:
		return c.id == career.managers[career.seat].autumn_club)
	while chosen.size() < mini(_OFFERS, clubs.size()):
		var club := clubs[rng.randi() % clubs.size()]
		if club not in chosen:
			chosen.append(club)
	var text := "%s for their championship. You would be back with %s when it is over.\n" % [
			"One club wants you" if chosen.size() == 1 else "%s clubs want you" % ["Two", "Three"][chosen.size() - 2],
			county.club_name]
	var choices: Array[String] = []
	var ids: Array[int] = []
	for club in chosen:
		var from_panel := club.squad.filter(func(p: PlayerData) -> bool: return p in county.squad).size()
		text += "\n%s: rated %d, %s from your panel.%s" % [club.club_name, SquadRules.team_rating(club),
				"one player" if from_panel == 1 else "%d players" % from_panel,
				" You had them last." if club.id == career.managers[career.seat].autumn_club else ""]
		choices.append("Take %s" % club.club_name)
		ids.append(club.id)
	choices.append("Watch from the stand")
	Inbox.ask(career, Inbox.AUTUMN_CLUB, "A team for the autumn?", text, choices, 1).club_ids = ids


## Returns false, having changed nothing, if the club can't be had.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	if choice >= m.club_ids.size():
		return true
	var club := DecisionRules.club_by_id(career, m.club_ids[choice])
	var manager := career.managers[career.seat]
	if club == null or manager.county != null or club.county_id != manager.club.id:
		return false
	manager.county = manager.club
	manager.club = club
	manager.autumn_club = club.id
	_take_tactics(manager.county, club)
	Mail.brief(career)
	return true


## The end of the year: back to the county.
static func go_home(career: Career) -> void:
	var manager := career.managers[career.seat]
	if manager.county == null:
		return
	for f in LeagueRules.club_fixtures(career, manager.club):
		if f.competition == "%s final" % f.cup and LeagueRules.winner(f) == manager.club:
			manager.honours.append("%d %s with %s" % [career.season, f.cup, manager.club.club_name])
	Inbox.post(career, Inbox.NEWS, "Back to %s" % manager.county.club_name, _farewell(career, manager))
	_take_tactics(manager.club, manager.county)
	ClubStyles.give(manager.club)   # the computer has it again
	manager.club = manager.county
	manager.county = null


## How the autumn went.
static func _farewell(career: Career, manager: ManagerData) -> String:
	var last := LeagueRules.club_fixtures(career, manager.club)[-1]
	var text := "You won the %s with %s! There is nothing left to win." % [last.cup, manager.club.club_name] \
			if LeagueRules.winner(last) == manager.club \
			else "Your year with %s ended in the %s." % [manager.club.club_name,
			"group matches" if not last.is_final else last.competition]
	return text + " %s need you now: the league starts in January." % manager.county.club_name


## A manager's saved tactics go where they go.
static func _take_tactics(from: ClubData, to: ClubData) -> void:
	to.saved_tactics = from.saved_tactics
	from.saved_tactics = []
