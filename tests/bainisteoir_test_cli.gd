extends SceneTree
## Tests what a manager is and does off the pitch: who they are, the press, their mail, talks with players and
## the backroom team. Run:
##   godot --headless --path . -s tests/bainisteoir_test_cli.gd

var _failures := 0


func _initialize() -> void:
	_test_bainisteoir()
	_test_press()
	_test_mail()
	_test_man_management()
	_test_backroom()
	_test_dressing_room()
	_test_history()
	_test_building()
	_test_delegation()
	_test_derbies()
	_test_preview()
	print("bainisteoir test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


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


## Interviews: booking, answering, promising a win, and every question in the list making sense.
## Talks with players and the team, and training on their own.
func _test_man_management() -> void:
	var career := CareerFactory.create("Leitrim", 8, Career.COUNTY)
	var club := career.managed_club
	var p := club.squad[4]
	_check(is_equal_approx(SquadLife.match_factor(p), 1.0), "an ordinary player plays to their ability")
	p.form = 20
	p.condition = 60
	p.lift = 2
	var sum := 1.0
	for part in SquadLife.match_reasons(p):
		sum += part
	_check(is_equal_approx(SquadLife.match_factor(p), sum), "the reasons add up")
	var expected: Dictionary = ManManagement.reaction(career, p, ManManagement.Talk.WARN)[0]
	_check(_decide(career, DecisionRules.TALK, [p.id, ManManagement.Talk.WARN])
			and p.form == 20 + expected[MailEvents.Effect.PLAYER_FORM], "a hard word wakes up a player in poor form")
	_check(not _decide(career, DecisionRules.TALK, [p.id, 0]) and not _decide(career, DecisionRules.TALK, [club.squad[5].id, 9])
			and not _decide(career, DecisionRules.TALK, [career.clubs[0 if career.clubs[0] != club else 1].squad[0].id, 0]), "but not twice, and only your own")
	_check(_decide(career, DecisionRules.OWN_TRAINING, [p.id, 3]) and p.own_training == 3
			and not _decide(career, DecisionRules.OWN_TRAINING, [p.id, 6]), "their own training")
	var lift: int = ManManagement.team_reaction(career, 1)[0]
	_check(_decide(career, DecisionRules.TEAM_TALK, [1]) and p.lift == lift
			and not _decide(career, DecisionRules.TEAM_TALK, [2]), "one team talk a match")
	WeekRules.finish_week(career)
	_check(p.lift == 0 and p.talk_rest == ManManagement.REST - 1 and ManManagement.can_talk_to_team(career), "a new week")
	# Working on shooting for a season should show against everything else.
	var gained := [0, 0]
	for own in 2:
		var other := CareerFactory.create("Leitrim", 8, Career.COUNTY)
		for q in other.managed_club.squad:
			q.own_training = 3 * own
			q.potential = 90
			q.shooting = 30
		while not LeagueRules.is_season_over(other):
			WeekRules.finish_week(other)
		for q in other.managed_club.squad:
			gained[own] += q.shooting - 30
	_check(gained[1] > gained[0] * 1.5, "own training works (%s)" % [gained])


## Hiring help: what it costs, what it does, and that none changes nothing.
func _test_backroom() -> void:
	var county := CareerFactory.create("Leitrim", 8, Career.COUNTY)
	var club := county.managed_club
	var plain := PlayerData.new()
	_check(Backroom.training_rate(club, plain) == 1.0 and Backroom.injury_rate(club) == 1.0
			and Backroom.extra_recovery(club) == 0.0 and Backroom.extra_morale(club) == 0
			and Backroom.scouts(club) == Scouting.SCOUTS, "nobody changes nothing")
	_check(not _decide(county, DecisionRules.HIRE, [Backroom.SCOUT, 1]) and not _decide(county, DecisionRules.HIRE, [0, 2])
			and not _decide(county, DecisionRules.HIRE, [9, 1]) and not _decide(county, DecisionRules.HIRE, [0, -1]), "bad hires are refused")
	var hired := 0
	while _decide(county, DecisionRules.HIRE, [hired % 4, hired / 4 + 1]):
		hired += 1
	_check(hired == Backroom.levels_allowed(club) and hired >= 2, "a county pays for so much (%d)" % hired)
	_check(_decide(county, DecisionRules.HIRE, [0, Backroom.level(club, 0) - 1]), "and can change its mind")

	var pro := CareerFactory.create("Glenvarra", 8, Career.PRO)
	club = pro.managed_club
	for level in range(1, 3):
		_check(_decide(pro, DecisionRules.HIRE, [Backroom.SCOUT, level]), "a club hires scouts")
	_check(Backroom.scouts(club) == Scouting.SCOUTS + 2 and Backroom.weekly_cost(club) > 0, "for money")
	var upkeep := club.accounts.upkeep
	WeekRules.finish_week(pro)
	var other := CareerFactory.create("Glenvarra", 8, Career.PRO)
	WeekRules.finish_week(other)
	_check(club.accounts.upkeep - upkeep == other.managed_club.accounts.upkeep + Backroom.weekly_cost(club), "paid every week")
	_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(pro))) == CareerStore.to_text(pro), "it saves")



