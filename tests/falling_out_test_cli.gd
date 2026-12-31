extends SceneTree
## Tests players falling out with their manager and with each other, and the computer's clubs building. Run:
##   godot --headless --path . -s tests/falling_out_test_cli.gd

var _failures := 0


func _initialize() -> void:
	_test_with_the_manager()
	_test_each_other()
	_test_leaving()
	_test_unsettled()
	_test_builders()
	for world: String in [Career.PRO, Career.COUNTY]:
		_test_seasons(world)
	print("falling out test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


func _steady(club: ClubData, besides: Array = []) -> PlayerData:
	for p in club.squad:
		if Nature.of(p) == Nature.Kind.ORDINARY and p not in besides:
			return p
	return null


func _latest(career: Career, kind: String) -> InboxMessage:
	for m in career.inbox:
		if m.kind == kind:
			return m
	return null


func _test_with_the_manager() -> void:
	for answer: int in [FallingOut.Answer.SORRY, FallingOut.Answer.GAMES, FallingOut.Answer.FIRM, FallingOut.Answer.GO]:
		var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
		var club := career.managed_club
		var p := _steady(club)
		p.weeks_out = 6
		for i in 40:
			FallingOut.upset(p, FallingOut.Cause.BENCH)
		FallingOut.after_week(career)
		_check(p.grievance > 35 and not p.is_at_odds and FallingOut.about(club, p) != "", "the bench alone only gets them fed up")
		FallingOut.upset(p, FallingOut.Cause.REFUSED)
		FallingOut.after_week(career)
		var m := _latest(career, Inbox.AT_ODDS)
		_check(p.is_at_odds and m != null and m.sender_player == p.id and m.choices.size() == m.offers.size(), "being told to earn it as well is enough")
		_check(not ContractRules.is_interested(p, club, club) and ContractRules.problem(career, p, club, 999999, career.season + 2) != "",
				"no contract while they aren't speaking")
		_check(FallingOut.weighs_on(p) > 0 and p.display_name in FallingOut.summary(club), "and it shows")
		var before := p.grievance
		_check(not Inbox.answer(career, m.id, 9) and Inbox.answer(career, m.id, m.offers.find(answer)) and not Inbox.answer(career, m.id, 0),
				"it is answered once")
		match answer:
			FallingOut.Answer.FIRM: _check(p.grievance > before, "standing by it makes it worse")
			FallingOut.Answer.GO: _check(p.is_listed and p.grievance < before, "they can go")
			FallingOut.Answer.GAMES: _check(p.promised_starts == SquadLife.PROMISE_STARTS and p.grievance < before, "a promise")
			_: _check(p.grievance < before, "sorry helps")
		var weeks := 0
		while p.is_at_odds and weeks < 40:
			FallingOut.after_week(career)
			weeks += 1
		_check(weeks > 0 and weeks <= 35 and FallingOut.weighs_on(p) == 0, "it ends (%d weeks)" % weeks)
	# What a manager does.
	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var club := career.managed_club
	var a := _steady(club)
	var b := _steady(club, [a])
	_decide(career, DecisionRules.SET_CAPTAIN, [a.id])
	_check(a.grievance == 0, "a captain is pleased")
	_decide(career, DecisionRules.SET_CAPTAIN, [b.id])
	_check(a.grievance > 0 and a.grievance_over == FallingOut.Cause.CAPTAINCY + 1, "and minds losing it")
	b.form = 80
	_decide(career, DecisionRules.TALK, [b.id, ManManagement.Talk.WARN])
	_check(b.grievance > 0, "hard words when it isn't deserved")
	_check_kind_word(career, b)
	# A promise is kept when the assistant picks the team.
	var out: PlayerData = null
	for p in club.squad.slice(SquadRules.STARTERS):
		if p.position == "FWD" and out == null:
			out = p
	SquadLife.answer_wants_games(out, true)
	SquadRules.pick_best(club)
	_check(club.squad.find(out) < SquadRules.STARTERS, "the best team keeps a promise")
	_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "it saves")


func _check_kind_word(career: Career, p: PlayerData) -> void:
	var before := p.grievance
	p.talk_rest = 0
	_decide(career, DecisionRules.TALK, [p.id, ManManagement.Talk.REASSURE])
	_check(p.grievance < before, "a kind word helps")


func _test_each_other() -> void:
	var tried := {}
	for start in 12:
		var career := CareerFactory.create("Kerry", start, Career.COUNTY)
		var club := career.managed_club
		_decide(career, DecisionRules.SET_CAPTAIN, [DressingRoom.by_standing(career, club)[0].id])
		var rng := RandomNumberGenerator.new()
		rng.seed = start
		FallingOut._start_feud(career, club, club.squad.slice(0, SquadRules.STARTERS), -1, rng)
		var m := _latest(career, Inbox.FEUD)
		var a := club.squad[DecisionRules.place_of(club, m.player_id)]
		var b := FallingOut.rival_of(club, a)
		_check(b != null and b.id == m.amount and FallingOut.rival_of(club, b) == a and FallingOut.weighs_on(a) > 0, "two who aren't speaking")
		_check(FallingOut.summary(club).count("speaking") == 1, "said once")
		var choice := start % m.choices.size()
		_check(Inbox.answer(career, m.id, choice), "answered")
		tried[m.offers[choice]] = true
		_check(m.offers[choice] == FallingOut.Answer.LEAVE or a.feud_left < 70, "stepping in helps")
		var weeks := 0
		while a.feud != 0 and weeks < 40:
			FallingOut.after_week(career)
			weeks += 1
		_check(weeks <= 12 and b.feud == 0 and a.feud_left == 0, "it blows over (%d weeks)" % weeks)
	_check(tried.size() >= 4, "every answer was tried")


