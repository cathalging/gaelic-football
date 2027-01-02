extends "res://scenes/match/match_scene.gd"
## Guest match — the match scene at a computer that doesn't run the match. It is set up as at the
## host's, and then everybody on the pitch is a puppet: MatchSnapshots say where they are, and
## cues what else is seen and heard. No rule of the game is applied here. See MatchBroadcast.
##
## Two things hide the delay. Everything is shown a little late, by as much as the network is
## uneven, so that it moves smoothly. And the person's own player runs at once: their position
## in the last snapshot is moved on by whatever was pressed since. When the host sees it
## differently, because of a collision for instance, the difference is eased away.

const STEP := 1.0 / PHYSICS_RATE
const RESEND := 8              # frames in each packet, so that a lost one is made up for
const JUMP := 60.0             # px in one snapshot that is a new place and not a run
const EASE := 12.0             # how fast a wrong guess is eased away
const LEAST_DELAY := 1.2       # steps behind the newest snapshot that things are shown …
const MOST_DELAY := 14.0
const LATENESS_WORTH := 3.0    # … and more for each step that snapshots arrive late on average
const LOST_STEPS := 20.0       # so far out that the match is caught up with at once

var _line: MatchLine = null
var _seat_number := -1         # this computer's place in _slots, or -1 for somebody watching
var _device: PlayerInput = null
var _is_stopped := false
var _is_finished := false
var _end_report: MatchReport = null

var _snapshots: Array[MatchSnapshot] = []   # the one on show first, then newer ones
var _newest_step := -1
var _cues: Array[Dictionary] = []

# Which step to show. _clock runs with this computer, and _offset turns it into the host's step.
var _clock := 0.0
var _offset := 0.0
var _lateness := 0.0
var _speed := 1
var _shown := -1.0

# The person's own player.
var _sent: Array[InputFrame] = []    # frames the host hasn't used yet, and the last it has
var _next_seq := 1
var _is_news := false                # a snapshot has come since the last step
var _own: AIPlayer = null            # while they are moved from here
var _guess := Vector2.ZERO           # where they are, going by what was pressed
var _slip := Vector2.ZERO            # what is left to ease away
var _let_go: AIPlayer = null         # their player, once it is moved by the host again, as in a dive
var _let_go_at := Vector2.INF        # where they were seen as that happened


func _connect_computers() -> void:
	_line = GameManager.match_line
	_ball.is_puppet = true
	_ball.get_node("CollisionShape2D").set_deferred("disabled", true)
	_official.replay = true
	for t in _all_thirty():
		(t as AIPlayer).is_puppet = true
	for i in _slots.size():
		if not (_slots[i] as PlayerInput).is_away:
			_seat_number = i
	_line.heard.connect(_on_heard)
	_line.fast_heard.connect(_on_snapshot)
	_line.lost.connect(_on_lost)
	var listener := PauseListener.new()
	listener.pressed.connect(func() -> void:
		if not %MatchMenu.visible:
			_open_menu())
	add_child(listener)
	_line.send(MatchLine.HOST, {"is": "ready"})


## The host says when it starts and ends.
func _wait_for_parade(_occasion: MatchOccasion) -> void:
	_parade_note = "to come"


func _device_of(_seat: PlayerInput) -> PlayerInput:
	return _device


func _is_at_keyboard(_seat: PlayerInput) -> bool:
	return _device.is_keyboard


## Every seat is driven by frames: this computer's from its own device, by way of _device, and the
## rest not at all.
func _make_input(seat: MatchPlayerSlot) -> PlayerInput:
	var out := FrameInput.new()
	out.is_away = seat.peer != GameManager.match_line.me
	out.set_physics_process(false)
	if not out.is_away:
		_device = PlayerInput.new()
		_device.any_device = true
		_device.is_keyboard = seat.is_keyboard
		_device.device = seat.device_id
		add_child(_device)
	return out


# ── Hearing from the host ─────────────────────────────────────────────────────

func _on_snapshot(_peer: int, data: PackedByteArray) -> void:
	var shot := MatchSnapshot.from_bytes(data)
	if shot == null or shot.step <= _newest_step:
		return
	_keep_time(shot)
	_newest_step = shot.step
	_snapshots.append(shot)
	_is_news = true