## What players are like, the captain, and learning from each other.
func _test_dressing_room() -> void:
	var kinds := {}
	var pace := 0.0
	var career := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var everybody := 0
	for club in career.clubs:
		for p in club.squad:
			kinds[Nature.of(p)] = kinds.get(Nature.of(p), 0) + 1
			pace += Nature.training_rate(p)
			everybody += 1
	_check(kinds.size() == Nature.KINDS.size() and absf(pace / everybody - 1.0) < 0.005, "every character is there, and they come out level")

	var club := career.managed_club
	var usual := SquadLife.morale_settles(career, club)
	var order := DressingRoom.by_standing(career, club)
	var starters := order.filter(func(p: PlayerData) -> bool: return club.squad.find(p) < SquadRules.STARTERS)
	var best: PlayerData = starters[0]
	var worst: PlayerData = starters[-1]
	_check(DressingRoom.captain(club) == null and DressingRoom.blow(career, club) == 1.0, "nobody is captain at first")
	_check(not _decide(career, DecisionRules.SET_CAPTAIN, [999999]) and not _decide(career, DecisionRules.SET_CAPTAIN, [0]), "a captain is at the club")
	best.morale = 50
	_check(_decide(career, DecisionRules.SET_CAPTAIN, [best.id]) and best.morale == 50 + DressingRoom.NEW_CAPTAIN, "a captain is proud")
	_check(DressingRoom.suits(career, club, best) == DressingRoom.Suits.PERFECTLY
			and SquadLife.morale_settles(career, club) == usual + 4 and DressingRoom.blow(career, club) < 0.5, "a good captain helps")
	_check(_decide(career, DecisionRules.SET_CAPTAIN, [worst.id]) and best.morale < 50, "losing it hurts")
	_check(DressingRoom.suits(career, club, worst) != DressingRoom.Suits.PERFECTLY
			and SquadLife.morale_settles(career, club) < usual + 4, "not everybody is cut out for it")
	var place := club.squad.find(worst)
	_decide(career, DecisionRules.SWAP_PLAYERS, [worst.id, club.squad[20].id])
	_check(club.squad.find(worst) == place or SquadLife.morale_settles(career, club) == usual, "a captain has to play")

	var pairs := 0
	for pupil in club.squad.duplicate():
		var teachers := DressingRoom.teachers_for(club, pupil)
		if pupil.age > DressingRoom.PUPIL_AGE:
			_check(teachers.is_empty() and not _decide(career, DecisionRules.SET_TEACHER, [pupil.id, best.id]), "only the young learn")
		elif not teachers.is_empty():
			var worked := _decide(career, DecisionRules.SET_TEACHER, [pupil.id, teachers[0].id])
			_check(worked == (pairs < DressingRoom.MOST_PAIRS), "so many pairs and no more")
			pairs += int(worked)
			if worked:
				_check(DressingRoom.learning_rate(teachers[0], DressingRoom.lesson(teachers[0])) >= 1.5, "a lesson")
	_check(pairs > 0 and DressingRoom.pupils(club).size() == pairs, "some of them learn (%d)" % pairs)
	var pupil := DressingRoom.pupils(club)[0]
	var teacher := DressingRoom.teacher_of(club, pupil)
	PlayerFactory.bring_to(pupil, SquadRules.natural_rating(teacher) + 3)
	_check(teacher in DressingRoom.teachers_for(club, pupil), "a pupil who is now better is still seen to have a teacher")
	_check(_decide(career, DecisionRules.SET_TEACHER, [pupil.id, 0]) and DressingRoom.teacher_of(club, pupil) == null, "and stop")
	for each in club.squad:
		for talk: int in ManManagement.Talk.values():
			for form: int in [20, 50, 80]:
				each.form = form
				var result := ManManagement.reaction(career, each, talk)
				_check(result[0].has(MailEvents.Effect.PLAYER) and result[1] != "", "%s answers" % each.display_name)
	_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "it all saves")
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	CareerFactory.start_next_season(career)
	_check(DressingRoom.by_standing(career, club).size() == club.squad.size(), "and goes on next season")


