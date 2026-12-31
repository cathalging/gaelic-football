extends SceneTree
## Checks the tactics somebody can ask for as they play (QuickTactics): that one press changes how the whole team
## plays and another puts it back, on the keyboard and a controller, and who can't ask.
## Run: godot --headless --fixed-fps 60 --path . -s tests/quick_tactics_test_cli.gd
## Exits with code 1 if any check fails. Add "-- picture <folder>", without --headless, for a picture.

const Kind := QuickTactics.Kind

var _failures := 0
var _finished := 0
var _match: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "picture":
		await _take_picture(args[1])
		quit()
		return
	_check_squad()
	_check_frames()
	await _check_played()
	await _check_who()
	_check("every part ran to the end", _finished == 4)
	print("Quick tactics checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_squad() -> void:
	var club := ClubData.new()
	club.tactics = TacticsData.new()
	TacticsChoices.apply(club.tactics, 0, 2)   # they press hard already
	var fifteen: Array = range(Formation.SIZE).map(func(_i: int) -> PlayerData: return PlayerData.new())
	var squad := MatchSquad.of(club, 0, fifteen)
	var before := CareerStore.pack(squad.tactics)
	squad.ask_for(Kind.PRESS, 10)
	_check("pressing tires a team more", MatchSquad.effort(squad.tactics_now()) > MatchSquad.effort(squad.tactics))
	_check("and is never slower than they press already",
			squad.tactics_now().press_patience <= squad.tactics.press_patience)
	squad.ask_for(Kind.SIT_BACK, 11)
	_check("sitting back overrules it", squad.tactics_now().double_up == 0.0 and squad.tactics_now().press_patience >= 1.1
			and squad.tactics_now().duties[5] == Formation.Duty.HOLD)
	squad.ask_for(Kind.ATTACK, 12)
	_check("their own tactics are left alone", CareerStore.pack(squad.tactics) == before)
	squad.ask_for(Kind.NONE, 13)
	_check("and come back", squad.tactics_now() == squad.tactics)
	_finished += 1


## A press at another computer reaches the one that runs the match.
func _check_frames() -> void:
	var f := InputFrame.new()
	f.is_mouse = true
	f.buttons = 1 << InputFrame.ACTIONS.find("quick_sit_back")
	var there := InputFrame.read_all(InputFrame.write_all([f]))[0]
	_check("a press is sent to the host", there.is_pressed("quick_sit_back") and not there.is_pressed("quick_press")
			and there.is_mouse and QuickTactics.ACTIONS.keys().all(func(a: String) -> bool: return a in InputFrame.ACTIONS))
	_finished += 1


## A keyboard at home against a controller.
func _check_played() -> void:
	var cfg := MatchConfig.single_player()
	var pad := MatchPlayerSlot.new()
	pad.is_keyboard = false
	pad.device_id = 3
	pad.team = 1
	cfg.slots.append(pad)
	await _open(cfg)
	var squads: Array = _match._squads
	var homes: Array = _match._team_a.map(func(p: AIPlayer) -> Vector2: return p.home_position)
	await _key(KEY_1)
	_check("1 has the home team attack", squads[0].quick == Kind.ATTACK and squads[1].quick == Kind.NONE and not paused)
	_check("every player knows", _match._team_a.all(func(p: AIPlayer) -> bool: return p.tactics.runner_count == 5)
			and _match._team_b.all(func(p: AIPlayer) -> bool: return p.tactics.runner_count == 4))
	_check("the half backs push up", (_match._team_a[4] as AIPlayer).brief.duty == Formation.Duty.ATTACK)
	_check("it is on the screen", _words() == "Team: Attack" and _panel(0) == "Attack")
	await _key(KEY_2)
	_check("2 changes it to pressing", squads[0].quick == Kind.PRESS and _match._team_a[4].tactics.double_up == 1.0)
	await _key(KEY_2)
	_check("and again puts it back", squads[0].quick == Kind.NONE and _match._tactics_a.double_up == 0.0
			and homes == _match._team_a.map(func(p: AIPlayer) -> Vector2: return p.home_position) and _panel(0) == "")

	var player: AIPlayer = _match._slots[1].controlled
	await _button(JOY_BUTTON_DPAD_DOWN, true)
	_check("D-pad down has the away team sit back", squads[1].quick == Kind.SIT_BACK and squads[0].quick == Kind.NONE
			and _panel(1) == "Sit back")
	_check("and moves nobody", _match._slots[1].move_vector() == Vector2.ZERO and _match._slots[1].controlled == player)
	await _frames(20)
	_check("holding it is one press", squads[1].quick == Kind.SIT_BACK)
	await _button(JOY_BUTTON_DPAD_DOWN, false)
	_match._hud.set_break(true)
	await _frames(120)
	_match._hud.set_break(false)
	_check("the words have gone, and a break doesn't bring them back", _match._hud._quick_words.self_modulate.a == 0.0)
	_check("somebody who joins late is told", _match._hud.as_it_is().has([&"show_quick", [1, Kind.SIT_BACK]]))
	_match._halftime_pause = true
	await _key(KEY_3)
	_check("nothing happens during a break", squads[0].quick == Kind.NONE)
	_match._halftime_pause = false
	_match.remove_seat(_match._slots[1])
	_check("once nobody is left to change it, it is over", squads[1].quick == Kind.NONE)
	_finished += 1


func _check_who() -> void:
	var cfg := MatchConfig.single_player()
	await _open(cfg)
	_match.set_process(false)   # which would look for more that goes with playing as one
	_match._slots[0].player_id = 99
	await _key(KEY_2)
	_check("somebody who plays as one player isn't in charge", _match._squads[0].quick == Kind.NONE)
	_match._slots[0].player_id = 0
	_match.set_process(true)
	_match._hud.setup_player_hud(_match._slots)
	_match._hud.show_quick(1, Kind.PRESS)
	_check("the other team's is kept quiet", _match._hud._quick_words.text == "" and _panel(0) == "")
	_finished += 1


func _open(cfg: MatchConfig) -> void:
	root.get_node("GameManager").start_match(cfg)
	await _frames(4)
	_match = current_scene


func _words() -> String:
	return _match._hud._quick_words.text


func _panel(seat: int) -> String:
	return _match._hud._player_panels[seat]["quick"].text


func _key(code: Key) -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = on
		Input.parse_input_event(e)
		await _frames(2)


func _button(button: JoyButton, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 3
	e.button_index = button
	e.pressed = on
	Input.parse_input_event(e)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _take_picture(folder: String) -> void:
	root.get_node("GameManager").settings = GameSettings.new()
	await _open(MatchConfig.single_player())
	await _frames(400)
	await _key(KEY_2)
	await _frames(20)
	root.get_texture().get_image().save_png(folder.path_join("quick-tactics.png"))


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)
