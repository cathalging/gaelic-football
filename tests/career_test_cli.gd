extends SceneTree
## Plays through two seasons of a Manager Career with quick made-up results, and checks the
## fixtures, tables, finals, promotion and saving. Then simulates one real round through
## RoundSimulator, pausing it part way. Exits 1 on any failure.
##
##   godot --headless --path . -s tests/career_test_cli.gd

var _failures := 0


func _initialize() -> void:
	var career := CareerFactory.create("Kerry", 42)
	_check(career.clubs.size() == 32 and career.managed_club.club_name == "Kerry", "32 counties")
	_check(CareerStore.to_text(career) == CareerStore.to_text(CareerFactory.create("Kerry", 42)),
			"same seed gives the same career")
	for club in career.clubs:
		_check(_line_up_is_valid(club), "%s line-up" % club.club_name)
	_test_tactics()
	_test_squad_life()
	_test_dealings()
	_test_scouting()
	_test_jobs()
	_test_county_board()
	_test_early_deals()
	_test_bainisteoir()
	_test_press()
	_test_mail()
	_test_loans()
	_test_old_saves()
	_test_decisions(career)
	for _season in 2:
		_play_season(career)
	_check(career.history.size() == 2 and career.season == CareerFactory.FIRST_SEASON + 2, "history")
	_check(CareerStore.from_text("{") == null and CareerStore.from_text("{\"version\":1}") == null
			and CareerStore.from_text("{\"version\":2}\n{}") == null and CareerStore.from_text("{\"version\":99}\n{}") == null,
			"a damaged save is refused")
	_test_round_simulator(career)
	print("career test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


## A career saved by every earlier version must still load, with nothing lost.
func _test_old_saves() -> void:
	var file := FileAccess.open_compressed("res://tests/saves/county_v1.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	var career := CareerStore.from_text(file.get_as_text())
	_check(career != null, "a version 1 save loads")
	if career == null:
		return
	_check(career.current_round == 4 and career.managed_club.club_name == "Kerry"
			and career.managed_club.squad[3].display_name == "Keeper Of Saves", "its progress is kept")
	_check(career.world == Career.COUNTY and career.leagues.size() == 4
			and career.managed_club.id == 1 and career.next_club_id == 33, "leagues and ids are added")
	_check(LeagueRules.table(career, 1)[0].played == 3, "its results still count")
	for p in career.managed_club.squad:
		_check(p.potential >= SquadRules.natural_rating(p), "players get a potential")
	_play_season(career)

	file = FileAccess.open_compressed("res://tests/saves/county_v3.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	career = CareerStore.from_text(file.get_as_text())
	_check(career != null and career.current_round == 9 and not LeagueRules.is_season_over(career)
			and career.fixtures[-1].cup != "", "a finished version 3 season goes on to the championship")
	_play_season(career)

	file = FileAccess.open_compressed("res://tests/saves/county_v4.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	career = CareerStore.from_text(file.get_as_text())
	_check(career != null and career.current_round == 13 and career.managed_club.aim_championship > 0
			and career.managed_club.board_confidence == Finance.START_CONFIDENCE
			and career.managed_club.reputation > 0, "a version 4 county gets a board")
	_play_season(career)


func _test_decisions(career: Career) -> void:
	var club := career.managed_club
	var a := club.squad[2]
	var b := club.squad[20]
	_check(DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club,
			[a.id, b.id])) and club.squad[2] == b and club.squad[20] == a, "a swap decision")
	var before := CareerStore.to_text(career)
	for bad: ManagerDecision in [
		ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club, [a.id, 999999]),
		ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club, [a.id]),
		ManagerDecision.make(TacticsEdits.SET_CHOICE, club, [0, 7]),
		ManagerDecision.make("nonsense", club),
	]:
		_check(not DecisionRules.apply(career, bad), "a bad %s decision is refused" % bad.kind)
	_check(CareerStore.to_text(career) == before, "and changes nothing")
	DecisionRules.apply(career, ManagerDecision.make(DecisionRules.PICK_BEST, club))


