class_name JobRules
extends RefCounted
## JobRules — losing a job, being offered another, and moving to it. The same for clubs
## and counties.
##
## Offers come as messages, and answering one is how a manager moves. A manager without a job
## picks from clubs that will have them at once, so nobody is ever left with nothing to do.

## The board acts when its confidence is this low, in mid-season and at the season's end.
const _SACKED_IN_SEASON := 10
const _SACKED_AFTER_SEASON := 20
## What a sacking costs a manager's standing.
const _DISGRACE := 4
const _CLUBS_AFTER_SACKING := 3
## Clubs this far below a manager's standing are glad to have them.
const _WELCOME_BELOW := 3
## Most clubs that ask at the end of one season, and the chance that any one does.
const _MOST_OFFERS := 2
const _ASKS := 0.25
## Only a manager the board is this happy with is noticed, by clubs at least this much bigger.
const _NOTICED_AT := 60
const _STEP_UP := 2
## A manager can be wanted by a club this far above their standing.
const _GAMBLE := 1


## How highly the manager is thought of, on the scale of ClubData.reputation.
static func standing(career: Career) -> int:
	return career.manager_standing if career.manager_standing > 0 \
			else career.managed_club.reputation


## After a week: the board warns, and may act.
static func after_week(career: Career, confidence_before: int) -> void:
	var club := career.managed_club
	if career.is_sacked or career.current_round >= LeagueRules.main_season_end(career):
		return
	if career.can_be_sacked and club.board_confidence <= _SACKED_IN_SEASON:
		_sack(career)
	elif club.board_confidence < Finance.WORRIED and confidence_before >= Finance.WORRIED:
		Inbox.post(career, Inbox.NEWS, "The board is worried",
				"The board expected better than this. It asked you to %s%s.\n\n%s" % [
				_aim(club), ", and the club is in debt" if club.balance < 0 else "",
				"If things don't improve soon, it will look for another manager." \
				if career.can_be_sacked else ("It won't forget this." if club.is_county \
				else "It will not be generous with next season's budgets.")], People.CHAIR)


## When a season has been judged: how the manager's standing changes. Call before clubs move
## between leagues.
static func judge_season(career: Career, old_reputation: int) -> void:
	var club := career.managed_club
	var position := LeagueRules.position_of(career, club)
	var honours_before := career.managers[career.seat].honours.size()
	_add_honours(career)
	Bainisteoir.judge_season(career, career.managers[career.seat].honours.size() - honours_before)
	var change := clampi(club.aim_position - position, -3, 3) + (2 if position == 1 else 0)
	if club.is_county:
		var stages := CountyBoard.reached(career, club) - club.aim_championship
		change += clampi(stages, -2, 3) \
				+ 3 * int(ChampionshipRules.winner(career, ChampionshipRules.ALL_IRELAND) == club)
	elif CupRules.winner(career) == club:
		change += 3
	# A manager who stays at a club comes to be seen as about as big as it is.
	var pull := clampi(roundi((old_reputation - standing(career)) * 0.25), -2, 2)
	career.manager_standing = clampi(standing(career) + change + pull, 20, 95)


static func _add_honours(career: Career) -> void:
	var club := career.managed_club
	var honours := career.managers[career.seat].honours
	if LeagueRules.champion(career, club.division) == club:
		honours.append("%d %s" % [career.season, LeagueRules.league_of(career, club).league_name])
	if club.is_county:
		if ChampionshipRules.winner(career, CountyWorld.province_of(club)) == club:
			honours.append("%d %s title" % [career.season, CountyWorld.province_of(club)])
		for cup: String in [ChampionshipRules.TAILTEANN, ChampionshipRules.ALL_IRELAND]:
			if ChampionshipRules.winner(career, cup) == club:
				honours.append("%d %s" % [career.season, cup])
	elif CupRules.winner(career) == club:
		honours.append("%d World Club Cup" % career.season)


## At the start of a season: the sack, or offers from bigger clubs.
static func start_season(career: Career) -> void:
	if career.is_sacked:
		return
	if career.can_be_sacked and career.managed_club.board_confidence <= _SACKED_AFTER_SEASON:
		_sack(career)
	else:
		_make_offers(career)


static func _sack(career: Career) -> void:
	var club := career.managed_club
	career.is_sacked = true
	career.manager_standing = maxi(standing(career) - _DISGRACE, 20)
	var target := standing(career) - _WELCOME_BELOW
	var clubs := career.clubs.filter(func(c: ClubData) -> bool: return not Managers.is_run_by_a_person(career, c) \
				and not _is_offered_to_another(career, c))
	clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		var x := absi(a.reputation - target)
		var y := absi(b.reputation - target)
		return x < y if x != y else a.id < b.id)
	clubs = clubs.slice(0, _CLUBS_AFTER_SACKING)
	_ask(career, Inbox.SACKED, "Sacked by %s" % club.club_name,
			"The board had asked you to %s. These %s would be glad to have you:" \
			% [_aim(club), "counties" if club.is_county else "clubs"], clubs, [], 99)


## Two managers can be out of a job at once, and must not be left with the same clubs to pick from.
static func _is_offered_to_another(career: Career, club: ClubData) -> bool:
	for m in career.managers:
		if m.is_sacked and m.inbox.any(func(message: InboxMessage) -> bool:
				return Inbox.can_answer(message) and club.id in message.club_ids):
			return true
	return false