## Work out how the host's steps run beside this computer's clock.
func _keep_time(shot: MatchSnapshot) -> void:
	var offset := shot.step - _clock * PHYSICS_RATE * shot.speed
	if _newest_step == -1 or shot.speed != _speed or absf(offset - _offset) > LOST_STEPS * shot.speed:
		_speed  = shot.speed
		if _speed in WatchBar.SPEEDS:
			%WatchBar.show_speed(_speed)
		_offset = offset
		return
	# The quickest to arrive are the best guide, and the others show how uneven it is.
	var late := maxf(_offset - offset, 0.0)
	_lateness = lerpf(_lateness, late, 0.05)
	_offset   = lerpf(_offset, offset, 0.3 if offset > _offset else 0.02)


func _on_heard(_peer: int, message: Dictionary, text: String) -> void:
	match message.get("is"):
		"cue", "line_up":
			_cues.append(message)
		"held":
			_is_stopped = true
			get_tree().paused = true
			_hud.show_pause(str(message.get("why", "")))
			_take_team(message)
			if message.get("yours") == true and not %MatchMenu.visible:
				_show_menu(str(message.get("score", "")), CareerStore.unpack(text) as MatchReport)
		"team":
			_take_team(message)
			if %MatchMenu.visible:
				_show_managed_team()
		"go":
			_is_stopped = false
			_hud.hide_pause()
			_sent.clear()
			_device_let_go()
			get_tree().paused = false
		"full_time":
			_is_finished = true
			_end_report = CareerStore.unpack(text) as MatchReport
			_show_full_time(str(message.get("score", "")), float(str(message.get("seconds", 0))))
		"over":
			if not _is_finished:
				_leave_with("The match was ended before full time, so it doesn't count.")


func _on_lost(why: String) -> void:
	if not _is_finished:
		_leave_with(why)


func _leave_with(why: String) -> void:
	get_tree().paused = false
	GameManager.end_live_match(why)


func _device_let_go() -> void:
	if _device != null:
		_device.release_all()


func _show_full_time(score: String, seconds: float) -> void:
	_device_let_go()
	await get_tree().create_timer(clampf(seconds, 0.0, FINAL_LENGTH), false).timeout
	%BreakBoard.hide()
	_full_time = true
	%MatchMenu.show_full_time(score, _end_report if _end_report != null else MatchReport.new(), _team_colors)


# ── The menu ──────────────────────────────────────────────────────────────────

## The menu opens once the host has stopped the match, and sent the report so far.
func _open_menu() -> void:
	if _full_time:
		_leave()
	elif not _is_finished:
		_line.send(MatchLine.HOST, {"is": "hold", "on": true})


func _show_menu(score: String, report: MatchReport) -> void:
	%MatchMenu.open(score, "%s Press again to leave." % ("The computer will take over your player." \
			if _seat_number != -1 else "The match goes on with your assistant in charge."),
			report if report != null else MatchReport.new(), _team_colors)
	_show_managed_team()
	if %BreakBoard.visible:
		%MatchMenu.open_talk()


func _take_team(message: Dictionary) -> void:
	var team := _managed_team if _managed_team != -1 else _captains_team_here()
	if team != -1 and message.get("team") is Dictionary:
		_squads[team].take_data(message["team"])


func _on_order_given(kind: String, numbers: Array[int]) -> void:
	_line.send(MatchLine.HOST, {"is": "order", "kind": kind, "numbers": numbers})


func _on_speed_chosen(speed: int) -> void:
	_line.send(MatchLine.HOST, {"is": "speed", "speed": speed})


## The match runs at the host's speed, whoever chooses it, and time here is as ever.
func _set_speed(_new_speed: int) -> void:
	pass


func _on_menu_closed() -> void:
	_line.send(MatchLine.HOST, {"is": "hold", "on": false})


func _leave() -> void:
	get_tree().paused = false
	if _full_time:
		GameManager.leave_match()
	else:
		_line.send(MatchLine.HOST, {"is": "leave"})
		GameManager.quit_live_match()


# ── Every step: what is pressed, and the person's own player ──────────────────

func _physics_process(delta: float) -> void:
	if _newest_step == -1 or _is_finished or _seat_number == -1:
		return
	var slot := _slots[_seat_number] as FrameInput
	var frame := InputFrame.sample(_device, slot.controlled as AIPlayer, _next_seq, maxi(int(_shown), 0))
	_next_seq += 1
	_sent.append(frame)
	_line.send_fast(MatchLine.HOST, InputFrame.write_all(_sent.slice(-RESEND)))
	_line.flush()
	_move_own_player(slot, STEP * _snapshots[-1].pace)