## Injuries, training, playing-time promises and the inbox.
func _test_squad_life() -> void:
	var career := CareerFactory.create("Glenvarra", 5, Career.PRO)
	var club := career.managed_club
	var hurt := club.squad[3]
	hurt.injury_weeks = 3
	var changes := SquadRules.replace_unavailable(club)
	_check(changes.size() == 1 and changes[0][0] == hurt and club.squad[3].position == "DEF",
			"a back stands in for an injured back")
	_check(not DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club,
			[hurt.id, club.squad[3].id])), "an injured player can't be put in the team")
	for p in club.squad:
		if p.position == "GK":
			p.injury_weeks = 2
	SquadRules.pick_best(club)
	_check(club.squad.size() == 26 and SquadLife.is_available(club.squad[0]),
			"someone goes in goal when both keepers are out")

	_check(DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SET_TRAINING, club, [2, 1]))
			and club.training_intensity == 2 and club.training_focus == 1, "a training decision")
	_check(not DecisionRules.apply(career, ManagerDecision.make(DecisionRules.SET_TRAINING, club,
			[3, 0])), "a bad training decision is refused")

	var p := club.squad[20]
	var m := Inbox.ask(career, Inbox.WANTS_GAMES, "", "", ["Yes", "No"], 2)
	m.player_id = p.id
	_check(not DecisionRules.apply(career, ManagerDecision.make(DecisionRules.ANSWER, club, [m.id, 2])),
			"an answer that wasn't offered is refused")
	_check(DecisionRules.apply(career, ManagerDecision.make(DecisionRules.ANSWER, club, [m.id, 0]))
			and p.promised_starts > 0 and p.morale > 50, "a promise lifts a player")
	_check(not DecisionRules.apply(career, ManagerDecision.make(DecisionRules.ANSWER, club, [m.id, 1])),
			"a message is answered once")
	for _week in SquadLife.PROMISE_WEEKS:
		SquadLife.after_week(career)
	_check(p.morale < 50 and p.promise_weeks == 0, "a broken promise hurts")

	_check(_growth(SquadLife.Intensity.HARD) > _growth(SquadLife.Intensity.LIGHT),
			"hard training brings youngsters on faster")


## Bids, contracts, sales and releases, all as decisions.
func _test_dealings() -> void:
	var file := FileAccess.open_compressed("res://tests/saves/pro_v2.sav", FileAccess.READ,
			FileAccess.COMPRESSION_ZSTD)
	var old := CareerStore.from_text(file.get_as_text())
	_check(old != null and old.current_round == 4 and old.managed_club.balance > 0
			and old.managed_club.transfer_budget > 0, "a version 2 save gets money")

	var career := CareerFactory.create("Glenvarra", 5, Career.PRO)
	var club := career.managed_club
	var seller: ClubData = null
	var target: PlayerData = null
	for other in career.clubs:
		for p in other.squad:
			if target == null and other != club and TransferRules.can_spare(other, p) \
					and TransferRules.asking_price(career, p, other) < club.transfer_budget / 2 \
					and SquadRules.natural_rating(p) > 55 and p.contract_until > career.season:
				seller = other
				target = p
	var price := TransferRules.asking_price(career, target, seller)
	_check(not _decide(career, DecisionRules.BID, [target.id, club.transfer_budget + 1]),
			"a bid over the budget is refused")
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 90000, 2029]),
			"no contract before a fee is agreed")
	_check(_decide(career, DecisionRules.BID, [target.id, roundi(price * 0.85)])
			and TransferRules.talk_with(career, target.id).fee == -1, "a low bid is turned down")
	_check(_decide(career, DecisionRules.BID, [target.id, price])
			and TransferRules.talk_with(career, target.id).fee == price, "the asking price is accepted")
	var demand := ContractRules.wage_demand(career, target, club, 3, seller)
	_check(_decide(career, DecisionRules.OFFER_CONTRACT, [target.id, roundi(demand * 0.9), 2029])
			and target in seller.squad, "a low wage is turned down")
	var money := [club.balance, seller.balance, club.squad.size(), seller.squad.size()]
	_check(_decide(career, DecisionRules.OFFER_CONTRACT, [target.id, demand, 2029]), "a fair wage")
	_check(target in club.squad and target not in seller.squad and target.contract_until == 2029
			and [club.balance, seller.balance, club.squad.size(), seller.squad.size()]
			== [money[0] - price, money[1] + price, money[2] + 1, money[3] - 1], "the player moves")

	var starter := club.squad[4]
	var others := club.squad.slice(0, 15)
	_check(_decide(career, DecisionRules.RELEASE, [starter.id]) and starter in career.free_agents
			and starter not in club.squad and club.squad[4].position == "DEF"
			and club.squad.slice(0, 4) == others.slice(0, 4)
			and club.squad.slice(5, 15) == others.slice(5, 15), "a released starter is replaced")
	_check(not _decide(career, DecisionRules.RELEASE, [seller.squad[0].id]),
			"another club's player can't be released")

	var wanted := club.squad[9]
	var m := Inbox.ask(career, Inbox.BID, "", "", ["Accept", "More", "No"], 1)
	m.player_id = wanted.id
	m.club_id = seller.id
	m.amount = 1000000
	var before := club.balance
	_check(_decide(career, DecisionRules.ANSWER, [m.id, 0]) and wanted in seller.squad
			and club.balance == before + 1000000, "accepting a bid sells the player")
	career.current_round = 5
	_check(not _decide(career, DecisionRules.BID, [seller.squad[5].id, 1000]),
			"no bids outside a window")
	var academy := club.academy
	club.balance = 100000000
	_check(_decide(career, DecisionRules.BUILD_ACADEMY, []) and club.academy == academy + 1, "academy")
	var county := CareerFactory.create("Kerry", 1)
	_check(not _decide(county, DecisionRules.RELEASE, [county.managed_club.squad[20].id]),
			"counties have no transfers")
	_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career)))
			== CareerStore.to_text(career), "it all saves")