static func _make_offers(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, "jobs"])
	var now := career.managed_club
	if now.board_confidence < _NOTICED_AT:
		return
	var wanted_by: Array[ClubData] = []
	for club in career.clubs:
		if not Managers.is_run_by_a_person(career, club) and club.reputation >= now.reputation + _STEP_UP \
				and club.reputation <= standing(career) + _GAMBLE and rng.randf() < _ASKS:
			wanted_by.append(club)
	if wanted_by.is_empty():
		return
	wanted_by.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	wanted_by = wanted_by.slice(0, _MOST_OFFERS)
	_ask(career, Inbox.JOB_OFFER, "%s want you as manager" % wanted_by[0].club_name \
			if wanted_by.size() == 1 else "Two %s want you as manager" % ("counties" if now.is_county else "clubs"),
			"Your work at %s has been noticed. You have until the first match to decide." % now.club_name,
			wanted_by, ["Stay at %s" % now.club_name], 1)


static func _ask(career: Career, kind: String, title: String, text: String,
		clubs: Array[ClubData], more_choices: Array[String], weeks: int) -> void:
	var choices: Array[String] = []
	var ids: Array[int] = []
	for club in clubs:
		choices.append("Join %s" % club.club_name)
		ids.append(club.id)
		text += "\n%s: %s, rated %d. Aim: %s." % [
				club.club_name, LeagueRules.league_of(career, club).league_name,
				SquadRules.team_rating(club), _aim(club)]
		text += " %s" % ClubBuilders.about(club)
		if not club.is_county:
			text += " Budget %s." % PlayerMarket.money_text(club.transfer_budget)
	choices.append_array(more_choices)
	Inbox.ask(career, kind, title, text, choices, weeks, People.CHAIR if kind == Inbox.SACKED else "").club_ids = ids


static func _aim(club: ClubData) -> String:
	return CountyBoard.aim_text(club) if club.is_county else Finance.aim_text(club).to_lower()


## Answer an offer. A choice past the clubs is to stay. Returns false, having changed nothing,
## if there is no such club.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	if choice >= m.club_ids.size():
		return true
	var club := DecisionRules.club_by_id(career, m.club_ids[choice])
	if club == null or Managers.is_run_by_a_person(career, club):   # another manager was quicker
		return false
	_move_to(career, club)
	return true


## Clear a manager's desk. Their club is run like any other from now on.
static func leave_club(manager: ManagerData) -> void:
	for p in manager.club.squad:   # nobody is left to keep a promise
		p.promised_starts = 0
		p.promise_weeks = 0
	for club: ClubData in [manager.club, manager.county]:
		if club != null:
			FallingOut.forget_all(club.squad)
	for m in manager.inbox:   # matters for the next manager
		if Inbox.can_answer(m):
			m.weeks_left = 0
	manager.talks.clear()
	manager.interview = null
	manager.has_pledged = false
	manager.club.staff = []
	ClubStyles.give(manager.club)
	if manager.county != null:
		ClubStyles.give(manager.county)


## Take over another club.
static func _move_to(career: Career, club: ClubData) -> void:
	var old := career.managed_club
	var staff := old.staff
	leave_club(career.managers[career.seat])
	career.managers[career.seat].tipped = 0
	career.managed_club = club
	club.staff = staff   # they come along
	ManManagement.new_week(career)
	career.is_sacked = false
	club.board_confidence = Finance.START_CONFIDENCE
	# A manager's own tactics and their scouts' notes go with them.
	club.saved_tactics = old.saved_tactics
	old.saved_tactics = []
	club.scouting = old.scouting
	old.scouting = []
	SquadRules.replace_unavailable(club)
	CountyClubs.ensure(career)
	Inbox.post(career, Inbox.NEWS, "Welcome to %s" % club.club_name, welcome(career, club), People.CHAIR)


## Tell somebody starting a career what the job is and where to begin.
static func first_day(career: Career) -> void:
	var club := career.managed_club
	var text := welcome(career, club) + "\n\nWhere to start:" \
			+ "\nLine-up: your fifteen is picked already, but the choice is yours." \
			+ "\nTactics: the formation, how the team plays, and who runs at kickouts and frees." \
			+ "\nTraining: harder work improves players faster, but tires and injures them."
	if not club.is_county:
		text += "\nTransfers: buy, borrow and scout players. Contracts are on the Squad screen."
	else:
		text += "\nClubs: where your players come from, and where to find more of them."
	text += "\n\nWhen you are ready, play your match, watch it from the sideline or simulate it. The game is saved after every week."
	SeasonPreview.publish(career)
	Mail.brief(career)   # so that the welcome is on top
	Inbox.post(career, Inbox.NEWS, "Welcome to %s" % club.club_name, text, People.CHAIR)
	Press.book(career)


## What the board of a professional club wants from the season, and gives for it.
static func season_ahead(career: Career) -> void:
	var club := career.managed_club
	Inbox.post(career, Inbox.NEWS, "What the board wants in %d" % career.season,
			"In the %s, the board wants you to %s.\n\n%s" % [
			LeagueRules.league_of(career, club).league_name, _aim(club), _means(career, club)], People.CHAIR)


static func _means(career: Career, club: ClubData) -> String:
	var advice := " Selling players would give you more to spend." if club.transfer_budget == 0 else ""
	return "Transfer budget %s, and %s a week to spare for wages.%s %s" % [
			PlayerMarket.money_text(club.transfer_budget),
			PlayerMarket.money_text(maxi(Finance.wage_room(club), 0)), advice,
			TransferRules.window_text(career)]


## What a club tells its new manager.
static func welcome(career: Career, club: ClubData) -> String:
	var text := "You are the new manager of %s. The board wants you to %s." % [
			club.club_name, _aim(club)]
	var profile := career.managers[career.seat].profile
	if profile != null and profile.home == club.club_name:
		text = "Welcome home. Everybody in the county knows your people, and they will all have advice for you. " + text
	if club.is_county:
		return text
	return "%s\n\n%s" % [text, _means(career, club)]