func _move_own_player(slot: FrameInput, delta: float) -> void:
	var seat := _snapshots[-1].seats[_seat_number] if _seat_number < _snapshots[-1].seats.size() \
			else MatchSnapshot.Seat.new()
	_control(slot, seat.player)
	if slot.controlled != null:
		(slot.controlled as AIPlayer).block_left = seat.block_left
	while _sent.size() > 1 and _sent[0].seq < seat.used:
		_sent.pop_front()
	slot.use(_sent[-1], _sent[-2].buttons if _sent.size() > 1 else 0)
	var player := slot.controlled as AIPlayer
	if player == null or _snapshots[-1].is_replay \
			or not (seat.is_steered or (seat.is_following and _sent[-1].steers())):
		if _own != null:
			_let_go    = _own
			_let_go_at = _own.global_position
		_own = null
		_slip *= exp(-EASE * delta)
		if player != null and seat.is_taker and not _snapshots[-1].is_replay:
			player.goals_only = _camera.is_close_up()   # a shoot-out
			player.aims_at_goal = _penalty_view.is_open
			if _is_news:   # where the host has the crosshair, and on with what it hasn't used yet
				player.crosshair = seat.crosshair
				for i in range(1, _sent.size() - 1):
					if _sent[i].seq > seat.used:
						slot.use(_sent[i], _sent[i - 1].buttons)
						player._aim_in_place(delta)
				slot.use(_sent[-1], _sent[-2].buttons if _sent.size() > 1 else 0)
			player._aim_in_place(delta)
			player._update_aim()
			if seat.can_kick:
				player.follow_kick(delta)
		elif player != null:
			player.cancel_windup()
		_is_news = false
		return
	player.crosshair = Vector2.INF
	_let_go = null
	if player != _own or _is_news:
		var shown_at := player.global_position if player != _own else _guess + _slip
		player.take_state(seat)
		for i in range(1, _sent.size() - 1):
			if _sent[i].seq <= seat.used:
				continue
			if seat.is_following and not _sent[i].steers():
				player.global_position += player.velocity * delta   # on their way by themselves
			else:
				_foretell(player, slot, i)
		_slip = shown_at - player.global_position
		if _slip.length() > JUMP:
			_slip = Vector2.ZERO
		_own = player
	else:
		player.global_position = _guess
	_is_news = false
	_foretell(player, slot, _sent.size() - 1)
	player.follow_kick(delta)
	_guess = player.global_position
	_slip *= exp(-EASE * delta)
	player.global_position = _guess + _slip


func _foretell(player: AIPlayer, slot: FrameInput, i: int) -> void:
	slot.use(_sent[i], _sent[i - 1].buttons if i > 0 else 0)
	player.foretell(STEP * _snapshots[-1].pace)


func _turn_controls() -> void:
	if _device != null:
		_device.head_on = _penalty_view if _penalty_view.is_open else null


## Give a seat the player in this place in the list of all of them.
func _control(slot: PlayerInput, number: int) -> void:
	var player: AIPlayer = _all_thirty()[number] if number != MatchSnapshot.NOBODY else null
	if player == slot.controlled:
		return
	_release(slot)
	_assign(slot, player)
	_show_own_view()


# ── Every frame: show the match as it was a moment ago ────────────────────────

func _process(delta: float) -> void:
	_clock += delta
	if _newest_step == -1:
		return
	_run_clock(delta)
	while _snapshots.size() > 1 and _snapshots[1].step <= _shown:
		_snapshots.pop_front()
	var now := _snapshots[0]
	var next := _snapshots[1] if _snapshots.size() > 1 else now
	var part := clampf((_shown - now.step) / maxf(next.step - now.step, 1.0), 0.0, 1.0)
	_show(now, next, part, delta)
	while not _cues.is_empty() and float(str(_cues[0].get("step", 0))) <= _shown + 0.01:
		_act_on(_cues.pop_front())
	_update_kick_preview()
	_update_view()
	_update_place_guides(delta)
	_update_run_guide()
	_update_control_bar(delta)
	_update_power_bar_shown(now)
	_update_hud_indicators()