## What a manager knows about players elsewhere, and what scouts add to it.
func _test_scouting() -> void:
	var career := CareerFactory.create("Frisco Foghorns", 11, Career.PRO)
	var club := career.managed_club
	var others := career.clubs.filter(func(c: ClubData) -> bool: return c != club)
	for home: ClubData in others:
		for p in home.squad:
			var truth := SquadRules.natural_rating(p)
			var seen := Scouting.rating(career, p, home)
			if seen.x > truth or seen.y < truth or seen.y - seen.x < 3:
				_check(false, "a rating of %d should not be seen as %s" % [truth, seen])
				return
	_check(Scouting.range_text(Scouting.rating(career, club.squad[0], club)) \
			== str(SquadRules.natural_rating(club.squad[0])), "own players are known")
	var targets: Array[PlayerData] = []
	for i in Scouting.SCOUTS + 1:
		targets.append(others[i].squad[0])
	for i in Scouting.SCOUTS:
		_check(_decide(career, DecisionRules.SCOUT, [targets[i].id, 1]), "a scout can be sent")
	_check(not _decide(career, DecisionRules.SCOUT, [targets[-1].id, 1]), "there are only so many scouts")
	_check(not _decide(career, DecisionRules.SCOUT, [targets[0].id, 1]), "nobody is watched twice")
	_check(not _decide(career, DecisionRules.SCOUT, [club.squad[0].id, 1]), "own players are not scouted")
	_check(_decide(career, DecisionRules.SCOUT, [targets[1].id, 0]), "a scout can be called back")
	for _week in 3:
		WeekRules.finish_week(career)
	var home := TransferRules.club_of(career, targets[0].id)
	_check(Scouting.knowledge(career, targets[0], home) == Scouting.COMPLETE, "three weeks are enough")
	_check(career.inbox.any(func(m: InboxMessage) -> bool:
		return m.title == "Scout report: %s" % targets[0].display_name), "the scout reports back")
	_check(career.inbox.any(func(m: InboxMessage) -> bool:
		return m.title.begins_with("Your scouts like")), "idle scouts suggest somebody")
	var copy := CareerStore.from_text(CareerStore.to_text(career))
	_check(copy.managed_club.scouting.size() == club.scouting.size() \
			and copy.managed_club.scouting[0].knowledge == Scouting.COMPLETE, "reports are saved")


