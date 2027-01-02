extends SceneTree
## Checks the dash and the stamina bar in the played match, with two people playing.
## Run: godot --headless --fixed-fps 60 --path . -s tests/dash_test_cli.gd
## Exits with code 1 if any check fails.
## Without --headless, add `-- shot.png` to save a picture of the stamina bar as well.

const START := Vector2(-700.0, 0.0)
const RUN_FRAMES := 780   # six refills, so the last one doesn't decide it
const RUN_UP := 20

var _match: Node = null
var _seat: PlayerInput = null
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false   # needs --fixed-fps; on again for the picture
	await _start_match()
	var player: AIPlayer = _match._team_a[7]

	var walk := await _distance(player, 1.0, 20, 0)
	var full := await _distance(player, 1.0, 20, 20)
	var second := await _distance(player, DashRules.COST, 20, 20)
	_check("the bar holds two dashes", absf(full - second) < 1.0 and full > walk + 10.0)
	_check("a dash empties a block", player.stamina < DashRules.COST)
	var short := await _distance(player, DashRules.COST - 0.1, 20, 20)
	print("20 frames: walk %.0f px, dash %.0f, asked for without a block %.0f" % [walk, full, short])
	_check("there is no dash without a whole block", absf(short - walk) < 1.0)
	_check("and it costs nothing", player.stamina > DashRules.COST - 0.1)
	_check("but the bar flashes", Engine.get_physics_frames() - player.dash_refused_at <= 20)

	var waiting := await _distance(player, DashRules.COST, RUN_FRAMES, -1)
	var tapping := await _distance(player, DashRules.COST, RUN_FRAMES, 4)
	print("13 seconds: waiting for full dashes %.0f px, tapping %.0f" % [waiting, tapping])
	_check("tapping dash non-stop doesn't beat waiting", tapping <= waiting + 1.0)

	await _distance(player, 0.0, 40, 0)
	_check("the bar refills while running", player.stamina > 0.1)
	for how: String in ["frozen", "down", "stunned"]:
		player.stamina = 0.0
		player.frozen = how == "frozen"
		player._down_time = 1.0 if how == "down" else 0.0
		player._stun_timer = 1.0 if how == "stunned" else 0.0
		await _frames(30)
		_check("and while %s" % how, player.stamina > 0.1)
		player.frozen = false
		player.get_up()
		player._stun_timer = 0.0
	player.stamina = 1.0
	player._start_dash(Vector2.RIGHT)
	await _frames(5)
	_check("and straight after a dash", player.stamina > 1.0 - DashRules.COST)

	var receiver: AIPlayer = _match._team_a[9]
	receiver.stamina = 0.0   # as after dashes of their own
	_match._assign(_seat, receiver)
	_check("dashes a team-mate made by themselves don't count", receiver.stamina >= 1.0)
	receiver.stamina = 0.0
	await _frames(2)
	_match._assign(_seat, player)
	_match._assign(_seat, receiver)
	_check("those a person made do, but there is always one",
			receiver.stamina >= DashRules.COST and receiver.stamina < 0.6 and receiver._dash_cd <= 0.0)
	receiver._maybe_dash(Vector2.RIGHT)
	_check("nobody dashes for a person", receiver._dash_time <= 0.0)

	player._apply_sidestep()
	player.is_human_controlled = true
	_check("a dash keeps a tackle off", player.is_shielded())
	player.is_human_controlled = false

	if not OS.get_cmdline_user_args().is_empty():
		await _save_picture(OS.get_cmdline_user_args()[0])
	print("Dash checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## How far `player` runs up the pitch in `frames`. `press_every`: 0 never dashes, -1 dashes
## whenever there is a full one, anything else presses dash that often.
func _distance(player: AIPlayer, stamina: float, frames: int, press_every: int) -> float:
	Input.flush_buffered_events()
	_seat.release_all()   # the last press of the run before
	_match._cancel_tackles()
	_match._play_state = 0   # LIVE
	for p: AIPlayer in _match._all_players():
		p.reset_for_restart(p.home_position)
	_match._assign(_seat, player)
	player.global_position = START
	player.velocity = Vector2.ZERO
	player.stamina = stamina
	_key(KEY_D, true)
	for i in RUN_UP:
		_clear_the_way(player)
		await physics_frame
	player.stamina = stamina
	var covered := 0.0
	for i in frames:
		_clear_the_way(player)
		# Back to the start each frame, so a long run never leaves the pitch.
		covered += player.global_position.x - START.x
		player.global_position = START
		var press := press_every > 0 and i % press_every == 0 \
				or press_every < 0 and player.stamina >= DashRules.COST
		if press:
			_key(KEY_SHIFT, true)
		await physics_frame
		if press:
			_key(KEY_SHIFT, false)
	_key(KEY_D, false)
	return covered


## Keep everyone else, and the ball, away from the runner.
func _clear_the_way(player: AIPlayer) -> void:
	for p: AIPlayer in _match._all_players():
		if p != player:
			p.global_position = Vector2(-600.0 + p.jersey * 60.0, 400.0 * (1 if p.team == 0 else -1))
	_match._ball.global_position = Vector2(0.0, -300.0)
	_match._ball.velocity = Vector2.ZERO


func _save_picture(path: String) -> void:
	var spot := Vector2(0.0, 40.0)
	var player: AIPlayer = _match._team_a[7]
	_match._assign(_seat, player)
	player.global_position = spot
	player.pick_up_ball()
	for i in 60:
		player.global_position = spot
		player.stamina = 0.8
		player.steps_taken = 0.0
		await physics_frame
	RenderingServer.render_loop_enabled = true
	await _frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _start_match() -> void:
	var config := MatchConfig.new()
	for seat in 2:
		var slot := MatchPlayerSlot.new()
		slot.is_keyboard = seat == 0
		slot.device_id   = 0
		slot.team        = seat
		config.slots.append(slot)
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	await _frames(3)
	_seat = _match._slots[0]


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
