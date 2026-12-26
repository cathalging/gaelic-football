extends SceneTree
## Checks the runs players make while a kickout or a free is being taken.
## Run: godot --headless --fixed-fps 60 --path . -s tests/restart_test_cli.gd
## Exits with code 1 if any check fails.

const HUMAN_TEAM := 0
const FREE_SPOTS: Array[Vector2] = [
	Vector2(-500.0, 200.0), Vector2(-100.0, -300.0), Vector2(100.0, 0.0), Vector2(450.0, 350.0),
]

var _match: Node = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_saving()
	await _start_match()
	_check_pairs()
	await _check_person_waits("a kickout", func() -> void: _match._award_kickout(HUMAN_TEAM))
	for spot in FREE_SPOTS:
		await _check_person_waits("a free at %s" % spot,
				func() -> void: _match._award_free(HUMAN_TEAM, spot))
	await _check_ai("kickouts", func() -> void: _match._award_kickout(1), 12)
	await _check_ai("frees", func() -> void:
		_match._award_free(1, FREE_SPOTS[randi() % 3] * Vector2(-1.0, 1.0)), 12)
	print("Restart checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## A team's own runs must survive a save, and be used instead of the standard ones.
func _check_saving() -> void:
	var career := Career.new()
	var club := ClubData.new()
	club.tactics = TacticsData.new()
	club.tactics.kickout_runs = [RestartRun.make(9, Vector2(500, 0), Vector2(400, 100), 1.5)]
	career.managed_club = club
	career.clubs = [club]
	career.fixtures = [FixtureData.new()]
	var loaded := CareerStore.from_text(CareerStore.to_text(career))
	var runs := loaded.managed_club.tactics.kickout_runs
	_check("a team's own runs are saved", runs.size() == 1 and runs[0].jersey == 9
			and runs[0].run_to == Vector2(400, 100) and runs[0].start == 1.5)
	var spots: Array[Vector2] = []
	spots.resize(15)
	var live := RestartRuns.begin(true, loaded.managed_club.tactics, 0, Vector2(-820, 0), spots, [1])
	_check("…and used", live.has_run(0, 9) and not live.has_run(0, 2)
			and live.target(9) == Vector2(-320, 0))


func _check_pairs() -> void:
	var same := true
	for p: AIPlayer in _match._all_players():
		if p.mark_target != null:
			same = same and RestartRuns.opposite(p.jersey) == p.mark_target.jersey \
					and RestartRuns.opposite(p.mark_target.jersey) == p.jersey
	_check("runners are followed by the players who mark them", same)


## A person takes their time: both teams keep moving, and there is usually somebody free.
func _check_person_waits(what: String, award: Callable) -> void:
	award.call()
	var taker: AIPlayer = _match._sp_taker
	var moved := {}
	var before := {}
	var open_ticks := 0
	var most_open := 0
	var crowd := 0
	const TICKS := 480
	for i in TICKS:
		for p: AIPlayer in _match._all_players():
			before[p] = p.global_position
		await physics_frame
		for p: AIPlayer in _match._all_players():
			moved[p] = moved.get(p, 0.0) + p.global_position.distance_to(before[p])
		var free := 0
		var near_goal := 0
		for mate: AIPlayer in _match._team_a:
			if mate == taker:
				continue
			var spot := taker._pass_spot(mate)
			if AIBrain.pass_target_score(spot, taker.global_position, taker._goal_centre,
					taker._attack_dir, taker._enemy_positions()) > -INF \
					and taker._nearest_enemy_to(spot) >= 80.0:
				free += 1
			if mate.global_position.distance_to(taker._goal_centre) < 230.0:
				near_goal += 1
		if i >= 60:
			open_ticks += int(free > 0)
			most_open = maxi(most_open, free)
			crowd = maxi(crowd, near_goal)
	var busy := [0, 0]
	for p: AIPlayer in moved:
		busy[p.team] += int(moved[p] > 100.0)
	print("      %s: moving %d and %d, free man %d%% of the time, up to %d at once, %d near goal" % [
			what, busy[0], busy[1], 100 * open_ticks / (TICKS - 60), most_open, crowd])
	_check("%s: both teams move" % what, busy[0] >= 6 and busy[1] >= 5)
	_check("%s: a person sees options" % what, open_ticks > (TICKS - 60) / 2 and most_open >= 2)
	_check("%s: forwards don't crowd the goal" % what, crowd <= 2)
	_check("%s: the ball stays with the taker" % what, taker.is_carrying)


## AI takers find a runner, and usually keep the ball.
func _check_ai(what: String, award: Callable, count: int) -> void:
	var kept := 0
	var to_runner := 0
	var slowest := 0.0
	var who := {}   # jerseys kicked to, 0 for a long one to nobody
	seed(7)
	for i in count:
		award.call()
		var ticks := 0
		while _match._play_state == 1 and ticks < 600:   # Play.SET_PIECE
			await physics_frame
			ticks += 1
		slowest = maxf(slowest, ticks / 60.0)
		var receiver: AIPlayer = _match._ball.intended_receiver
		if receiver != null and _match._restart_runs != null \
				and _match._restart_runs.has_run(receiver.team, receiver.jersey):
			to_runner += 1
		ticks = 0
		while _match._ball.carrier == null and _match._play_state == 0 and ticks < 300:
			await physics_frame
			ticks += 1
		var got: AIPlayer = _match._ball.carrier
		kept += int(got != null and got.team == 1)
		who[receiver.jersey if receiver != null else 0] = true
	print("      AI %s: %d of %d to a runner, %d kept, longest wait %.1f s, to %s" % [
			what, to_runner, count, kept, slowest, who.keys()])
	_check("AI %s vary" % what, who.size() >= 3)
	_check("AI %s often go to runners" % what, to_runner >= count / 3)
	_check("AI %s are often kept" % what, kept >= count / 3)
	_check("AI %s don't take for ever" % what, slowest < 4.5)


func _start_match() -> void:
	var config := MatchConfig.new()
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = false
	slot.team = HUMAN_TEAM
	config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	for i in 3:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