## Being sacked, being offered jobs, and moving.
func _test_jobs() -> void:
	var career := CareerFactory.create("Frisco Foghorns", 11, Career.PRO)
	var old := career.managed_club
	old.board_confidence = Finance.WORRIED + 1
	old.balance = -1   # which the board likes even less than a defeat
	_check(_decide(career, DecisionRules.SET_SACKING, [0]) and not career.can_be_sacked, "no sacking")
	old.board_confidence = 0
	WeekRules.finish_week(career)
	_check(not career.is_sacked, "nobody is sacked where that is turned off")
	_decide(career, DecisionRules.SET_SACKING, [1])
	old.board_confidence = 0
	old.saved_tactics.append(TacticsData.new())
	WeekRules.finish_week(career)
	_check(career.is_sacked, "a board without confidence acts")
	var m := career.inbox[0]
	_check(m.kind == Inbox.SACKED and m.choices.size() == 3 and m.club_ids.size() == 3, "three clubs offer")
	_check(CareerStore.from_text(CareerStore.to_text(career)).is_sacked, "a sacking is saved")
	_check(_decide(career, DecisionRules.ANSWER, [m.id, 1]), "a job can be taken")
	_check(career.managed_club != old and career.managed_club.id == m.club_ids[1]
			and not career.is_sacked and career.managed_club.saved_tactics.size() == 1
			and old.saved_tactics.is_empty(), "the manager has moved")
	_check(not _decide(career, DecisionRules.ANSWER, [m.id, 0]), "only one job at a time")
	while not LeagueRules.is_season_over(career):
		career.managed_club.board_confidence = 70
		WeekRules.finish_week(career)
	career.manager_standing = 95
	CareerFactory.start_next_season(career)
	_check(career.history[-1].managed_club == career.managed_club, "the club is in the record")
	var offers := career.inbox.filter(func(o: InboxMessage) -> bool: return o.kind == Inbox.JOB_OFFER)
	_check(offers.size() == 1 and offers[0].choices.size() == 3, "a great manager is wanted")
	var stayed := career.managed_club
	_check(_decide(career, DecisionRules.ANSWER, [offers[0].id, 2]) and career.managed_club == stayed,
			"offers can be turned down")


## Signing a player for next season, and losing one that way.
func _test_early_deals() -> void:
	var career := CareerFactory.create("Glenvarra", 5, Career.PRO)
	var club := career.managed_club
	club.wage_budget = 100000000
	var home: ClubData = career.clubs[career.clubs.find(club) + 1]
	var target := home.squad[20]
	target.contract_until = career.season
	target.age = 24
	var until := career.season + 2
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 90000, until]), "not in a window")
	career.current_round = 13
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [home.squad[19].id, 90000, until])
			or home.squad[19].contract_until == career.season, "only when a contract is ending")
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 90000, career.season]),
			"it has to cover next season")
	_check(_decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 90000, until])
			and target.next_club == club.id and target in home.squad, "they agree, and stay for now")
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 95000, until])
			and not TransferRules.can_spare(home, target), "a deal is a deal")
	var ours := club.squad[18]
	ours.contract_until = career.season
	ours.age = 24
	EarlyDeals.agree(career, ours, club, home, 5000, until)
	_check("will leave" in career.inbox[0].title, "the manager hears of it")
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [ours.id, 90000, until]), "too late to keep them")
	career = CareerStore.from_text(CareerStore.to_text(career))
	club = career.managed_club
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	CareerFactory.start_next_season(career)
	var place := DecisionRules.place_of(club, target.id)
	_check(place != -1 and club.squad[place].wage == 90000 and club.squad[place].contract_until == until
			and club.squad[place].next_club == 0, "they arrive, on the wage agreed")
	_check(DecisionRules.place_of(club, ours.id) == -1, "and ours has gone")


