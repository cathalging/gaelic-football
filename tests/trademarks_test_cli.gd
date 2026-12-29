extends SceneTree
## Checks the trademarks of a Player Career: who can pick them, that each does what it says by enough to
## notice, and that nobody else's match changes. Prints how big each one is.
## Run: godot --headless --path . -s tests/trademarks_test_cli.gd
## Exits with code 1 if any check fails.

const DELTA := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_check_picking()
	_check_sizes()
	_check_match()
	print("trademarks test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_picking() -> void:
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0, LookData.new())
	var p := career.controlled_player
	_check("a beginner has none to pick", Trademarks.slots(p) == 0 and not _decide(career, PlayerDecisions.PICK_TRADEMARK, Trademarks.Kind.DEADEYE))
	PlayerFactory.bring_to(p, Trademarks.SLOTS_AT[0])
	WeekRules.finish_week(career)
	_check("they are told of the first", career.inbox.any(func(m: InboxMessage) -> bool: return "known for" in m.title))
	_check("and can pick one", _decide(career, PlayerDecisions.PICK_TRADEMARK, Trademarks.Kind.DEADEYE)
			and not _decide(career, PlayerDecisions.PICK_TRADEMARK, Trademarks.Kind.RADAR))
	_check("but not a goalkeeper's, or nonsense", not Trademarks.can_pick(p, Trademarks.Kind.LONG_ARMS)
			and not Trademarks.can_pick(p, 99) and not Trademarks.can_pick(p, 0))
	_check("it can be changed", _decide(career, PlayerDecisions.DROP_TRADEMARK, Trademarks.Kind.DEADEYE)
			and not _decide(career, PlayerDecisions.DROP_TRADEMARK, Trademarks.Kind.DEADEYE)
			and _decide(career, PlayerDecisions.PICK_TRADEMARK, Trademarks.Kind.RADAR))
	var told := career.inbox.filter(func(m: InboxMessage) -> bool: return "known for" in m.title).size()
	WeekRules.finish_week(career)
	_check("they are told once", career.inbox.filter(func(m: InboxMessage) -> bool: return "known for" in m.title).size() == told)
	PlayerFactory.bring_to(p, 99)
	_check("three at the most", Trademarks.slots(p) == 3)
	PlayerFactory.bring_to(p, 40)
	_check("and age doesn't take them", Trademarks.slots(p) == 1 and p.trademarks == ([Trademarks.Kind.RADAR] as Array[int]))
	var back := CareerStore.from_text(CareerStore.to_text(career))
	_check("they are saved", back.controlled_player.trademarks == p.trademarks)


## Each against the same player without it.
func _check_sizes() -> void:
	var goal := Vector2(PitchGeometry.HALF_LENGTH, 0.0)
	var from := goal - Vector2(AIPlayer.POINT_RANGE + 90.0, 60.0)
	var stray := func(p: PlayerData, bend: float) -> float:
		return ShotRules.error(goal - from, (goal - from).normalized(), 200.0, bend, Trademarks.foot(p), 0.6, false, Trademarks.far(p))
	_size("Deadeye, points of shooting", Trademarks.kicking(_with(Trademarks.Kind.DEADEYE), true), Trademarks.kicking(_with(), true), 1.2)
	_size("Radar, points of passing", Trademarks.kicking(_with(Trademarks.Kind.RADAR), false), Trademarks.kicking(_with(), false), 1.2)
	_size("Long range, stray from 90 px outside", stray.call(_with(), 0.0), stray.call(_with(Trademarks.Kind.LONG_RANGE), 0.0), 1.2)
	_size("Both feet, stray off the weak one", stray.call(_with(), -0.8), stray.call(_with(Trademarks.Kind.BOTH_FEET), -0.8), 1.3)
	var usual := _with()
	_size("Slippery, how long rings take", Referee.tackle_speed(usual, usual), Referee.tackle_speed(usual, _with(Trademarks.Kind.SLIPPERY)), 1.15)
	_size("Slippery, fouls ridden", Referee.stay_up_chance(usual, _with(Trademarks.Kind.SLIPPERY)), Referee.stay_up_chance(usual, usual), 1.15)
	_size("Ball thief, how soon a ring is full", Referee.tackle_speed(_with(Trademarks.Kind.BALL_THIEF), usual), Referee.tackle_speed(usual, usual), 1.15)
	_size("Second wind, how soon a dash is back", DashRules.refill(0.0, 1.0, Trademarks.refill(_with(Trademarks.Kind.SECOND_WIND))),
			DashRules.refill(0.0, 1.0, Trademarks.refill(usual)), 1.2)
	_size("Long arms, reach in a dive", Goalkeeping.hand_reach(50.0, 0.0) + Trademarks.reach(_with(Trademarks.Kind.LONG_ARMS)),
			Goalkeeping.hand_reach(50.0, 0.0), 1.15)
	var higher := HighBall.reach_of(1.0, Trademarks.jump(_with(Trademarks.Kind.SPRINGS))) - HighBall.reach_of(1.0, 50.0)
	print("Springs, reach in the air: +%.2f of 1" % higher)
	_check("Springs can be noticed", higher >= 0.4)
	_check("Quick eyes show a side sooner", Trademarks.tell(_with(Trademarks.Kind.QUICK_EYES)) >= 0.05)
	for position: String in SquadRules.ROLES:
		for kind in Trademarks.for_position(position):
			_check("%s is explained" % Trademarks.NAMES[kind], Trademarks.HELP[kind] != "")


## A simulated match with one is another match, and one with nobody's is the same every time.
func _check_match() -> void:
	var career := PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0, LookData.new())
	var clubs := career.clubs.slice(0, 2)
	var play := func() -> String:
		var result := MatchRunner.simulate(clubs[0], clubs[1], 7)
		return "%s %s" % [result["home_score"], result["away_score"]]
	var plain: String = play.call()
	_check("the same match without any", plain == play.call())
	for kind in [Trademarks.Kind.DEADEYE, Trademarks.Kind.SLIPPERY, Trademarks.Kind.SECOND_WIND]:
		clubs[0].squad[13].trademarks.append(kind)
	print("without: %s, with three on a forward: %s" % [plain, play.call()])


func _with(kind: Trademarks.Kind = Trademarks.Kind.NONE) -> PlayerData:
	var p := PlayerData.new()
	if kind != Trademarks.Kind.NONE:
		p.trademarks.append(kind)
	return p


func _decide(career: Career, kind: String, number: int) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, [number] as Array[int]))


func _size(what: String, better: float, worse: float, at_least: float) -> void:
	print("%s: %.2f times" % [what, better / worse])
	_check("%s can be noticed" % what, better / worse >= at_least)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		print("FAILED: %s" % what)