## Seasons, awards and records, in both worlds.
func _test_history() -> void:
	for world: String in [Career.PRO, Career.COUNTY]:
		var career := CareerFactory.create(CareerFactory.clubs_of(world)[3].club_name, 5, world)
		var manager := career.managers[0]
		var name := career.managed_club.club_name
		_check(CareerHistory.this_season(career).won == 0 and CareerHistory.servants(career).is_empty(), "nothing yet")
		for season in 2:
			var weeks := 0
			while not LeagueRules.is_season_over(career):
				var week := career.current_round
				WeekRules.finish_week(career)
				var team := career.awards.filter(func(a: AwardRecord) -> bool:
					return a.kind == AwardRecord.Kind.WEEK and a.week == week and a.season == career.season)
				weeks += int(not team.is_empty())
				_check(team.size() in [0, SquadRules.STARTERS], "%s, a whole team of the week" % world)
			var month := career.awards.filter(func(a: AwardRecord) -> bool:
				return a.kind == AwardRecord.Kind.MONTH and a.season == career.season)
			_check(weeks >= LeagueRules.league_rounds(career) and month.size() == LeagueRules.league_rounds(career) / SeasonAwards.MONTH,
					"%s, honours all season (%d, %d)" % [world, weeks, month.size()])
			var best := career.awards.filter(func(a: AwardRecord) -> bool:
				return a.kind == AwardRecord.Kind.TEAM and a.season == career.season)
			_check(best.size() == SquadRules.STARTERS and career.awards.any(func(a: AwardRecord) -> bool:
				return a.kind == AwardRecord.Kind.AWARD and a.season == career.season), "%s, a team of the season" % world)
			var now := CareerHistory.this_season(career)
			CareerFactory.start_next_season(career)
			_check(manager.seasons.size() == season + 1 and manager.seasons[season].won == now.won
					and manager.seasons[season].club_name == name and now.won + now.drawn + now.lost > 0
					and now.best_player != "" and now.top_scorer != "", "%s, the season is remembered" % world)
		_check(manager.records.size() == CareerHistory.RECORDS.size()
				and manager.records.all(func(m: MatchMemory) -> bool: return m.score != ""), "%s, matches to remember" % world)
		_check(CareerHistory.servants(career).any(func(s: Servant) -> bool: return s.appearances > 15), "%s, long service" % world)
		_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "%s, it all saves" % world)