## A county board's targets, the sack, and moving to another county.
func _test_county_board() -> void:
	var career := CareerFactory.create("Kerry", 12)
	var kerry := career.managed_club
	_check(kerry.aim_championship == CountyBoard.Reached.FINAL and kerry.aim_position == 1
			and career.inbox[0].title.begins_with("What the board wants"), "the best are asked for most")
	for club in career.clubs:
		_check(club.aim_position in range(1, 8) and club.aim_championship > 0, "every county has targets")
	_check(_decide(career, DecisionRules.SET_SACKING, [0]) and not career.can_be_sacked, "no sacking")
	kerry.board_confidence = 0
	WeekRules.finish_week(career)
	_check(not career.is_sacked, "no county sacks where that is turned off")
	_decide(career, DecisionRules.SET_SACKING, [1])
	kerry.board_confidence = 0
	WeekRules.finish_week(career)
	var m := career.inbox[0]
	_check(career.is_sacked and m.kind == Inbox.SACKED and "€" not in m.text, "a county board acts")
	_check(_decide(career, DecisionRules.ANSWER, [m.id, 0]) and career.managed_club != kerry
			and not career.is_sacked and "€" not in career.inbox[0].text, "another county takes them")
	while not LeagueRules.is_season_over(career):
		career.managed_club.board_confidence = 70
		WeekRules.finish_week(career)
	for club in career.clubs:
		var got := CountyBoard.reached(career, club)
		_check((got == CountyBoard.Reached.WON) == (ChampionshipRules.winner(career,
				ChampionshipRules.ALL_IRELAND) == club), "only the champions win")
		_check((got == CountyBoard.Reached.TAILTEANN_WON) == (ChampionshipRules.winner(career,
				ChampionshipRules.TAILTEANN) == club), "only the Tailteann Cup winners win it")
	CareerFactory.start_next_season(career)
	_check(career.history[-1].managed_club == career.managed_club or career.is_sacked, "in the record")


## Creating a manager, what their skills do, and learning more.
func _test_bainisteoir() -> void:
	for key: String in Bainisteoir.BACKGROUNDS:
		var levels: Array = Bainisteoir.BACKGROUNDS[key][2]
		_check(levels.size() == Bainisteoir.SKILLS.size() and levels.reduce(func(a: int, b: int) -> int:
			return a + b) == 6, "%s is as good a start as any" % key)
	var form := ManagerForm.new()
	form.manager_name = "Ann Daly"
	form.home = "Clare"
	form.background = "scientist"
	var career := CareerFactory.create("Clare", 9)
	var club := career.managed_club
	var make := func() -> ManagerDecision:
		return ManagerDecision.make(DecisionRules.SET_PROFILE, club, form.numbers(), form.words())
	form.home = "Atlantis"
	_check(not DecisionRules.apply(career, make.call()), "a home that isn't there is refused")
	form.home = "Clare"
	_check(DecisionRules.apply(career, make.call()) and career.managers[0].manager_name == "Ann Daly",
			"a manager is created")
	form.background = "star"
	_check(not DecisionRules.apply(career, make.call()), "the past can't be changed")
	form.background = "scientist"
	form.outfit = 1
	_check(DecisionRules.apply(career, make.call()) and career.managers[0].profile.skills[3] == 4,
			"a look can")
	var manager := career.managers[0]
	_check(Bainisteoir.injury_rate(manager) < 1.0 and Bainisteoir.injury_rate(null) == 1.0
			and Bainisteoir.level(career, career.clubs[0], Bainisteoir.Skill.FITNESS) == 0, "skills count for their own club")
	_check(not _decide(career, DecisionRules.LEARN, [0]), "nothing is learned without points")
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_check(manager.won + manager.drawn + manager.lost == LeagueRules.club_fixtures(career, club).size(),
			"every match is in the record")
	CareerFactory.start_next_season(career)
	_check(manager.profile.points > 0 and _decide(career, DecisionRules.LEARN, [0])
			and manager.profile.skills[0] == 2, "a season teaches something")
	_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career)))
			== CareerStore.to_text(career), "the manager is saved")