func _test_leaving() -> void:
	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var club := career.managed_club
	var a := club.squad[3]
	var b := club.squad[4]
	for change in 3:
		a.feud = b.id
		b.feud = a.id
		a.feud_left = 50
		b.feud_left = 50
		a.is_at_odds = true
		a.grievance = 90
		match change:
			0:
				var other := career.clubs[0] if career.clubs[0] != club else career.clubs[1]
				TransferRules.move(career, a, club, other, 0)
				_check(a in other.squad, "sold")
				TransferRules.move(career, a, other, club, 0)
			1: SquadLife.new_season(a); SquadLife.new_season(b)
			2: JobRules.leave_club(career.managers[0])
		_check(a.feud == 0 and b.feud == 0 and not a.is_at_odds and a.grievance == 0, "a fresh start (%d)" % change)


func _test_unsettled() -> void:
	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var listed := func() -> int:
		var sum := 0
		for club in career.clubs:
			sum += club.squad.filter(func(p: PlayerData) -> bool: return p.is_listed).size()
		return sum
	var before: int = listed.call()
	FallingOut.unsettle(career)
	_check(listed.call() == before + 3 and "wants out" in career.inbox[0].title, "three who want to leave")
	_check(not career.managed_club.squad.any(func(p: PlayerData) -> bool: return p.is_listed), "and none of the manager's")


func _test_builders() -> void:
	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var other: ClubData = career.clubs.filter(func(c: ClubData) -> bool: return c != career.managed_club)[0]
	_check(ClubBuilders.about(other).length() > 20, "in words")
	other.balance = -roundi(Finance.year_of_wages(other))
	var had := other.academy + other.training_ground
	other.training_ground = 1
	ClubBuilders.cut_back(career)
	_check(other.academy + other.training_ground == had, "a club deep in debt loses something")
	var beliefs := {}
	for club in career.clubs:
		beliefs[ClubBuilders.belief(club)] = true
	_check(beliefs.size() == 3, "clubs believe in different things")


## Whole seasons: how often it all happens, that rules hold, and that the same career goes the same way.
func _test_seasons(world: String) -> void:
	const SEASONS := 4
	var career := CareerFactory.create(CareerFactory.clubs_of(world)[12].club_name, 5, world)
	career.can_be_sacked = false
	var counts := {Inbox.AT_ODDS: 0, Inbox.FEUD: 0}
	var seen := {}
	var levels := func() -> int:
		var sum := 0
		for club in career.clubs:
			sum += club.stand + club.training_ground + club.academy
		return sum
	var first: int = levels.call()
	for season in SEASONS:
		while not LeagueRules.is_season_over(career):
			SquadRules.pick_best(career.managed_club)
			WeekRules.finish_week(career)
			for m in career.inbox:
				if counts.has(m.kind) and not seen.has(m.id):
					counts[m.kind] += 1
					seen[m.id] = true
			for club in career.clubs:
				_check(club.stand <= Facilities.MOST and club.training_ground <= Facilities.MOST and club.academy <= Facilities.MOST, "no more than the most")
				if club != career.managed_club:
					_check(not club.squad.any(func(p: PlayerData) -> bool: return p.is_at_odds or p.feud != 0 or p.grievance > 0),
							"%s, nobody falls out at the computer's clubs" % world)
		_check(career.managed_club.stand == 0 and career.managed_club.training_ground == 0, "nothing is built for the manager")
		if season == 1:
			var copy := CareerStore.from_text(CareerStore.to_text(career))
			CareerFactory.start_next_season(copy)
			CareerFactory.start_next_season(career)
			for i in 8:
				WeekRules.finish_week(copy)
				WeekRules.finish_week(career)
			_check(CareerStore.to_text(copy) == CareerStore.to_text(career), "%s, a saved career goes on the same" % world)
		else:
			CareerFactory.start_next_season(career)
	var built: int = levels.call() - first
	print("%s, %d seasons: %d rows with the manager, %d between players, %d levels built by %d clubs" % [world, SEASONS,
			counts[Inbox.AT_ODDS], counts[Inbox.FEUD], built, career.clubs.size()])
	_check(counts[Inbox.AT_ODDS] <= SEASONS * 2 and counts[Inbox.FEUD] <= SEASONS * 2, "%s, not too often" % world)
	_check(built > career.clubs.size() / 3 and built < career.clubs.size() * SEASONS, "%s, clubs build, slowly" % world)


func _decide(career: Career, kind: String, numbers: Array[int]) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, numbers))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