## What can be built and asked for, and that it does what it says.
func _test_building() -> void:
	var pro := CareerFactory.create("Glenvarra", 21, Career.PRO)
	var club := pro.managed_club
	var gate := LeagueRules.club_fixtures(pro, club).filter(func(f: FixtureData) -> bool: return f.home == club)[0] as FixtureData
	var takings := Finance.gate_for(pro, gate)
	club.balance = 0
	_check(not _decide(pro, DecisionRules.BUILD, [0]) and club.building_weeks == 0, "building takes money")
	club.balance = Finance.year_of_wages(club) as int
	var price := Facilities.cost(club, Facilities.Work.STAND)
	var before := club.balance
	_check(_decide(pro, DecisionRules.BUILD, [Facilities.Work.STAND]) and club.balance == before - price
			and club.accounts.building == price, "a stand is paid for")
	_check(not _decide(pro, DecisionRules.BUILD, [Facilities.Work.ACADEMY]) and not _decide(pro, DecisionRules.BUILD, [7]), "one at a time")
	for i in Facilities.WORKS[Facilities.Work.STAND][2]:
		_check(club.stand == 0, "it takes weeks")
		Facilities.after_weeks(pro)
	club.board_confidence = Finance.START_CONFIDENCE
	_check(club.stand == 1 and absf(float(Finance.gate_for(pro, gate)) / takings - 1.1) < 0.01, "and brings in more")
	var usual := SquadLife.training_effects(club, pro.managers[0], 1)
	club.training_ground = 5
	var better := SquadLife.training_effects(club, pro.managers[0], 1)
	_check(better.x > usual.x + 15 and better.y < usual.y - 10, "a training ground helps (%s, %s)" % [usual, better])

	for world: String in [Career.PRO, Career.COUNTY]:
		var career := pro if world == Career.PRO else CareerFactory.create("Galway", 8, Career.COUNTY)
		club = career.managed_club
		for favour: int in BoardFavours.Favour.values():
			club.board_confidence = 30
			_check(not _decide(career, DecisionRules.ASK_BOARD, [favour]), "an unhappy board says no")
			club.board_confidence = 80
			var budget := club.transfer_budget
			var levels := Backroom.levels_allowed(club)
			var wage_budget := club.wage_budget
			var aim := club.aim_position
			_check(BoardFavours.about(club, favour) != "", "it says what it does")
			var is_there := favour in BoardFavours.favours_at(club)
			_check(_decide(career, DecisionRules.ASK_BOARD, [favour]) == is_there, "%s, favour %d" % [world, favour])
			if not is_there:
				continue
			_check(club.board_confidence == 80 - BoardFavours.FAVOURS[favour][3], "it costs")
			match favour:
				BoardFavours.Favour.FUNDS: _check(club.transfer_budget > budget and club.accounts.owners > 0, "money")
				BoardFavours.Favour.WAGES: _check(club.wage_budget > wage_budget, "wages")
				BoardFavours.Favour.HELPER: _check(Backroom.levels_allowed(club) >= levels, "a helper")
				BoardFavours.Favour.PATIENCE: _check(club.aim_position >= aim, "patience")
			club.board_confidence = 80
			_check(not _decide(career, DecisionRules.ASK_BOARD, [favour]), "once a season")
		_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "%s, it saves" % world)
		if world == Career.COUNTY:
			_check(_decide(career, DecisionRules.BUILD, [Facilities.Work.TRAINING_GROUND]) and club.board_confidence == 65
					and not _decide(career, DecisionRules.BUILD, [Facilities.Work.STAND]), "a county builds for goodwill")
			Facilities.after_weeks(career, 30)
			_check(club.training_ground == 1 and club.building_weeks == 0, "and it is finished by next season")