## Interviews: booking, answering, promising a win, and every question in the list making sense.
## The people around a club write to its manager, and answers do what they say.
func _test_mail() -> void:
	var seen := {}
	for world: Array in [["Glenvarra", Career.PRO], ["Leitrim", Career.COUNTY]]:
		var career := CareerFactory.create(world[0], 33, world[1])
		JobRules.first_day(career)
		var count := 0
		var weeks := 0
		while not LeagueRules.is_season_over(career):
			career.managed_club.board_confidence = 60
			for m in career.inbox.duplicate():
				if m.is_read:
					continue
				m.is_read = true
				count += 1
				_check(m.sender != "" and m.sender_job != "" and "{" not in m.title + m.text, "%s is signed" % m.title)
				if m.kind in [Inbox.OFFICE, Inbox.BRIEFING] and Inbox.can_answer(m):
					seen[m.event] = true
					_check(_decide(career, DecisionRules.ANSWER, [m.id, weeks % m.choices.size()]), "%s is answered" % m.title)
			weeks += 1
			WeekRules.finish_week(career)
		_check(career.inbox.filter(func(m: InboxMessage) -> bool: return m.kind == Inbox.BRIEFING).size() <= 1, "one briefing at a time")
		_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "mail saves")
		print("%s: %d messages in %d weeks" % [world[0], count, weeks])
	print("events seen: ", seen.keys())
	var career := CareerFactory.create("Leitrim", 33, Career.COUNTY)
	for key: String in MailEvents.ALL:
		for choice in MailEvents.ALL[key][4].size():
			var m := Mail.post_event(career, key, career.managed_club.squad[4])
			_check(_decide(career, DecisionRules.ANSWER, [m.id, choice]) and "{" not in m.title + m.text + "".join(m.choices), "%s, answer %d" % [key, choice])
	var p := career.managed_club.squad[4]
	p.condition = 50
	var knock := Mail.post_event(career, "knock", p)
	_check(_decide(career, DecisionRules.ANSWER, [knock.id, 0]) and p.condition == 68
			and "energy +18" in knock.text, "resting a player rests them")
	_decide(career, DecisionRules.PICK_BEST, [])
	var reserve := career.managed_club.squad[18]
	career.managed_club.squad[18] = career.managed_club.squad[2]
	career.managed_club.squad[2] = reserve
	Mail.brief(career)
	_check(_decide(career, DecisionRules.ANSWER, [career.inbox[0].id, 0])
			and career.managed_club.squad.find(reserve) >= SquadRules.STARTERS, "the assistant picks the team")


func _test_press() -> void:
	for key: String in PressQuestions.ALL:
		var row := PressQuestions.row(key)
		_check(row.size() == 4 and row[3].size() == 3 and row[3].all(func(a: Array) -> bool:
			return a.size() == 3 and not a[1].is_empty()), "question %s is complete" % key)
	var asked := {}
	for world: Array in [["Glenvarra", Career.PRO], ["Leitrim", Career.COUNTY]]:
		var career := CareerFactory.create(world[0], 21, world[1])
		JobRules.first_day(career)
		var manager := career.managers[0]
		_check(manager.interview != null and manager.interview.questions.size() == 2, "the press wants to meet a new manager")
		_check(not _decide(career, DecisionRules.PRESS_ANSWER, [3]), "only answers on offer")
		var weeks := 0
		for _season in 2:
			while not LeagueRules.is_season_over(career):
				career.managed_club.board_confidence = 60
				if manager.interview != null:
					weeks += 1
					for i in manager.interview.questions.size():
						asked[manager.interview.questions[i]] = true
						var text := Press.question_text(career, manager.interview, i)
						_check("{" not in text and "the player" not in text and "the opposition" not in text, text)
						_check(_decide(career, DecisionRules.PRESS_ANSWER, [weeks % 3]), "an answer")
					_check(manager.interview == null and not manager.cuttings.is_empty(), "an interview ends")
				WeekRules.finish_week(career)
			CareerFactory.start_next_season(career)
		_check(weeks > 8 and weeks < 40, "interviews now and then (%d)" % weeks)
		_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career)))
				== CareerStore.to_text(career), "it all saves")
	_check(asked.size() > 20, "plenty of different questions (%d)" % asked.size())
	print("never asked: ", PressQuestions.ALL.keys().filter(func(k: String) -> bool: return not asked.has(k)))

	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	JobRules.first_day(career)
	var manager := career.managers[0]
	var before := career.managed_club.squad[5].morale
	manager.interview.questions = ["next"]
	_decide(career, DecisionRules.PRESS_ANSWER, [0])
	_check(manager.has_pledged and career.managed_club.squad[5].morale > before, "a promise lifts the squad")
	WeekRules.finish_week(career)
	_check(not manager.has_pledged and career.inbox.any(func(m: InboxMessage) -> bool:
		return "You told the press" in m.text), "and is remembered")
	Press.book(career)
	var standing := manager.press
	_check(_decide(career, DecisionRules.SKIP_PRESS, []) and manager.interview == null
			and manager.press < standing, "the assistant can go")