## Move on towards the step that should be on show, a little faster or slower as needed.
func _run_clock(delta: float) -> void:
	var rate := PHYSICS_RATE * _speed
	var delay := clampf(LEAST_DELAY + _lateness / _speed * LATENESS_WORTH, LEAST_DELAY, MOST_DELAY) * _speed
	var wanted := _clock * rate + _offset - delay
	var gap := wanted - _shown
	if _shown < 0.0 or absf(gap) > LOST_STEPS * _speed:
		_shown = wanted
	else:
		_shown += rate * delta * (1.0 + clampf(gap / _speed * 0.08, -0.25, 0.25))
	_shown = clampf(_shown, _snapshots[0].step, _newest_step)


func _show(now: MatchSnapshot, next: MatchSnapshot, part: float, delta: float) -> void:
	if now.is_replay != (_play_state == Play.REPLAY):
		_show_replay(now.is_replay)
	_play_state = Play.REPLAY if now.is_replay else (Play.LIVE if now.is_live else Play.SETTLE)
	if not now.is_live and _is_taking(now):
		_play_state = Play.SET_PIECE
	if now.half != _half or int(now.clock) != int(_match_time):
		_half = now.half
		_match_time = now.clock
		_recorder.set_clock(_half, _match_time)
		_update_clock_display()
	for i in mini(_slots.size(), now.seats.size()):
		if i != _seat_number:
			_control(_slots[i], now.seats[i].player)
	var players := _all_thirty()
	for i in players.size():
		var ai := players[i] as AIPlayer
		ai.replay      = now.is_replay
		ai.is_carrying = i == now.carrier
		ai.show_marks(now.marks[i])
		ai.ring_fill   = now.ring_fill
		ai.shows_dash  = i == now.carrier and now.carrier_dash >= 0.0
		if ai.shows_dash:
			ai.stamina = now.carrier_dash
		if ai._stun_timer > 0.0 and ai.is_winding_up():
			ai.cancel_windup()
		ai.is_steered_here = ai == _own
		var pose := now.poses[i] if now.poses[i] >> PlayerAnimator.ANIM_BITS < PlayerFrames.ANIMATIONS.size() else 0
		if ai == _own:
			ai.show_steered_pose(pose, delta)
		else:
			var spot := _between(now.positions[i], next.positions[i], part)
			ai.velocity = (next.positions[i] - now.positions[i]).limit_length(JUMP) \
					/ maxf(next.step - now.step, 1.0) * PHYSICS_RATE
			ai.global_position = spot + (_ease_back(spot) if ai == _let_go else Vector2.ZERO)
			if not (ai.input != null and not ai.input.is_away and _is_taking(now)):
				ai.facing = Vector2.from_angle(now.facings[i])
			ai.show_recorded_pose(pose)
		ai.redraw()
	for i in mini(_slots.size(), now.seats.size()):
		var ai := (_slots[i] as PlayerInput).controlled as AIPlayer
		if ai != null:
			ai.steps_taken = now.seats[i].steps
			ai.told_to_save = now.seats[i].has_to_save
			if ai != _own:
				ai.stamina = now.seats[i].stamina
	_show_ball(now, next, part)
	_official.global_position = _between(now.official_position, next.official_position, part)
	_official.unpack(now.official_pose)


func _show_ball(now: MatchSnapshot, next: MatchSnapshot, part: float) -> void:
	_ball.replay_frozen   = now.is_replay
	_ball.replay_held     = now.ball_held
	_ball.global_position = _between(now.ball_position, next.ball_position, part)
	_ball.height          = lerpf(now.ball_height, next.ball_height, part)
	_ball.velocity        = now.ball_velocity
	_ball.curl            = now.ball_curl
	_ball.vertical_speed  = lerpf(now.ball_climb, next.ball_climb, part)
	_ball.ball_state      = now.ball_state as Ball.State
	_ball.last_touch_team = now.last_touch
	_ball.is_two = now.is_two
	_ball.is_45 = now.is_45
	_ball.carrier = _all_thirty()[now.carrier] if now.carrier != MatchSnapshot.NOBODY else null
	_ball.on_ground = now.carrier != MatchSnapshot.NOBODY and (now.poses[now.carrier] >> 1 & 1) == 1
	_ball.kickout_team = _ball.carrier.team if now.is_kickout and _ball.carrier != null else -1
	_ball.shooter = _all_thirty()[0] if now.is_shot else null   # who it was doesn't matter here
	if _ball.carrier != null and not now.is_replay:
		_ball.global_position = _ball.carrier.global_position
	if now.is_high_ball and _ball.ball_state == Ball.State.FLYING:
		if _high_ball == null:
			_high_ball = HighBall.new()
			_high_ball.watch(PackedInt32Array(_all_players().map(func(p: AIPlayer) -> int: return p.team)),
					PackedFloat32Array(_all_players().map(func(p: AIPlayer) -> float: return p.high_ball_reach())))
		_high_ball.follow(_ball.height, _ball.vertical_speed)
		_high_ball.spot = _ball.predicted_landing_point()
		_high_ball.heading = _ball.velocity.normalized()
		_high_ball.speed = _ball.velocity.length()
	else:
		_high_ball = null
	for slot: PlayerInput in _slots:
		if slot.controlled != null:
			var going := slot.controlled as AIPlayer
			going.high_ball_spot = _high_ball.spot if _high_ball != null else Vector2.INF
			going.catch_left = INF
			if _high_ball != null and _high_ball.is_open() and going.leap_left <= 0.0:
				going.catch_left = _high_ball.time_left - _high_ball.moment(going.global_position, going.high_ball_reach())


