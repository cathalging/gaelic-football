extends SceneTree
## Checks what happens when a match ends level: extra time, penalties and replays, in each of the
## ways a match can be decided, and a county season that is full of them.
## Run: godot --headless --fixed-fps 60 --path . -s tests/level_match_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _finished := 0   # parts that ran to the end; a script error stops one without a word
var _career: Career = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_career = CareerFactory.create("Kerry", 7)
	_check_shootouts()
	_check_instant_matches()
	_check_simulated_match()
	_check_season_of_replays()
	await _check_watched_match(MatchEnding.Rule.PENALTIES)
	await _check_watched_match(MatchEnding.Rule.EXTRA_TIME)
	await _check_taking_penalties()
	_check("every part ran to the end", _finished == 4)
	print("Level match checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_shootouts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var teams: Array[Array] = [_career.clubs[0].squad.slice(0, 15), _career.clubs[1].squad.slice(0, 15)]
	var wins: Array[int] = [0, 0]
	var firsts := 0
	var sudden := 0
	for _i in 4000:
		var s := Shootout.between(teams, rng)
		var score := s.play_out(teams, rng)
		wins[int(score[1] > score[0])] += 1
		firsts += int((score[0] > score[1]) == (s.first == 0))
		sudden += int(maxi(s.taken[0], s.taken[1]) > Shootout.TAKERS)
		if score[0] == score[1] or absi(s.taken[0] - s.taken[1]) > 1 or 0 in s.takers[0]:
			_check("a shoot-out has a winner and fair turns", false)
	_check("either side can win a shoot-out %s, first kicker %d, sudden death %d" % [wins, firsts, sudden],
			wins.min() > 800 and absi(firsts - 2000) < 200)

	var s := Shootout.new()
	for goal: bool in [true, false, true, false, true]:   # 3-0 after three and two
		s.record(goal)
	_check("not over while it can be caught", not s.is_over())
	s.record(false)
	_check("over once it can't be caught", s.is_over() and s.goals == [3, 0])


func _check_instant_matches() -> void:
	var level := 0
	for i in 400:
		var home := _career.clubs[i % 32]
		var away := _career.clubs[(i * 7 + 3) % 32]
		if home == away:
			continue
		var usual := MatchSimulator.simulate(home, away, i)
		var must := MatchSimulator.simulate(home, away, i, MatchEnding.Rule.PENALTIES)
		var replayed := MatchSimulator.simulate(home, away, i, MatchEnding.Rule.EXTRA_TIME)
		if not _is_level(usual):
			if usual["home_score"] != must["home_score"] or must.has("extra_time"):
				_check("a match with a winner is left alone", false)
			continue
		level += 1
		if not must.has("extra_time") or _is_level(must) != must.has("penalties") \
				or replayed.has("penalties") or usual.has("extra_time"):
			_check("a level match goes to extra time and then penalties", false)
	_check("some of 400 matches ended level (%d)" % level, level > 5)


func _check_simulated_match() -> void:
	for ending: MatchEnding.Rule in [MatchEnding.Rule.PENALTIES, MatchEnding.Rule.EXTRA_TIME, MatchEnding.Rule.DRAW]:
		var runner := MatchRunner.new()
		runner.begin(_career.clubs[0], _career.clubs[1], 5, ending)
		var last := 0.0
		while not runner.step(4):
			var st := runner._st
			if st.match_time > MatchEnding.seconds(st.half) - 4.0:
				st.away_goals = st.home_goals
				st.away_points = st.home_points
			if st.half > 2:
				last = maxf(last, MatchEnding.minutes_before(st.half) + st.match_time / 60.0)
		var result := runner.result()
		_check("simulated match with rule %d ends as it should %s" % [ending, MatchEnding.text(result)],
				_is_level(result) and result.has("penalties") == (ending == MatchEnding.Rule.PENALTIES)
				and result.has("extra_time") == (ending != MatchEnding.Rule.DRAW)
				and (last > 79.0) == (ending != MatchEnding.Rule.DRAW))
		if ending != MatchEnding.Rule.DRAW:
			var subs: int = result["report"].events.filter(func(e: MatchEvent) -> bool:
				return e.kind == MatchEvent.Kind.SUBSTITUTION and e.team == 0 and e.minute > 60).size()
			_check("extra time has substitutions of its own (%d)" % subs, subs > 0 and subs <= 3)


## Every final is level, so there are replays of all of them.
func _check_season_of_replays() -> void:
	var weeks := 0
	while not LeagueRules.is_season_over(_career):
		if _career.current_round == ChampionshipRules.provincial_replay_week(_career):
			var text := CareerStore.to_text(_career)
			_check("saves and loads among replays", CareerStore.to_text(CareerStore.from_text(text)) == text)
			_check("the week has a name", LeagueRules.round_name(_career, _career.current_round) == "Provincial replays")
			_check("the round before keeps its own", LeagueRules.round_name(_career, _career.current_round - 1) == "Provincial finals")
			_check("no provincial champions yet", ChampionshipRules.winner(_career, "Munster") == null)
		for f in _career.fixtures:
			if f.round_number == _career.current_round and f.cup != "":
				var score := {"goals": 1, "points": 10}
				var penalties: Array[int] = []
				if not ChampionshipRules.can_be_replayed(f):
					penalties.assign([3, 4])
				f.result = MatchEnding.note({"home_score": score, "away_score": score.duplicate(),
						"report": MatchReport.new()}, 4, penalties)
				f.played = true
		WeekRules.finish_week(_career)
		weeks += 1
	_check("two weeks longer (%d)" % weeks, weeks == 20 + ClubChampionship.rounds(_career) and ChampionshipRules.replay_weeks(_career) == 2)
	var replays := _career.fixtures.filter(func(f: FixtureData) -> bool: return f.is_replay)
	_check("five replays", replays.size() == 5)
	var last_day := -1
	for week in range(1, 21):
		var fixtures := _career.fixtures.filter(func(f: FixtureData) -> bool: return f.round_number == week)
		_check("week %d comes after the one before (%s, %s)" % [week, LeagueRules.round_name(_career, week),
				Calendar.date_text(_career, fixtures[0].day)], fixtures[0].day > last_day
				and fixtures.all(func(f: FixtureData) -> bool: return f.day == fixtures[0].day))
		last_day = fixtures[0].day
	for f: FixtureData in replays:
		_check("the away side of a replay won on penalties", LeagueRules.winner(f) == f.away
				and ChampionshipRules.winner(_career, f.cup) == f.away and ChampionshipRules.loser(f) == f.home)
	for club in _career.clubs:
		if CountyBoard.reached(_career, club) == CountyBoard.Reached.WON:
			_check("the board knows the champions", ChampionshipRules.winner(_career, ChampionshipRules.ALL_IRELAND) == club)
	CareerFactory.start_next_season(_career)
	_finished += 1
	_check("and the next season starts", _career.current_round == 1 and ChampionshipRules.replay_weeks(_career) == 0)


## The last minutes of a watched match that is level each time a period ends.
func _check_watched_match(ending: MatchEnding.Rule) -> void:
	var results: Array[Dictionary] = []
	var note := func(result: Dictionary) -> void: results.append(result)
	root.get_node("MatchEngine").match_finished.connect(note)
	root.get_node("MatchEngine").watch(_career.clubs[0], _career.clubs[1], 11, 0, false, ending)
	for _i in 3:
		await process_frame
	var scene := current_scene
	scene._half = 2
	scene._match_time = 1790.0
	scene._set_speed(4)
	var seen := {}
	while not scene._full_time:
		seen[scene._half] = true
		if scene._match_time < 500.0:
			scene._match_time = 590.0   # skip most of extra time
		if scene._match_time > MatchEnding.seconds(scene._half) - 3.0:
			scene._away_goals = scene._home_goals
			scene._away_points = scene._home_points
		await physics_frame
	_check("a watched match has both periods of extra time", seen.has(3) and seen.has(4))
	_check("and ends by the rules%s" % MatchEnding.text(results[0]), results.size() == 1
			and results[0].get("extra_time", false)
			and results[0].has("penalties") == (ending == MatchEnding.Rule.PENALTIES))
	root.get_node("MatchEngine").match_finished.disconnect(note)
	scene._set_speed(1)
	_finished += 1


## A person takes the home side's penalties with the shoot button, and pass does nothing.
func _check_taking_penalties() -> void:
	# One shoot-out is few kicks, so another seed can come out unlucky. Try several before blaming a change.
	root.get_node("MatchEngine").play(_career.clubs[0], _career.clubs[1], 13, null, MatchEnding.Rule.PENALTIES)
	for _i in 3:
		await process_frame
	var scene := current_scene
	var seat: PlayerInput = scene._slots[0]
	seat.is_keyboard = false   # a controller aims where the player faces, not at the mouse
	seat.device = 0
	scene._half = 4
	scene._match_time = 599.0
	var passed := false
	var in_goal := 0
	while not scene._full_time:
		if scene._shootout == null:
			scene._home_goals = scene._away_goals
			scene._home_points = scene._away_points
		elif scene._shootout.next_team() == 0 and not scene._penalty_judged:
			var taker: AIPlayer = seat.controlled
			_steer(0.0)
			taker.facing = taker.global_position.direction_to(Vector2(PitchGeometry.HALF_LENGTH, 46.0))
			if taker.is_carrying and not taker.set_piece_locked:
				if not passed:   # a press of pass comes to nothing
					seat._pressed["pass"] = scene._penalty_time < 1.6
					passed = scene._penalty_time > 2.0
				else:
					seat._pressed["shoot"] = taker.windup_power() < 0.65
			elif scene._penalty_struck:
				seat._pressed["shoot"] = false
		elif scene._shootout.next_team() == 1 and not scene._penalty_judged:
			var keeper: AIPlayer = seat.controlled
			in_goal += int(keeper.is_keeper and keeper.keeps_line and scene._penalty_duel != null)
			var reads: bool = scene._penalty_duel.has_turned
			_steer(scene._penalty_duel.side if reads else 0.0)
			seat._pressed["tackle"] = reads
		await physics_frame
	_check("and so does the view", not scene._penalty_view.is_open and seat.head_on == null)
	# It is on its way to the celebrations already, from how play is shown.
	_check("the camera goes back afterwards", not scene._camera.is_close_up()
			and scene._camera.usual_zoom() == scene._usual_zoom)
	var against: Array = scene._shootout.kicks[1]
	_check("…and is in goal for the others (saved %d of %d)" % [against.count(false), against.size()],
			in_goal > 60 and against.count(false) * 2 > against.size())
	var shots: Array = scene._shootout.kicks[0]
	_check("a person takes the penalties (%d of %d went in)" % [shots.count(true), shots.size()],
			passed and shots.size() >= 3 and shots.count(true) > 0)
	var report: MatchReport = scene._report()
	_check("penalties are not in the scorers' numbers", report.total(0, &"goals") == 0
			and report.total(0, &"shots") < 2)
	_finished += 1


## Push the controller's stick left (-1) or right (1).
func _steer(across: float) -> void:
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = across
	Input.parse_input_event(stick)


func _is_level(result: Dictionary) -> bool:
	var home: Dictionary = result["home_score"]
	var away: Dictionary = result["away_score"]
	return home["goals"] * 3 + home["points"] == away["goals"] * 3 + away["points"]


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
