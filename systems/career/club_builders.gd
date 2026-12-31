class_name ClubBuilders
extends RefCounted
## ClubBuilders — how the clubs and counties nobody manages build over the years, and fall behind when the money runs
## out. They pay what a manager would (see Facilities), a club out of its balance and a county out of its board's
## confidence. Each club believes in one thing more than the rest, the same in every career.

## Chance in a week that a club with enough to spare starts something.
const _CHANCE := 0.08
## Of a year's ordinary wages, what a club keeps back.
const _RESERVE := 0.3
## A county's board has to be this happy, so that what is left is still a contented one.
const _COUNTY_HAPPY := 75
## How much likelier a club is to build what it believes in than each other thing.
const _BELIEF := 4
## A debt this big, as a share of a year's wages, costs a club a level of something it can't keep up.
const _DEEP_IN_DEBT := 0.35
## How a work is spoken of once it has begun, for each Facilities.Work.
const _NAMES: Array[String] = ["a bigger stand", "a better training ground", "a better academy"]


static func after_week(career: Career) -> void:
	var begun: Array[ClubData] = []
	for club in career.clubs:
		if club.building_weeks > 0 or Managers.is_run_by_a_person(career, club):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([career.career_seed, career.season, career.current_round, club.id, "builders"])
		if rng.randf() >= _CHANCE:
			continue
		var work := _pick(club, rng)
		if work != -1 and Facilities.build(club, work):
			begun.append(club)
	if not begun.is_empty():
		Managers.each_in_turn(career, _tell.bind(career, begun))


## What a club puts first.
static func belief(club: ClubData) -> Facilities.Work:
	return posmod(hash([club.club_name, "believes in"]), Facilities.WORKS.size()) as Facilities.Work


## A Facilities.Work the club can well afford, or -1.
static func _pick(club: ClubData, rng: RandomNumberGenerator) -> int:
	if club.is_county and club.board_confidence < _COUNTY_HAPPY:
		return -1
	var spare := club.balance - roundi(Finance.year_of_wages(club) * _RESERVE)
	var choices: Array[int] = []
	for work: int in Facilities.works_at(club):
		if Facilities.problem(club, work) == "" and (club.is_county or Facilities.cost(club, work) <= spare):
			for i in _BELIEF if work == belief(club) else 1:
				choices.append(work)
	return choices[rng.randi_range(0, choices.size() - 1)] if not choices.is_empty() else -1


## When a season ends: clubs deep in debt let go of what costs the most to run. Call before the owners settle up.
static func cut_back(career: Career) -> void:
	var smaller: Array[ClubData] = []
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club) or club.balance > -Finance.year_of_wages(club) * _DEEP_IN_DEBT:
			continue
		if club.academy > 1:
			club.academy -= 1
		elif club.training_ground > 0:
			club.training_ground -= 1
		else:
			continue
		smaller.append(club)
	Managers.each_in_turn(career, func() -> void:
		var names := smaller.filter(_is_near.bind(career)).map(func(c: ClubData) -> String: return c.club_name)
		if not names.is_empty():
			Inbox.post(career, Inbox.NEWS, "Hard times at %s" % Managers.names_text(names),
					"They are deep in debt, and have had to let coaches and grounds go. Fewer good youngsters will come through there for a while.",
					People.PAPER))


## In the manager's league, or an old rival.
static func _is_near(club: ClubData, career: Career) -> bool:
	return club != career.managed_club and club.division == Managers.county_of(career.managers[career.seat]).division \
			or Derbies.are_rivals(career.managed_club, club)


static func _tell(career: Career, begun: Array[ClubData]) -> void:
	# Professional leagues hear about the rest in WorldNews.
	var near := begun.filter(func(c: ClubData) -> bool:
		return Derbies.are_rivals(career.managed_club, c) or career.world == Career.COUNTY and _is_near(c, career))
	if near.is_empty():
		return
	var lines: Array[String] = []
	for club: ClubData in near:
		lines.append("%s are building %s, which will bring it to level %d of %d.%s" % [club.club_name, _NAMES[club.building],
				Facilities.level(club, club.building) + 1, Facilities.MOST,
				" Your old rivals mean business." if Derbies.are_rivals(career.managed_club, club) else ""])
	Inbox.post(career, Inbox.NEWS, "The builders are in at %s" % Managers.names_text(near.map(
			func(c: ClubData) -> String: return c.club_name)), "\n\n".join(lines), People.PAPER)


## What is going up in the manager's league, a line for each club, or "".
static func going_up(career: Career) -> String:
	var lines: Array[String] = []
	for club in career.clubs:
		if club.building_weeks > 0 and _is_near(club, career) and not Managers.is_run_by_a_person(career, club):
			lines.append("%s: %s" % [club.club_name, _NAMES[club.building]])
	return "" if lines.is_empty() else "Being built\n" + "\n".join(lines)


## What a club has, in a line: "Training ground 2 of 5, academy 3 of 5. Building a bigger stand."
static func about(club: ClubData) -> String:
	var parts: Array[String] = []
	for work: int in Facilities.works_at(club):
		parts.append("%s %d" % [Facilities.WORKS[work][0].to_lower(), Facilities.level(club, work)])
	var out := ", ".join(parts)
	return "%s%s, out of %d.%s" % [out.left(1).to_upper(), out.substr(1), Facilities.MOST,
			" They are building %s." % _NAMES[club.building] if club.building_weeks > 0 else ""]