## How far from `spot`, where the host has them, to show the player who has just stopped being moved from here.
func _ease_back(spot: Vector2) -> Vector2:
	if _let_go_at.is_finite():
		_slip = _let_go_at - spot
		_let_go_at = Vector2.INF
		if _slip.length() > JUMP:
			_slip = Vector2.ZERO
	return _slip


func _between(from: Vector2, to: Vector2, part: float) -> Vector2:
	if from.distance_to(to) > JUMP * _speed:
		return from
	return from.lerp(to, part)


func _is_taking(shot: MatchSnapshot) -> bool:
	return _seat_number != -1 and _seat_number < shot.seats.size() and shot.seats[_seat_number].is_taker




func _act_on(message: Dictionary) -> void:
	if message["is"] == "line_up":
		_line_out(message)
		return
	var what := StringName(str(message.get("do", "")))
	var on := str(message.get("of", ""))
	if message.get("with") is Array and what in MatchBroadcast.CUES.get(on, []):
		get_node(on).callv(what, message["with"])
		if what == &"go_on" and _parade_note != "":
			_parade_note = ""
			_say_first_words()


## Dress whoever has come on.
func _line_out(message: Dictionary) -> void:
	for list: String in ["teams", "away", "hurt"]:
		if not message.get(list) is Array or message[list].size() != 2:
			return
	for team in 2:
		var squad := _squads[team]
		for i in Formation.SIZE:
			var ai := _everyone[team][i] as AIPlayer
			var p := squad.player_in_shirt(int(message["teams"][team][i]))
			if p != null and p != ai.data:
				ai.become(p, ai.stats, squad.shirt_of(p))
		squad.away.clear()
		for entry: Variant in message["away"][team]:
			var gone := squad.player_in_shirt(int(entry[0]))
			if gone != null:
				squad.away[gone] = int(entry[1])
		squad.hurt.clear()
		for shirt: Variant in message["hurt"][team]:
			var p := squad.player_in_shirt(int(shirt))
			if p != null:
				squad.hurt.append(p)
	_see_absences()
	_know_styles()


## The host says who is off, with the time left.
func _show_absences() -> void:
	pass


## … and who has whom.
func _free_seats() -> void:
	pass


func _place_wanted(own: AIPlayer) -> Vector2:
	return _seat_of(own).place if own != null and _snapshots[0].is_live else Vector2.INF


func _run_picked_by(slot: PlayerInput) -> Array:
	var seat := _seat_of(slot.controlled)
	return [] if slot.controlled == null or seat.runner == MatchSnapshot.NOBODY \
			else [_all_thirty()[seat.runner], seat.run_to]


func _is_shot_at(keeper: AIPlayer) -> bool:
	return _seat_of(keeper).is_shot_at


## What the host says of whoever has `player`.
func _seat_of(player: AIPlayer) -> MatchSnapshot.Seat:
	for i in mini(_slots.size(), _snapshots[0].seats.size()):
		if _slots[i].controlled == player:
			return _snapshots[0].seats[i]
	return MatchSnapshot.Seat.new()


func _target_done(seat: PlayerInput) -> int:
	var i := _slots.find(seat)
	return _snapshots[0].seats[i].target_done if i < _snapshots[0].seats.size() else 0


func _update_power_bar_shown(shot: MatchSnapshot) -> void:
	if shot.is_live or _is_taking(shot):
		_update_power_bar()
	else:
		_hud.hide_power()
