extends SceneTree
## Checks a career shared by several managers: joining and leaving, whose inbox is
## whose, bids between them, jobs, the week waiting for everyone, and three seasons of it.
## Exits 1 on any failure.
##
##   godot --headless --path . -s tests/shared_career_test_cli.gd

var _failures := 0


func _initialize() -> void:
	_test_joining()
	_test_decisions()
	_test_bids()
	_test_jobs()
	_test_seasons(_shared())
	var counties := CareerFactory.create("Kerry", 11)
	for i in 3:
		Managers.join(counties, "", counties.clubs[i * 9 + 1])
	_test_seasons(counties)
	print("shared career test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


## Glenvarra with three more managers, in clubs from different leagues.
func _shared() -> Career:
	var career := CareerFactory.create("Glenvarra", 11, Career.PRO)
	Managers.rename(career, 0, "Ann")
	for row: Array in [["Ben", 1], ["Cara", 14], ["Dan", 55]]:
		var club := career.clubs[row[1]]
		if club == career.managed_club:
			club = career.clubs[row[1] + 1]
		Managers.join(career, row[0], club)
	return career


func _test_joining() -> void:
	var career := _shared()
	_check(career.managers.size() == 4 and career.seat == 0
			and career.managed_club.club_name == "Glenvarra", "three join, and the turn stays")
	_check(Managers.join(career, "Eve", career.managers[2].club) == -1, "a club has one manager")
	_check(Managers.join(career, "Eve", null) == -1, "somebody has to pick a club")
	_check(not Managers.is_run_by_a_person(career, null), "nobody runs free agents")
	var free := career.clubs.filter(func(c: ClubData) -> bool:
		return not Managers.is_run_by_a_person(career, c))
	Managers.join(career, " Ben ", free[0])
	_check(career.managers[4].manager_name == "Ben 2", "names are different")
	_check(career.managers[4].inbox.size() == 1 and career.inbox.is_empty(), "a welcome for them alone")
	career.seat = 3
	_check(Managers.leave(career, 1) and career.seat == 2 and Managers.name_of(career, 2) == "Dan"
			and career.managers.size() == 4, "leaving keeps the turn with the same manager")
	var text := CareerStore.to_text(career)
	var copy := CareerStore.from_text(text)
	_check(CareerStore.to_text(copy) == text and copy.managers.size() == 4 and copy.seat == 2
			and copy.managed_club == copy.managers[2].club, "a shared career is saved")
	while career.managers.size() > 1:
		Managers.leave(career, 0)
	_check(not Managers.leave(career, 0) and career.seat == 0, "the last manager can't leave")


func _test_decisions() -> void:
	var career := _shared()
	var ben := career.managers[1]
	_check(_decide(career, 1, DecisionRules.SET_SACKING, [0]) and not ben.can_be_sacked
			and career.can_be_sacked and career.seat == 0, "a decision is for the one who made it")
	var target := _somebody_to_scout(career, ben.club)
	_check(_decide(career, 1, DecisionRules.SCOUT, [target.id, 1])
			and ben.club.scouting.size() == 1 and career.managed_club.scouting.is_empty(), "their own scouts")
	var m: InboxMessage = Managers.as_manager_of(career, ben.club, func() -> InboxMessage:
		return Inbox.ask(career, Inbox.CONTRACTS, "", "", ["Yes", "No"], 5))
	_check(not _decide(career, 0, DecisionRules.ANSWER, [m.id, 1])
			and _decide(career, 1, DecisionRules.ANSWER, [m.id, 1]), "nobody answers another's messages")
	for seat in 4:
		_check(not Managers.everyone_is_ready(career), "the week waits")
		_check(_decide(career, seat, DecisionRules.READY, [1]), "ready")
	_check(Managers.everyone_is_ready(career), "until everyone is ready")
	WeekRules.finish_week(career)
	_check(not career.managers.any(func(x: ManagerData) -> bool: return x.is_ready), "and starts again")
	var kept := career.fixtures.filter(func(f: FixtureData) -> bool: return f.report != null)
	_check(kept.size() >= 2, "each manager's match keeps its report")


func _test_bids() -> void:
	var career := _shared()
	var buyer := career.managers[0].club
	var ben := career.managers[1]
	var target: PlayerData = null
	for p in ben.club.squad:
		if TransferRules.can_spare(ben.club, p) and p.contract_until > career.season \
				and ContractRules.is_interested(p, buyer, ben.club) and (target == null or p.wage < target.wage):
			target = p
	buyer.transfer_budget = 5_000_000
	buyer.balance = 5_000_000
	buyer.wage_budget *= 2
	_check(_decide(career, 0, DecisionRules.BID, [target.id, 400_000]), "a bid between managers")
	var asked := ben.inbox[0]
	_check(asked.kind == Inbox.BID and Inbox.can_answer(asked) and target in ben.club.squad, "it waits")
	_check(not _decide(career, 0, DecisionRules.BID, [target.id, 500_000]), "one at a time")
	_check(_decide(career, 1, DecisionRules.ANSWER, [asked.id, 1])
			and TransferRules.talk_with(career, target.id).fee < 0, "asking for more")
	_check(_decide(career, 0, DecisionRules.BID, [target.id, 480_000]), "a better bid")
	_check(_decide(career, 1, DecisionRules.ANSWER, [ben.inbox[0].id, 0])
			and TransferRules.talk_with(career, target.id).fee == 480_000, "accepted")
	var before := ben.club.balance
	var wage := ContractRules.wage_demand(career, target, buyer, 3, ben.club)
	_check(_decide(career, 0, DecisionRules.OFFER_CONTRACT, [target.id, wage, career.season + 2])
			and target in buyer.squad and target not in ben.club.squad
			and ben.club.balance == before + 480_000, "and the player moves")
	_check("has joined" in ben.inbox[0].title, "the seller hears of it")
	_check(not LoanRules.can_borrow(career, ben.club.squad[-1], ben.club, buyer), "no loans between them")


func _test_jobs() -> void:
	var career := _shared()
	for seat in 2:
		career.managers[seat].club.board_confidence = 0
	WeekRules.finish_week(career)
	var ann := career.managers[0]
	var ben := career.managers[1]
	_check(ann.is_sacked and ben.is_sacked and not career.managers[2].is_sacked, "two are sacked")
	_check(ann.inbox[0].club_ids.all(func(id: int) -> bool: return id not in ben.inbox[0].club_ids),
			"and offered different clubs")
	_check(not _decide(career, 0, DecisionRules.READY, [1]), "a manager without a club isn't ready")
	var old := ann.club
	_check(_decide(career, 0, DecisionRules.ANSWER, [ann.inbox[0].id, 0]) and ann.club != old
			and not Managers.is_run_by_a_person(career, old)
			and Managers.is_run_by_a_person(career, ann.club), "one moves on")
	_check(ben.is_sacked and _decide(career, 0, DecisionRules.READY, [1]), "and is ready")
	# Two are asked by the same club, and one is quicker.
	var wanted := career.clubs.filter(func(c: ClubData) -> bool:
		return not Managers.is_run_by_a_person(career, c))[5] as ClubData
	var offers: Array[InboxMessage] = []
	for seat: int in [2, 3]:
		Managers.as_manager_of(career, career.managers[seat].club, func() -> void:
			offers.append(Inbox.ask(career, Inbox.JOB_OFFER, "", "", ["Join", "Stay"], 3)))
		offers[-1].club_ids = [wanted.id]
	_check(_decide(career, 2, DecisionRules.ANSWER, [offers[0].id, 0])
			and not _decide(career, 3, DecisionRules.ANSWER, [offers[1].id, 0])
			and career.managers[2].club == wanted, "a job goes to the first who takes it")


func _test_seasons(career: Career) -> void:
	for _season in 3:
		while not LeagueRules.is_season_over(career):
			for seat in 4:
				var m := career.managers[seat]
				for message in m.inbox:
					if Inbox.can_answer(message):
						_decide(career, seat, DecisionRules.ANSWER, [message.id, message.choices.size() - 1
								if message.kind != Inbox.SACKED else 0])
			WeekRules.finish_week(career)
			_check(career.seat == 0, "the turn is put back")
		CareerFactory.start_next_season(career)
		var clubs := {}
		for m in career.managers:
			clubs[m.club] = true
			_check(m.club.squad.size() >= TransferRules.FEWEST_PLAYERS and m.club in career.clubs, "a sound squad")
			_check(career.world == Career.COUNTY or m.inbox.any(func(x: InboxMessage) -> bool:
				return x.title == "Your squad for %d" % career.season), "each is told of their squad")
		_check(clubs.size() == 4, "nobody shares a club")
	var text := CareerStore.to_text(career)
	_check(CareerStore.to_text(CareerStore.from_text(text)) == text, "and it saves")
	print("four managers, three seasons: a save of %d KB" % (text.length() / 1024))


func _somebody_to_scout(career: Career, club: ClubData) -> PlayerData:
	for other in career.clubs:
		if other.division != club.division:
			return other.squad[3]
	return null


func _decide(career: Career, seat: int, kind: String, numbers: Array[int]) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managers[seat].club, numbers))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
