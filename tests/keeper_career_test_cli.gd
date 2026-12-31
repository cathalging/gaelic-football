extends "res://tests/own_player_test_cli.gd"
## Checks a Player Career as a goalkeeper: the screens, kickouts, being found by their own team, the long
## kicks of a place-kicker, hurrying play at the far end, and what is asked of them and kept on record.
## Run: godot --headless --fixed-fps 60 --path . -s tests/keeper_career_test_cli.gd
## Exits with code 1 if any check fails.

const PLACE_KICKER := 2


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	_position = "GK"
	_kind = PLACE_KICKER
	await _check_keeper_screens()
	await _check_kickouts()
	await _check_far_end()
	await _check_place_kicks()
	await _check_back_pass()
	await _check_saves()
	_check_targets()
	_check("every part ran to the end", _finished == 7)
	DirAccess.remove_absolute(SAVE)
	print("Keeper career checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_keeper_screens() -> void:
	_game.start_player_career()
	await _frames(3)
	var start := current_scene
	start.get_node("%NewPlayer").pressed.emit()
	var position: Node = start.get_node("%Position")
	position.selected = PlayerCareerFactory.POSITIONS.find("GK")
	position.changed.emit(position.selected)
	await _frames(2)
	_check("a keeper can be created", start.get_node("%Attributes").text.contains("Saving")
			and start.get_node("%KindName").text == PlayerCareerFactory.KINDS["GK"][0][0]
			and start._form().make().position == "GK")
	_check("and sent to another computer", PlayerForm.from_data(start._form().to_data()) != null)
	var career := PlayerCareerFactory.create("Coventry Weavers", 31, "Test", "Person", "Australia", "GK", 0, LookData.new())
	_check("one at a modest club is in the team or close to it", PlayerLife.is_in_squad(career)
			and PlayerLife.bar_to_clear(career, career.managed_club) <= 56)
	_check("and the club could let them go", TransferRules.can_spare(career.managed_club, career.controlled_player))
	await _open_hub(career)
	var hub := current_scene
	while not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	hub._refresh()
	for button: Button in hub._panels:
		button.pressed.emit()
		await _frames(2)
		var page: Vector2 = hub.get_node("%Margin").get_combined_minimum_size()
		_check("%s fits %s" % [button.text, page], page.x <= hub.size.x and page.y <= hub.size.y)
	var record: PlayerCareerRecord = career.player_life.records[0]
	_check("saves and clean sheets are on record (%d, %d in %d)" % [record.saves, record.clean_sheets, record.appearances],
			record.appearances > 0 and record.saves > 0 and record.clean_sheets < record.appearances)
	for focus in PlayerLife.FOCUS_NAMES.size():
		career.player_life.focus = focus
		var ids: Node = load("res://scenes/training/training_ground.gd").new()   # it needs the autoloads
		_check("a keeper has a drill for %s" % PlayerLife.focus_names("GK")[focus],
				ids.drills.any(func(d: RefCounted) -> bool: return d.get(&"id") == PlayerSession.drill(career)))
		ids.free()
	_finished += 1


## They are the keeper, take every kickout, and mind the goal when left alone.
func _check_kickouts() -> void:
	var scene := await _open_match(0)
	var own := _own(scene)
	_check("they are in goal", own != null and own.is_keeper and own.is_own_player)
	own.global_position = Vector2.ZERO
	scene._end_throw_in()
	await _physics(60 * 9)
	_check("left alone they go back to the goal", own.global_position.distance_to(-own._goal_centre) < 60.0)
	var kept := 0
	for i in 5:
		scene._award_kickout(own.team)
		_check("the kickout is theirs", scene._sp_taker == own and not own.set_piece_locked) if i == 0 else null
		await _physics(120)
		var to: AIPlayer = null
		while to == null:
			scene._call_restart_runs()   # does nothing while they are still going
			to = own._free_kickout_target()
			await _physics(5)
		own.facing = own.global_position.direction_to(own._pass_spot(to))
		scene._slots[0].is_keyboard = false
		scene._slots[0]._pressed["pass"] = true
		await _physics(1 + roundi(60.0 * KickPower.FULL_CHARGE_TIME * BallPhysics.kick_pass_power_for_distance(
				own.global_position.distance_to(own._pass_spot(to)))))
		scene._slots[0]._pressed["pass"] = false
		await _physics(200)
		kept = own.stats.kickouts_kept
	_check("most kickouts to a free player are kept (%d of %d)" % [kept, own.stats.kickouts],
			own.stats.kickouts >= 4 and kept * 2 > own.stats.kickouts)
	scene._leave()
	await _frames(3)
	_finished += 1


## Holding the button hurries play along, only while it is at the other end.
func _check_far_end() -> void:
	var scene := await _open_match(0)
	var own := _own(scene)
	var mate: AIPlayer = own.teammates[11]
	scene._end_throw_in()
	mate.global_position = Vector2(300.0 * own._attack_dir.x, 0.0)
	scene._give_ball_to(mate, mate.global_position)
	scene._slots[0]._pressed["switch_player"] = true
	await _physics(3)
	_check("play at the far end can be hurried", Engine.time_scale == 3.0 and Engine.physics_ticks_per_second == 180)
	mate.global_position = Vector2(-300.0 * own._attack_dir.x, 0.0)
	scene._give_ball_to(mate, mate.global_position)
	await _physics(3)
	_check("until it comes back", Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 60)
	scene._slots[0]._pressed["switch_player"] = false
	_check("and leaving is at normal speed", await _leaves(scene))
	_finished += 1


func _check_place_kicks() -> void:
	var scene := await _open_match(0)
	var own := _own(scene)
	scene._end_throw_in()
	scene._award_45(own.team, own._attack_dir.x, 60.0)
	_check("a place-kicker takes the 45s", scene._sp_taker == own and own.global_position.x * own._attack_dir.x > 0.0)
	scene._award_free(own.team, Vector2((PitchGeometry.HALF_LENGTH - 150.0) * own._attack_dir.x, 0.0))
	_check("but not the close frees", scene._sp_taker != own)
	own.data.shooting = 20
	own.global_position = -own._goal_centre
	scene._award_45(own.team, own._attack_dir.x, 60.0)
	_check("nor any for a keeper who can't kick them", scene._sp_taker != own)
	scene._leave()
	await _frames(3)
	_finished += 1


## A keeper is behind the play, and can still be found there.
func _check_back_pass() -> void:
	var scene := await _open_match(0)
	var own := _own(scene)
	var mate: AIPlayer = own.teammates[4]
	scene._end_throw_in()
	for p: AIPlayer in scene._all_players():
		if p.team != own.team:
			p.global_position = Vector2(200.0 * own._attack_dir.x, -330.0)
	own.global_position = -own._goal_centre + own._attack_dir * 60.0
	mate.global_position = own.global_position + own._attack_dir * 200.0
	scene._give_ball_to(mate, mate.global_position)
	await _physics(3)
	_check("they can be found behind the ball", own.is_open)
	await _tap("pass")
	var came := false
	for i in 200:
		await physics_frame
		came = came or own.is_carrying
	_check("and a call brings it back", came)
	scene._leave()
	await _frames(3)
	_finished += 1


## They only dive when told to, and the right way is what counts. Each shot has a match of its own, as a goal
## is followed by a replay.
func _check_saves() -> void:
	for way: float in [1.0, -1.0, 0.0]:
		for side: float in [1.0, -1.0]:
			var scene := await _open_match(0)
			scene._end_throw_in()
			var is_saved := await _face_shot(scene, side, way)
			if way == 0.0:
				_check("nobody dives for them", not is_saved and not _own(scene).is_down())
			else:
				_check("a dive to the %s side %s" % ["right" if way > 0.0 else "wrong",
						"saves" if way > 0.0 else "doesn't"], is_saved == (way > 0.0))
			scene._leave()
			await _frames(3)
	_check("better hands reach further", Goalkeeping.hand_reach(90.0, 0.1) > Goalkeeping.hand_reach(40.0, 0.1) + 5.0
			and Goalkeeping.hand_reach(90.0, 0.7) == Goalkeeping.HANDS)
	_finished += 1


## A low shot past one `side` of them, or the other. True if it was kept out. `way` is 1 to dive at it.
func _face_shot(scene: Node, side: float, way: float) -> bool:
	var own := _own(scene)
	var ball: Ball = scene._ball
	var goal := -own._goal_centre
	var saves := own.stats.saves
	var from := goal + own._attack_dir * 200.0
	for p: AIPlayer in scene._all_players():
		if p != own:
			p.global_position = from + own._attack_dir * (150.0 + p.jersey * 20.0) + Vector2(0.0, 40.0 * p.team)
	own.global_position = goal + own._attack_dir * 30.0
	var foe: AIPlayer = own.enemies[13]
	scene._give_ball_to(foe, from)
	foe.global_position = from
	foe.is_carrying = false
	foe._shoot_ball(from.direction_to(goal + Vector2(0.0, 34.0 * side)), AIPlayer.AI_GOAL_POWER, true, 0.0)
	scene._slots[0]._pressed["tackle"] = way != 0.0
	_steer("move_down" if side * way > 0.0 else "move_up", way != 0.0)
	for step in 45:
		await physics_frame
		if ball.shooter == null or own.stats.saves > saves:
			break
	scene._slots[0]._pressed["tackle"] = false
	_steer("move_up", false)
	_steer("move_down", false)
	return own.stats.saves > saves


## Hold the key for `action`, or let it go. The match asks the keyboard itself for these.
func _steer(action: String, is_held: bool) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event.duplicate() as InputEventKey
			key.pressed = is_held
			Input.parse_input_event(key)


func _check_targets() -> void:
	var stats := PlayerMatchStats.new()
	stats.conceded = 1
	var most := MatchTargets.Kind.LET_IN
	_check("letting in few enough is a target met", MatchTargets.is_met(most, 1, MatchTargets.done(most, stats)))
	stats.conceded = 2
	_check("and one too many isn't", not MatchTargets.is_met(most, 1, MatchTargets.done(most, stats)))
	_check("nothing is won before the end", not MatchTargets.is_won(most, 3, 0) and MatchTargets.is_won(MatchTargets.Kind.SAVES, 2, 2))
	_finished += 1


func _physics(count: int) -> void:
	for i in count:
		await physics_frame