## Jobs left to the assistant are done every week, and can be taken back.
func _test_delegation() -> void:
	for world: String in [Career.PRO, Career.COUNTY]:
		var career := CareerFactory.create(CareerFactory.clubs_of(world)[3].club_name, 5, world)
		var manager := career.managers[0]
		for task: int in Delegation.Task.values():
			_check(_decide(career, DecisionRules.LEAVE_TO_ASSISTANT, [task, 1])
					and not _decide(career, DecisionRules.LEAVE_TO_ASSISTANT, [task, 1]), "handed over once")
		_check(not _decide(career, DecisionRules.LEAVE_TO_ASSISTANT, [9, 1]), "only what there is")
		for i in 12:
			var plays := ManManagement.rival_of(career) != null
			# The talk comes after the team is picked, and can put two who are as good as level the other way round.
			_check(SquadRules.best_change(career.managed_club) == 0, "%s, the best team is picked" % world)
			_check(manager.interview == null and manager.press >= 50, "%s, no interviews, and no harm" % world)
			_check(manager.team_talk_did == int(plays) and not ManManagement.can_talk_to_team(career), "%s, the talk is given" % world)
			_check(not career.inbox.any(func(m: InboxMessage) -> bool:
				return m.kind == Inbox.OFFICE and Inbox.can_answer(m)), "%s, no everyday mail" % world)
			WeekRules.finish_week(career)
		_check(_decide(career, DecisionRules.LEAVE_TO_ASSISTANT, [Delegation.Task.TEAM_TALK, 0]), "taken back")
		WeekRules.finish_week(career)
		_check(manager.team_talk == -1, "%s, and then it is the manager's again" % world)
		_check(CareerStore.to_text(CareerStore.from_text(CareerStore.to_text(career))) == CareerStore.to_text(career), "it saves")


## Rivals are rivals of each other, and a derby counts for more.
func _test_derbies() -> void:
	for world: String in [Career.PRO, Career.COUNTY]:
		var career := CareerFactory.create("Kerry" if world == Career.COUNTY else "Dunlarkin", 5, world)
		var without := 0
		for club in career.clubs:
			var found := career.clubs.filter(func(other: ClubData) -> bool: return Derbies.are_rivals(club, other))
			_check(found.size() == Derbies.rivals_of(club).size() and found.all(func(other: ClubData) -> bool:
				return Derbies.are_rivals(other, club)), "%s's rivals are real" % club.club_name)
			without += int(found.is_empty())
			for p in club.squad.slice(0, 3):
				_check(PlayerWords.place_in_squad(career, p, club) != "", "a place in the squad")
		_check(without <= 1, "nearly everybody has one (%d)" % without)
		while not LeagueRules.is_season_over(career):
			WeekRules.finish_week(career)
		var played := career.fixtures.filter(func(f: FixtureData) -> bool:
			return f.played and career.managed_club in [f.home, f.away] and Derbies.are_rivals(f.home, f.away))
		var derbies := played.size()
		var record := career.managers[0].derbies
		_check((record.is_empty() and derbies == 0) or record[0] + record[1] + record[2] == derbies, "%s, %d derbies" % [world, derbies])
		_check(world == Career.COUNTY or played.filter(func(f: FixtureData) -> bool:
			return f.division > 0).size() == 2, "two a season in the league, and any more are in the cup")


## The paper names every team once, tells the manager, and is remembered with the season.
func _test_preview() -> void:
	var career := CareerFactory.create("Dunlarkin", 5, Career.PRO)
	JobRules.first_day(career)
	var order := SeasonPreview.predicted(career, career.managed_club.division)
	_check(order.size() == LeagueRules.clubs_in(career, 1).size(), "every team is in the preview")
	_check(career.managers[0].tipped == order.find(career.managed_club) + 1 and career.managers[0].tipped > 0, "a place is tipped")
	_check(career.inbox.any(func(m: InboxMessage) -> bool: return m.sender_job == People.PAPER), "the preview arrives")
	var tipped := career.managers[0].tipped
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	CareerFactory.start_next_season(career)
	_check(career.managers[0].seasons[0].tipped == tipped, "the tip is kept with the season")
	_check(career.inbox.filter(func(m: InboxMessage) -> bool:
		return m.title.begins_with("We tip") and m.season == career.season).size() == 1, "one preview for the new season")


func _decide(career: Career, kind: String, numbers: Array[int]) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, numbers))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAILED: ", what)
