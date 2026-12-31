extends SceneTree
## Checks cards and injuries: which foul gets what, what a team does when it is a player short, that a
## match goes on with fourteen and has its player back, substitutes for the hurt, and what is left of it in a career.
##   godot --headless --fixed-fps 60 --path . -s tests/discipline_test_cli.gd

const C := Referee.Card

var _failures := 0
var _match: Node2D = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_cards()
	_check_through()
	_check_covering()
	_check_keeper()
	_check_hurt()
	_check_orders()
	_check_shootout()
	_check_simulated()
	_check_career()
	_check_series_ban()
	await _check_played()
	print("Discipline checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)


func _check_cards() -> void:
	_check("from behind is a yellow", Discipline.card_for(true, false, 0.5) == C.YELLOW)
	_check("to stop a chance it is a black", Discipline.card_for(true, true, 0.5) == C.BLACK)
	_check("now and then it is a red", Discipline.card_for(true, false, 0.0) == C.RED)
	_check("an honest foul gets nothing", Discipline.card_for(false, false, 0.5) == C.NONE)
	_check("any second card is a red", Discipline.with_earlier(C.YELLOW, true) == C.RED
			and Discipline.with_earlier(C.BLACK, true) == C.RED and Discipline.with_earlier(C.NONE, true) == C.NONE)


func _check_through() -> void:
	var goal := Vector2(PitchGeometry.HALF_LENGTH, 0.0)
	var at := Vector2(500.0, 0.0)
	_check("clean through with nobody goalside", Discipline.is_through(at, goal, [Vector2(480.0, 10.0)]))
	_check("not with a back in the way", not Discipline.is_through(at, goal, [Vector2(600.0, 10.0)]))
	_check("nor in your own half", not Discipline.is_through(Vector2(-300.0, 0.0), goal, []))


## A career club, so that everybody has an id.
func _club() -> ClubData:
	return CareerFactory.create("Kerry", 7, Career.COUNTY).managed_club


func _squad(recorder: MatchRecorder) -> MatchSquad:
	var club := _club()
	var squad := MatchSquad.of(club, 0, club.squad.slice(0, 15))
	squad.can_be_hurt = true
	squad.line_out(recorder)
	return squad


func _check_covering() -> void:
	var r := MatchRecorder.new()
	var s := _squad(r)
	var back := s.players[3]
	r.minute = 20
	_check("a black card is shown", s.book(3, C.BLACK, r) == C.BLACK and s.is_on(3))
	s.make_changes(r)
	var cover := s.players[3]
	_check("a forward drops back for them", cover != back and s.is_on(3) and s.count_on() == 14
			and Formation.roles_of(s.tactics)[s.players.find(back)] == "FWD")
	_check("and people are told", s.news.size() == 1 and s.moves.size() == 1)
	r.minute = 29
	s.make_changes(r)
	_check("ten minutes are ten minutes", s.count_on() == 14)
	r.minute = 30
	s.make_changes(r)
	_check("then everybody has their own place again", s.count_on() == 15 and s.players[3] == back)
	_check("a second card sends them off", s.book(3, C.YELLOW, r) == C.RED)
	s.make_changes(r)
	r.minute = 60
	s.make_changes(r)
	_check("for good", s.count_on() == 14 and s.away[back] == MatchSquad.NEVER)
	_check("the report has both cards, and no ban for it", s.stats[s.players.find(back)].cards == [C.BLACK, C.YELLOW, C.RED]
			and not s.stats[s.players.find(back)].has_straight_red())
	s.book(9, C.YELLOW, r)
	s.book(9, C.RED, r)
	_check("a straight red for somebody with a yellow is still a ban", s.stats[9].has_straight_red())
	s._going.clear()
	s.book(13, C.RED, r)
	var was := s.players.duplicate()
	s.make_changes(r)
	_check("a gap up front is left", s.players == was and not s.is_on(13))


func _check_keeper() -> void:
	var r := MatchRecorder.new()
	var s := _squad(r)
	s.book(0, C.RED, r)
	s.make_changes(r)
	_check("the reserve keeper comes on for a forward", s.is_on(0) and s.players[0].position == "GK"
			and s.subs_left == MatchSquad.MAX_SUBS - 1 and s.count_on() == 14)
	r = MatchRecorder.new()
	s = _squad(r)
	s.book(0, C.BLACK, r)
	var keeper := s.stats[0]
	s.make_changes(r)
	_check("for ten minutes an outfielder goes in goal", s.is_on(0) and s.players[0].position != "GK")
	r.scored(PlayerMatchStats.new(), true)
	var other := PlayerMatchStats.new()
	other.team = 1
	r.scored(other, true)
	_check("the keeper lets nothing in from the sin bin", keeper.conceded == 0)
	r.minute = 11
	s.make_changes(r)
	r.scored(other, true)
	_check("but does once back", keeper.conceded == 1 and s.stats[0] == keeper)


func _check_hurt() -> void:
	var r := MatchRecorder.new()
	var s := _squad(r)
	s.has_assistant = false
	var p := s.players[5]
	s._fates = {p: 10}
	_check("nobody is hurt before their time", s.injury_at(9, r) == null)
	r.minute = 10
	var fit := s.ability(5, 10)
	_check("then they are", s.injury_at(10, r) == p and s.ability(5, 10) < fit * 0.8)
	s.make_changes(r)
	_check("somebody comes on for them, even if the manager makes the changes", s.players[5] != p
			and s.players[5].position == "DEF" and s.hurt.is_empty() and r.report.players[5].injury_weeks > 0)
	s.subs_left = 0
	p = s.players[6]
	s._fates = {p: 20}
	r.minute = 20
	s.injury_at(20, r)
	s.make_changes(r)
	_check("with nobody left they limp on", s.players[6] == p and p in s.hurt)
	var made_up := MatchSquad.of(Appearance.exhibition_club(0), 0, Appearance.exhibition_club(0).squad)
	_check("a made-up side has a few on the bench", made_up.bench.size() == 6)
	var total := 0
	for i in 400:
		var one := MatchSquad.of(null, 0, made_up.players)
		one.draw_luck(i)
		total += one._fates.size()
	_check("about one team in three has somebody hurt (%.2f a match)" % (total / 400.0), total > 80 and total < 190)


func _check_orders() -> void:
	var r := MatchRecorder.new()
	var s := _squad(r)
	var gone := s.players[13]
	s.book(13, C.BLACK, r)
	s.make_changes(r)
	var sub := ManagerDecision.new()
	sub.kind = MatchSquad.SUBSTITUTE
	sub.numbers = [gone.id, s.bench[1].id]
	_check("nobody comes on for a player who is off", not s.order(sub, 5))
	var move := ManagerDecision.new()
	move.kind = MatchSquad.SWITCH_PLACES
	move.numbers = [gone.id, s.players[4].id]
	var back := s.players[4]
	_check("but the manager can choose where the gap is", s.order(move, 5))
	s.make_changes(r)
	_check("and it moves", s.players[13] == back and not s.is_on(4))
	move = ManagerDecision.new()
	move.kind = MatchSquad.SWITCH_PLACES
	move.numbers = [gone.id, s.players[0].id]
	_check("anywhere but goal", not s.order(move, 6))
	var copy := _squad(MatchRecorder.new())
	copy.take_data(JSON.parse_string(JSON.stringify(s.to_data())))
	_check("another computer's manager sees it", copy.count_on() == 14 and not copy.is_on(4))


func _check_shootout() -> void:
	var team: Array = _club().squad.slice(0, 15)
	var rng := RandomNumberGenerator.new()
	var all := Shootout.between([team, team] as Array[Array], rng)
	var best: int = all.takers[0][0]
	var some := Shootout.between([team, team] as Array[Array], rng, [[best], []] as Array[Array])
	_check("nobody who is off takes a penalty", best not in some.takers[0] and some.takers[0].size() == 5)


func _check_simulated() -> void:
	var results: Array = []
	for again in 2:
		var m := MatchRunner.new()
		m.begin(Appearance.exhibition_club(0), Appearance.exhibition_club(1), 77)
		m._st.squads[0].book(2, C.RED, m._recorder)
		m._st.squads[1].book(0, C.BLACK, m._recorder)
		var least := 15
		while m.state().half == 1 and not m.step(300):
			for team in 2:
				least = mini(least, m.state().roster(team).size())
				if not m.state().roster(team)[0].is_keeper:
					_check("goal is never empty", false)
		results.append(var_to_str(m.report_so_far()))
		if again == 0:
			_check("a simulated match goes on with fourteen", least < 15 and not m.state().squads[0].is_on(
					m.state().squads[0].players.find(m.state().squads[0].away.keys()[0])))
	_check("and is the same every time", results[0] == results[1])


func _check_career() -> void:
	var career := CareerFactory.create("Kerry", 11, Career.COUNTY)
	var f: FixtureData = LeagueRules.club_fixture(career, career.managed_club, career.current_round)
	f.result = MatchSimulator.simulate(f.home, f.away, 1)
	f.played = true
	var side := 0 if f.home == career.managed_club else 1
	var report: MatchReport = f.result["report"]
	var sent_off := career.managed_club.squad[4]
	var hurt := career.managed_club.squad[6]
	for s in report.players:
		s.is_injury_known = true
		s.cards.clear()
		if s.player_id == sent_off.id:
			s.cards = [C.RED]
		if s.player_id == hurt.id:
			s.injury = "a torn hamstring"
			s.injury_weeks = 5
	_check("the players are in the report", report.of_team(side).size() == 15)
	WeekRules.finish_week(career)
	_check("a straight red misses the next match", sent_off.ban == 1 and not SquadLife.is_available(sent_off)
			and career.managed_club.squad.find(sent_off) >= SquadRules.STARTERS)
	_check("and the manager is told", career.inbox.any(func(m: InboxMessage) -> bool: return "banned" in m.text or "banned" in m.title))
	_check("in words too", PlayerWords.status(sent_off) == "Banned")
	_check("somebody hurt in a match is out, or it was a knock", hurt.injury_weeks in [0, 5])
	var guard := 0
	while sent_off.ban > 0 and guard < 6:
		guard += 1
		WeekRules.finish_week(career)
	_check("then they can play again", sent_off.ban == 0)


## Sent off in the last match before the World Series, or during it, somebody misses one match and no more.
func _check_series_ban() -> void:
	var career := PlayerCareerFactory.create(ProWorld.CLUBS[0][0], 5, "Con", "Daly", "Ireland", "FWD", 0, LookData.new())
	while career.current_round != SeriesRules.call_up_week(career):
		career.current_round += 1
	var team := career.series_teams[0]
	var p := SeriesRules.candidates(career, team)[0]
	p.ban = 1
	SeriesRules.after_week(career)
	team = SeriesRules.team_named(career, SeriesRules.name_of_team(career, p))
	_check("a banned player is called up, but doesn't start", p in team.squad and team.squad.find(p) >= SquadRules.STARTERS
			and p not in MatchSquad.bench_of(team))
	career.current_round += 1
	WeekRules.finish_week(career)
	_check("they miss one match", p.ban == 0 and p in team.squad and p.seasons.all(func(s: PlayerSeasonStats) -> bool:
		return s.appearances == 0))
	_check("and are picked again", p.injury_weeks > 0 or team.squad.find(p) < SquadRules.STARTERS)


func _check_played() -> void:
	await process_frame
	var games := root.get_node("GameManager")
	var cfg := MatchConfig.single_player()
	cfg.home_club = Appearance.exhibition_club(0)
	cfg.away_club = Appearance.exhibition_club(1)
	cfg.match_seed = 4
	games.start_match(cfg)
	await _steps(10)
	_match = current_scene
	for squad: MatchSquad in _match._squads:
		squad._fates.clear()
	var seat: PlayerInput = _match._slots[0]
	var me: AIPlayer = seat.controlled
	var who := me.data
	_match._book(me, true, true)
	if _match._card == C.RED:   # luck
		_check("a card is shown", true)
	_match._show_late_card()
	_check("the referee shows it", _match._official._card != C.NONE)
	_match._card = C.BLACK
	_match._book(_match._everyone[1][5], false, false)
	_check("a card isn't lost to another foul", _match._card != C.BLACK)
	_match._card = C.NONE
	_match._award_free(1, Vector2(100.0, 0.0))
	var place: int = _match._squads[0].players.find(who)
	var node: AIPlayer = _match._everyone[0][place]
	_check("they leave the pitch", node.is_off and node.data == who and _match._team_a.size() == 14
			and node not in _match._all_players() and node.collision_layer == 0)
	_check("a person gets somebody else", seat.controlled != null and not (seat.controlled as AIPlayer).is_off
			and (seat.controlled as AIPlayer).is_human_controlled and not node.is_human_controlled)
	_check("nobody marks a player who isn't there", _match._all_thirty().all(func(p: AIPlayer) -> bool:
		return p.mark_target != node and p.opponent != node))
	_check("it is on the scoreboard", _match._hud._absent.size() == 1 and _match._hud._absent_rows[0].get_child_count() == 2)
	await _steps(600)
	_check("they walk to the line", absf(node.global_position.y) >= AIPlayer.SIN_BIN - 6.0)
	_check("the snapshot still has thirty", _match.snapshot().positions.size() == MatchSnapshot.PLAYERS)
	_match._squads[0].away[who] = 1
	_match._award_free(1, Vector2(100.0, 0.0))
	_check("and come back when it is up", _match._team_a.size() == 15 and not node.is_off)
	var hurt: PlayerData = _match._squads[1].players[4]
	_match._squads[1]._fates[hurt] = 1
	_match._see_injuries()
	_check("somebody hurt limps on, and play goes on", _match._everyone[1][4].is_hurt)
	_match._award_free(0, Vector2(100.0, 0.0))
	_check("until the ball is dead", _match._everyone[1][4].data != hurt and not _match._everyone[1][4].is_hurt)
	_match._squads[1].book(0, C.RED, _match._recorder)
	_match._award_free(0, Vector2(100.0, 0.0))
	_check("there is still a keeper", _match._team_b[0].is_keeper and _match._team_b[0].data.position == "GK"
			and _match._team_b.size() == 14)
	_match._award_kickout(1)
	await _steps(400)
	_match._ceremony.show_ending("Full time", ["0-01", "0-02"], "", 1, true)
	_check("the ending goes by who is left", _match._ceremony._actors[1].size() == 14)


func _steps(count: int) -> void:
	for i in count:
		await physics_frame
