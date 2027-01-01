extends SceneTree
## Checks that players differ from each other enough to notice, in the played match, and that what they
## are known for is true. Prints how big each difference is.
## Run: godot --headless --fixed-fps 60 --path . -s tests/player_style_test_cli.gd
## Exits with code 1 if any check fails.

const START := Vector2(-600.0, 0.0)
const RUN_UP := 30

var _match: Node = null
var _seat: PlayerInput = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false   # needs --fixed-fps
	_check_sides()
	_check_new_players()
	_check_old_save()
	await _start_match()
	var flyer := _known_for(PlayerStyle.Kind.FLYER)
	var powerhouse := _known_for(PlayerStyle.Kind.POWERHOUSE)
	var plain := _known_for(PlayerStyle.Kind.NONE)

	await _distance(plain, 60, false)   # until the throw-in is out of the way
	var usual := await _distance(plain, 120, false)
	var fast := await _distance(flyer, 120, false)
	print("2 s of running: all-rounder %.0f px, flyer %.0f" % [usual, fast])
	_check("a flyer gains a body length and more in two seconds", fast - usual > AIPlayer.PLAYER_RADIUS * 2.0)
	usual = await _distance(plain, 20, true)
	fast = await _distance(flyer, 20, true)
	var slow := await _distance(powerhouse, 20, true)
	print("a dash: powerhouse %.0f px, all-rounder %.0f, flyer %.0f" % [slow, usual, fast])
	_check("a flyer dashes further", fast > usual * 1.05)
	_check("a powerhouse dashes less far", slow < usual)

	var on_plain := _ring_time(plain, plain)
	var on_strong := _ring_time(plain, powerhouse)
	var by_strong := _ring_time(powerhouse, plain)
	var by_winner := _ring_time(_known_for(PlayerStyle.Kind.BALL_WINNER), plain)
	print("a tackle from the front is ready in: %.2f s, on a powerhouse %.2f, by one %.2f, by a ball winner %.2f"
			% [on_plain, on_strong, by_strong, by_winner])
	_check("a powerhouse is slower to tackle", on_strong > on_plain * 1.15)
	_check("and quicker to tackle", by_strong < on_plain)
	_check("so is a ball winner", by_winner < on_plain)

	var shooter := _known_for(PlayerStyle.Kind.SHARPSHOOTER)
	var passer := _known_for(PlayerStyle.Kind.PLAYMAKER)
	shooter._shot = KickForecast.POINT
	var stood := shooter.global_position
	shooter.global_position = Vector2(shooter._goal_centre.x * 0.6, 0.0)   # near enough for a shot
	print("the green ends at %.2f, for a sharpshooter's shot %.2f and a playmaker's pass %.2f"
			% [plain.green_ends(), shooter.green_ends(), passer.green_ends()])
	_check("a sharpshooter has more green for a shot", shooter.green_ends() > plain.green_ends() + 0.04)
	shooter._shot = &""
	shooter.global_position = stood
	_check("but not for a pass", shooter.green_ends() < plain.green_ends() + 0.04)
	_check("a playmaker has more green for a pass", passer.green_ends() > plain.green_ends() + 0.04)
	_check("the HUD says what your player is known for",
			_match._hud._player_panels[0]["style"].text == PlayerStyle.NAMES[(_seat.controlled as AIPlayer).style])

	print("Player style checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Every made-up side has the same players in other places, all rated the same.
func _check_sides() -> void:
	var first: Array = []
	for i in Appearance.EXHIBITION_SIDES.size():
		var club := _side(i)
		var kinds := club.squad.map(func(p: PlayerData) -> PlayerStyle.Kind: return PlayerStyle.of(p))
		var rated := club.squad.map(func(p: PlayerData) -> int: return SquadRules.natural_rating(p))
		kinds.sort()
		if i == 0:
			first = kinds
		_check("%s are as good as the others" % club.club_name, kinds == first and rated.min() == rated.max())
	_check("they have one of everything", PlayerStyle.Kind.values().all(func(k: int) -> bool: return k in first))


func _check_new_players() -> void:
	var career := CareerFactory.create("Kerry", 11)
	var known := 0
	var outfield := 0
	for club in career.clubs:
		for p in club.squad:
			outfield += int(p.position != "GK")
			known += int(PlayerStyle.of(p) != PlayerStyle.Kind.NONE)
	print("%d of %d players in a new career are known for something" % [known, outfield])
	var old := career.clubs[0].squad.filter(func(p: PlayerData) -> bool: return p.age >= PlayerLife.LAST_LEARNS)
	_check("nobody is said to have much to come at %s" % [old.map(func(p: PlayerData) -> int: return p.age)],
			not old.is_empty() and old.all(func(p: PlayerData) -> bool:
				return PlayerWords.promise(p) in ["At their best", "Past their best"]))
	var attacking_back := PlayerCareerFactory.new_player("A", "B", "Ireland", "DEF", 1, LookData.new())
	_check("a back who can shoot a bit is no sharpshooter", attacking_back.shooting < 50
			and PlayerStyle.of(attacking_back) != PlayerStyle.Kind.SHARPSHOOTER)
	_check("most players are known for something, but not all", known > outfield * 0.6 and known < outfield * 0.85)


## Players in an old save start to differ, and are rated as they were.
func _check_old_save() -> void:
	var career := CareerFactory.create("Kerry", 12)
	var before := {}
	for club in career.clubs:
		for p in club.squad:
			before[p.id] = [SquadRules.natural_rating(p), p.pace]
	CareerUpgrade.upgrade(career, 11)
	var changed := 0
	var off := 0
	for club in career.clubs:
		for p in club.squad:
			changed += int(before[p.id][1] != p.pace)
			off += int(absi(before[p.id][0] - SquadRules.natural_rating(p)) > 1)
	_check("an old career's players change", changed > 100)
	_check("and are rated as they were", off == 0)


func _side(number: int) -> ClubData:
	var club := Appearance.exhibition_club(number)
	PlayerFactory.give_side(club, number)
	return club


## A forward known for this, or anybody if no forward is.
func _known_for(kind: PlayerStyle.Kind) -> AIPlayer:
	var team: Array = _match._team_a.duplicate()
	team.reverse()
	for ai: AIPlayer in team:
		if ai.style == kind and not ai.is_keeper:
			return ai
	return null


## Seconds until a person's tackle from dead ahead is on.
func _ring_time(tackler: AIPlayer, carrier: AIPlayer) -> float:
	return TackleRules.fill_time(0.0, Referee.tackle_speed(tackler.data, carrier.data))


## How far `player` runs in `frames`, from a running start.
func _distance(player: AIPlayer, frames: int, dashes: bool) -> float:
	_match._play_state = 0   # LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	_match._assign(_seat, player)
	player.global_position = START
	player.stamina = 1.0
	_key(KEY_D, true)
	for i in RUN_UP + frames:
		for p: AIPlayer in _match._all_players():
			if p != player:
				p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
		_match._ball.global_position = Vector2(0.0, -300.0)
		_match._ball.velocity = Vector2.ZERO
		if i == RUN_UP:
			player.global_position = START
			if dashes:
				_key(KEY_SHIFT, true)
		await physics_frame
	_key(KEY_SHIFT, false)
	_key(KEY_D, false)
	return player.global_position.x - START.x


func _start_match() -> void:
	var config := MatchConfig.single_player()
	config.home_club = _side(0)
	config.away_club = _side(1)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	for i in 3:
		await physics_frame
	_seat = _match._slots[0]


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