func _test_loans() -> void:
	var career := CareerFactory.create("Frisco Foghorns", 11, Career.PRO)
	var club := career.managed_club
	var target: PlayerData = null
	var home: ClubData = null
	for other in career.clubs:
		for p in other.squad:
			if target == null and LoanRules.can_borrow(career, p, other, club):
				target = p
				home = other
	_check(not _decide(career, DecisionRules.LOAN_IN, [home.squad[3].id]), "starters are not lent")
	_check(_decide(career, DecisionRules.LOAN_IN, [target.id]) and target in club.squad
			and target not in home.squad, "a player can be borrowed")
	_check(not _decide(career, DecisionRules.OFFER_CONTRACT, [target.id, 90000, 2030])
			and not _decide(career, DecisionRules.LIST_PLAYER, [target.id, 1])
			and not _decide(career, DecisionRules.RELEASE, [target.id]), "a borrowed player is not ours")
	var lent: PlayerData = null
	for p in club.squad:
		if lent == null and LoanRules.best_club_for(career, p) != null:
			lent = p
	_check(lent != null and _decide(career, DecisionRules.LOAN_OUT, [lent.id])
			and lent not in club.squad and _line_up_is_valid(club), "a player can be lent")
	_check(career.clubs.any(func(c: ClubData) -> bool: return c.squad.slice(0, 15).has(lent)),
			"a lent player starts")
	lent.contract_until = 2030
	target.contract_until = 2030
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_check(target in club.squad, "loans last the season")
	_check(career.inbox.filter(func(m: InboxMessage) -> bool:
		return m.title.begins_with("How the 2027") or m.title.begins_with("Around the")).size() == 3,
			"news from the leagues")
	CareerFactory.start_next_season(career)
	_check(lent in club.squad and lent.loan_from == 0 and target not in club.squad
			and TransferRules.club_of(career, target.id) != null, "everyone goes home")


func _decide(career: Career, kind: String, numbers: Array[int]) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, numbers))


## Rating points the under-23s of a world gain in a season of one kind of training.
func _growth(intensity: int) -> int:
	var career := CareerFactory.create("Glenvarra", 5, Career.PRO)
	var gain := 0
	for club in career.clubs:
		club.training_intensity = intensity
	for _week in 18:
		SquadLife.after_week(career)
	for club in career.clubs:
		for p in club.squad:
			if p.age < 23:
				gain += SquadRules.natural_rating(p) - p.season_start_rating
	return gain


func _test_tactics() -> void:
	var fresh := TacticsData.new()
	for choice in TacticsChoices.CHOICES.size():
		var tactics := TacticsData.new()
		TacticsChoices.apply(tactics, choice, TacticsChoices.MIDDLE)
		for field: String in TacticsChoices.CHOICES[choice]["values"]:
			_check(tactics.get(field) == fresh.get(field), "%s middle option is the default" % field)
		for option in 3:
			TacticsChoices.apply(tactics, choice, option)
			_check(TacticsChoices.current(tactics, choice) == option, "tactics option reads back")


func _play_season(career: Career) -> void:
	if career.current_round == 1:
		_check_fixtures(career)
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	for division in range(1, 5):
		var rows := LeagueRules.table(career, division)
		var points := 0
		for row in rows:
			points += row.league_points()
			_check(row.played == 7, "everyone plays 7")
		_check(points == 56, "two points a match")
		_check(LeagueRules.champion(career, division) in [rows[0].club, rows[1].club], "champion")
	_check_championship(career)

	var text := CareerStore.to_text(career)
	var loaded := CareerStore.from_text(text)
	_check(loaded != null and CareerStore.to_text(loaded) == text, "save and load")
	_check(loaded.fixtures[0].home in loaded.clubs, "clubs are still shared after loading")

	var ids := career.next_player_id
	CareerFactory.start_next_season(career)
	for division in range(1, 5):
		_check(LeagueRules.clubs_in(career, division).size() == 8, "eight in each division")
	for club in career.clubs:
		_check(club.squad.size() == 26, "full panel")
	_check(career.next_player_id > ids, "youngsters replace retired players")


func _check_championship(career: Career) -> void:
	var sizes: Array[int] = []
	var played := {}   # competition → matches each county had in it
	for cup_round in ChampionshipRules.rounds(career):
		var week := LeagueRules.round_fixtures(career, ChampionshipRules.week_of(career, cup_round), 0)
		sizes.append(week.size())
		var busy := {}
		for f in week:
			for club: ClubData in [f.home, f.away]:
				_check(not busy.has(club), "one match a week")
				busy[club] = true
				var key := "%s %s" % [f.cup, club.club_name]
				played[key] = played.get(key, 0) + 1
	_check(sizes == [4, 12, 8, 4, 16, 16, 8, 8, 4, 2], "matches in each championship round %s" % [sizes])
	for cup: String in CountyWorld.PROVINCES.keys() + [ChampionshipRules.ALL_IRELAND, ChampionshipRules.TAILTEANN]:
		_check(ChampionshipRules.winner(career, cup) != null, "%s has a winner" % cup)
	var ranked := ChampionshipRules.ranking(career)
	var best := ChampionshipRules.qualifiers(career, ranked)
	_check(ranked.size() == 32 and best.size() == 16, "sixteen in each competition")
	for club in career.clubs:
		var cup := ChampionshipRules.ALL_IRELAND if club in best else ChampionshipRules.TAILTEANN
		_check(played.get("%s %s" % [cup, club.club_name], 0) >= 2, "%s get a second chance" % club.club_name)
	_check(not ChampionshipRules.is_out(career, ChampionshipRules.winner(career, ChampionshipRules.TAILTEANN)),
			"winners are not out")
	if not career.history.is_empty():
		_check(career.history[-1].second_cup_winner in best, "the Tailteann Cup winners are promoted")


func _check_fixtures(career: Career) -> void:
	_check(career.fixtures.size() == 4 * 28, "28 league matches a division")
	for club in career.clubs:
		var opponents := {}
		var rounds := {}
		var home := 0
		for f in LeagueRules.club_fixtures(career, club):
			opponents[f.away if f.home == club else f.home] = true
			rounds[f.round_number] = true
			home += int(f.home == club)
		_check(opponents.size() == 7 and rounds.size() == 7 and not opponents.has(club),
				"everyone once, one a round")
		_check(home == 3 or home == 4, "home and away balance (%d)" % home)


func _test_round_simulator(career: Career) -> void:
	var f := career.fixtures[0]
	var simulator := RoundSimulator.new()
	simulator.add(f)
	simulator.resume()
	OS.delay_msec(500)
	simulator.pause()
	var reached := simulator.progress()
	_check(reached > 0.0 and reached < 1.0, "pause part way")
	OS.delay_msec(100)
	_check(simulator.progress() == reached, "stays paused")
	simulator.resume()
	while not simulator.is_done():
		OS.delay_msec(20)
	simulator.apply()
	_check(f.played and MatchReport.same_result(f.result, MatchRunner.simulate(f.home, f.away, f.match_seed)),
			"background result matches a direct one")


func _line_up_is_valid(club: ClubData) -> bool:
	for i in SquadRules.STARTERS:
		if club.squad[i].position != SquadRules.line_up(club)[i]:
			return false
	return true


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
