class_name TrainingGround
extends "res://scenes/match/match_scene.gd"
## TrainingGround — the match scene with drills in place of the game.
##
## It is the match, so tackles, kicks, catches and the AI are the real ones and stay right when
## they are tuned. Only what would come next in a match is replaced: a score, a free or the
## ball going out ends the attempt instead, and the Drill says how it went. Drills call the
## methods under "For drills" and never touch the rest.

const SUCCESS_BEAT := 1.4   # seconds between one attempt and the next, to see how it went
const FAIL_BEAT    := 1.9   # … and to read what to do about it
const LAST_BEAT    := 3.0   # … and at the end of a session
const HINT_UNTIL   := 2     # in a row, after which the panel stops saying how
const C_GOOD := Color8(140, 230, 120)
const C_BAD  := Color8(255, 150, 120)
const C_RING := Color(1.0, 0.85, 0.2)

## Drills in the order they are best learnt.
var drills: Array[Drill] = [
	PassDrill.hand_pass(), PassDrill.kick_pass(), ShootingDrill.points(), ShootingDrill.curler(), ShootingDrill.goals(),
	ShootingDrill.two_points(), SetPieceDrill.free_kick(), SoloGoDrill.new(),
	PenaltyDrill.taking(),
	CarryDrill.new(), DashDrill.new(), ShieldDrill.new(), TackleDrill.new(), PressDrill.new(), BlockDrill.new(),
	HighBallDrill.catching(), HighBallDrill.contest(), HighBallDrill.punching(), SaveDrill.new(), PenaltyDrill.saving(), SetPieceDrill.kickout(),
	LinkDrill.one_two(), LinkDrill.called_run(),
	GameDrill.attack(), GameDrill.defend(),
]
var drill: Drill = null
## The player the person starts each attempt with.
var trainee: AIPlayer = null
## For where players and targets go. Nothing here has to be reproducible.
var rng := RandomNumberGenerator.new()

## Times the open drill has gone right since it was opened, and in a row up to now.
var done := 0
var streak := 0

## In a Player Career's session: tries so far that count. They are the player from the career, and this
## computer's progress is left alone.
var tries := 0

var _is_session := false
var _progress := TrainingProgress.load_saved()
var _is_trying := false    # an attempt is on, so what happens counts
var _beat := 0.0           # >0 until the next attempt starts
var _opens_menu := false   # after the beat, because the drill is done
var _ring := PlaceGuide.new()
var _ring_at := Vector2.INF


func _ready() -> void:
	super()
	rng.randomize()
	_clock_frozen = true
	for squad in _squads:
		squad.can_be_booked = false
	_crowd.empty_stands()
	_crowd_audio.silence()
	_hud.commentary.silence()
	_official.visible = false
	_hud.hide_match_info()
	add_child(_ring)
	_ball.released.connect(_on_ball_released)
	_ball.gathered.connect(func(by: Node2D) -> void:
		if _is_trying:
			drill.on_gathered(by as AIPlayer))
	var config := GameManager.match_config
	_is_session = config != null and config.drill != &""
	if _is_session:
		drills = drills.filter(func(d: Drill) -> bool: return d.id == config.drill)
	for d in drills:
		d.ground = self
	field([11], [])
	_open_menu()


func _process(delta: float) -> void:
	super(delta)
	if _ring_at.is_finite() and trainee != null and trainee.has_to_save():
		_ring.show_now(trainee.global_position, _ring_at)
	elif _ring_at.is_finite() and trainee != null:
		_ring.show_place(trainee.global_position, _ring_at, C_RING, delta)
	else:
		_ring.clear()


func _physics_process(delta: float) -> void:
	super(delta)
	if drill == null:
		return
	if _is_trying:
		drill.elapsed += delta
		drill.step(delta)
	elif _beat > 0.0:
		_beat -= delta
		if _beat <= 0.0:
			if _is_session and tries >= PlayerSession.TRIES:
				_leave()
			elif _opens_menu:
				_open_menu()
			else:
				_start_attempt()


func _input(event: InputEvent) -> void:
	_follow_device(event)


## A drill needs its players to play in the usual way.
func _can_ask_team() -> bool:
	return false


## Nobody gets hurt in training.
func _has_injuries() -> bool:
	return false


## Whichever device was used last has the controls, so nobody has to choose one.
func _follow_device(event: InputEvent) -> void:
	var is_pad := event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	if not is_pad and not event is InputEventKey and not event is InputEventMouseButton:
		return
	var seat := _slots[0] as PlayerInput
	if seat.is_keyboard != is_pad and (not is_pad or seat.device == event.device):
		return
	seat.release_all()
	seat.is_keyboard = not is_pad
	seat.device = event.device if is_pad else 0
	seat._input(event)   # it has already passed over this one
	if not %TrainingMenu.visible:
		_show_drill()
	%TrainingMenu.set_device(seat.is_keyboard)


# ── For drills ────────────────────────────────────────────────────────────────

## Clear the pitch of everyone but the two keepers and these jerseys. The person gets the first
## of `ours`.
func field(ours: Array[int], theirs: Array[int]) -> void:
	for team in [0, 1]:
		var jerseys: Array[int] = [1]
		jerseys.append_array(ours if team == 0 else theirs)
		# In place, because players and the minimap hold on to these arrays.
		(_team_a if team == 0 else _team_b).assign(_everyone[team].filter(
				func(p: AIPlayer) -> bool: return p.jersey in jerseys))
		for p: AIPlayer in _everyone[team]:
			var is_on := p.jersey in jerseys
			p.process_mode = Node.PROCESS_MODE_INHERIT if is_on else Node.PROCESS_MODE_DISABLED
			p.visible = is_on
			p.learns_saving = false
			p.reset_for_restart(p.brief.home)
	for p in _all_players():
		var ai := p as AIPlayer
		ai.teammates = _team_a if ai.team == 0 else _team_b
		var man: AIPlayer = _everyone[1 - ai.team][ai.brief.opponent - 1]
		ai.opponent = man if man in ai.enemies else null
		ai.mark_target = ai.opponent if ai.brief.marks else null
	_official.players = _all_players()
	_give_trainee(home(ours[0]))


## Both whole teams, with the person as their own keeper.
func whole_teams() -> void:
	var others: Array[int] = []
	others.assign(range(2, Formation.SIZE + 1))
	field(others, others)
	_give_trainee(home(1))


## The person has `player`, who in a session is the player from their career.
func _give_trainee(player: AIPlayer) -> void:
	if _is_session and player.data != GameManager.match_config.trainee:
		player.become(GameManager.match_config.trainee, player.stats, player.shirt)
		_know_styles()
	trainee = player
	_assign(_slots[0], trainee)


func home(jersey: int) -> AIPlayer:
	return _everyone[0][jersey - 1]


func away(jersey: int) -> AIPlayer:
	return _everyone[1][jersey - 1]


## Stand `player` at `spot`, looking along `facing` if it is given.
func place(player: AIPlayer, spot: Vector2, facing := Vector2.ZERO) -> void:
	player.global_position = _clamp_to_pitch(spot)
	if facing != Vector2.ZERO:
		player.facing = facing.normalized()


## Keep `player` where they are until release().
func hold(player: AIPlayer) -> void:
	player.ordered_to = player.global_position


func release(player: AIPlayer) -> void:
	player.ordered_to = Vector2.INF


## Leave `player` nobody to pass to.
func isolate(player: AIPlayer) -> void:
	player.teammates = [player]


func give_ball(player: AIPlayer) -> void:
	_give_ball_to(player, player.global_position)


## Have `player` kick the ball high along `direction`, to land about `distance` away.
func kick_in(player: AIPlayer, direction: Vector2, distance: float) -> void:
	player.is_carrying = false
	_ball.release_kick_pass(direction, BallPhysics.kick_pass_power_for_distance(distance))


## A free for the person at `spot`.
func start_free(spot: Vector2) -> void:
	_award_set_piece(FREE_KICK, spot, trainee)


## A kickout for the person's team, from the usual places.
func start_kickout() -> void:
	_award_kickout(trainee.team)
	_kickout_pending = false   # a mark would be another free, and the drill ends at the catch


## A penalty as in a shoot-out: for the person's team, or for them to save. Whoever takes it is
## second in their team, after the keeper.
func start_penalty(is_ours: bool) -> void:
	_shootout = Shootout.new()
	_shootout.first = 0 if is_ours else 1
	for team in 2:
		var players := _team_a if team == 0 else _team_b
		_shootout.takers[team] = [players[1].jersey - 1 if players.size() > 1 else 0]
	_play_state = Play.SHOOTOUT
	_place_penalty()


## Turn `player` towards the corner they would shoot for.
func face_goal(player: AIPlayer) -> void:
	player.facing = player.global_position.direction_to(player._goal_aim_point())


## Have `player` go for a goal from where they stand, `charged` seconds into charging it. Call it
## every frame until they shoot. It takes as long as an AI's shot in a match.
func shoot_low(player: AIPlayer, charged: float) -> void:
	player.wind_up(charged)
	if charged >= KickPower.charge_time(AIPlayer.AI_GOAL_POWER):
		player._ai_kick = &""
		player._ai_shoot(true, true)   # one straight at a keeper needs no save, and teaches nothing


## Ring a spot on the grass.
func point_at(spot: Vector2) -> void:
	_ring_at = spot


## While the ball is being struck: true if it is a shot rather than a pass.
func is_shot() -> bool:
	return _ball.shooter != null


## True if the shot is worth two over the bar.
func is_two() -> bool:
	return _ball.is_two


## `player`'s number in a HighBall.
func index_of(player: AIPlayer) -> int:
	return _all_players().find(player)


## The attempt went right.
func succeed(words: String) -> void:
	if not _is_trying:
		return
	done += 1
	streak += 1
	if _is_session:
		_end_try(words, C_GOOD, SUCCESS_BEAT)
		return
	_progress.note_streak(drill.id, streak)
	UiAudio.play(&"accept")
	if done == drill.goal and not _progress.is_done(drill.id):
		_progress.finish(drill.id)
		_opens_menu = true
		words = "Drill done!"
	_end_attempt(words, C_GOOD, SUCCESS_BEAT)


## The attempt went wrong. `words` say why, or what to do instead.
func fail(words: String) -> void:
	if not _is_trying:
		return
	streak = 0
	if _is_session:
		_end_try(words, C_BAD, FAIL_BEAT)
	else:
		_end_attempt(words, C_BAD, FAIL_BEAT)


## A try that counts, in a session.
func _end_try(words: String, colour: Color, beat: float) -> void:
	tries += 1
	if tries == PlayerSession.TRIES:
		words = "That's it for today: %d good out of %d" % [done, tries]
		beat = LAST_BEAT
	_end_attempt(words, colour, beat)


## The attempt doesn't count either way.
func try_again(words: String) -> void:
	if _is_trying:
		_end_attempt(words, Color.WHITE, FAIL_BEAT)


# ── Attempts ──────────────────────────────────────────────────────────────────

func open_drill(chosen: Drill) -> void:
	drill = chosen
	done = 0
	streak = 0
	_start_attempt()


func _start_attempt() -> void:
	_cancel_tackles()
	_close_foul()
	_presses.assign([TeamPress.new(), TeamPress.new()])
	if _play_state == Play.SHOOTOUT:
		_leave_penalty()
	if _play_state in [Play.SET_PIECE, Play.SHOOTOUT]:
		_resume_play()
	_set_restart_runs(null)
	_hud.clear_status()
	_hud.hide_power()
	_kickout_pending = false
	_opens_menu = false
	_beat = 0.0
	_last_pass_team = -1
	_last_pass_passer = null
	_phase_possession_team = -1
	_ring_at = Vector2.INF
	_ring.clear()
	_ball.shooter = null
	_ball.velocity = Vector2.ZERO
	drill.elapsed = 0.0
	drill.set_up()
	_hud.clear_status()   # the panel says what a set piece is for
	_prev_ball_pos = _ball.global_position
	_prev_ball_height = 0.0
	_is_trying = true
	%Verdict.text = ""
	_show_drill()


## Put back what a penalty changes about the players and the view.
func _leave_penalty() -> void:
	_penalty_view.close()
	_camera.pull_back(_play_zoom())
	for p in _all_players():
		var ai := p as AIPlayer
		ai.goals_only = false
		ai.aims_at_goal = false
		ai.keeps_line = false
		ai.guards_penalty = false
		ai.cancel_windup()
		ai.attack_end(1.0 if ai.team == 0 else -1.0)


func _end_attempt(words: String, colour: Color, beat: float) -> void:
	_is_trying = false
	_beat = beat
	_ring_at = Vector2.INF
	%Verdict.text = "[color=#%s]%s[/color]" % [colour.to_html(false), _in_words(words)]
	_show_drill()


func _in_words(text: String) -> String:
	return ControlNames.fill_in(text, (_slots[0] as PlayerInput).is_keyboard)


func _show_drill() -> void:
	%DrillPanel.visible = drill != null
	if drill == null:
		return
	%DrillTitle.text = drill.title
	%Aim.text = _in_words(drill.aim)
	%Hint.text = _in_words(drill.hint if drill.hint != "" else drill.how[0])
	%Hint.visible = streak < HINT_UNTIL   # they have it, so give them the view
	%DrillPanel.reset_size()
	if _is_session:
		%Count.text = "Try %d of %d" % [mini(tries + 1, PlayerSession.TRIES), PlayerSession.TRIES]
		%Streak.text = "Good %d" % done
		return
	var best := _progress.best(drill.id)
	%Count.text = "Done %d of %d" % [done, drill.goal] if done < drill.goal else "Done %d" % done
	%Streak.text = "In a row %d" % streak + ("   Best %d" % best if best > 0 else "")


# ── The menu ──────────────────────────────────────────────────────────────────

func _open_menu() -> void:
	if %TrainingMenu.visible:
		return
	get_tree().paused = true
	%DrillPanel.visible = false
	%TrainingMenu.open(drills, drill, _progress, (_slots[0] as PlayerInput).is_keyboard, _opens_menu)
	if _is_session:
		%TrainingMenu.show_session(PlayerSession.TRIES - tries)


func _on_training_menu_resumed() -> void:
	get_tree().paused = false
	_show_drill()
	(_slots[0] as PlayerInput).release_all()   # they may have let go of a button since


func _on_training_menu_chosen(index: int) -> void:
	_on_training_menu_resumed()
	if not _is_session or drill == null:   # a session can't be started again
		open_drill(drills[index])


func _leave() -> void:
	if not _is_session:
		super()
		return
	get_tree().paused = false
	CareerManager.finish_session(done if drill != null else -1)


# ── What happens in the match ─────────────────────────────────────────────────

## The panel says what to press.
func _update_control_bar(_delta: float) -> void:
	pass


func _setup_wind() -> void:
	_ball.wind = Vector2.ZERO


func _on_ball_released(by: Node2D, kind: StringName, _direction: Vector2) -> void:
	if _is_trying and by != null:
		drill.on_struck(by as AIPlayer, kind)


func _score_for_home(is_goal: bool) -> void:
	_on_score(true, is_goal)


func _score_for_away(is_goal: bool) -> void:
	_on_score(false, is_goal)


func _on_score(by_us: bool, is_goal: bool) -> void:
	_ball.in_net = is_goal
	if _is_trying:
		drill.on_score(by_us, is_goal)


func _check_out_of_bounds() -> void:
	var carrier := _current_carrier()
	if _is_trying and Referee.is_out(carrier.global_position if carrier != null else _ball.global_position):
		drill.on_out()


func _settle_high_ball(landed: bool, result: Dictionary, players: Array,
		positions: PackedVector2Array) -> void:
	var contest := _high_ball
	var outcome: HighBall.Outcome = result["outcome"]
	super(landed, result, players, positions)
	if _is_trying and (landed or outcome != HighBall.Outcome.NONE):
		var index: int = result["player"]
		drill.on_high_ball(contest, outcome, players[index] if index != -1 else null)


## Nor is there a mark: the drill says what a catch is worth.
func _check_mark() -> void:
	pass


func _throw_in() -> void:
	pass


func _check_shot_block(delta: float) -> void:
	var was_low := _ball.is_goal_attempt
	super(delta)
	# Only a block, or a new shot, takes this away here.
	if _is_trying and was_low and not _ball.is_goal_attempt and _ball.last_touch_team == trainee.team:
		drill.on_block()


## The runs need all fifteen.
func _begin_restart_runs(is_kickout: bool) -> void:
	if _team_a.size() == Formation.SIZE:
		super(is_kickout)


## A free, by either team. There is no advantage to play: the attempt is over.
func _blow_whistle(_event: String, _label: String, team: int, _spot: Vector2, _given: Referee.Card) -> void:
	_foul.close()
	if not _is_trying:
		return
	_audio.play(&"whistle_foul")
	drill.on_foul(team != trainee.team)


func _judge_penalty(is_goal: bool, miss: String) -> void:
	_penalty_judged = true
	_penalty_time = 0.0
	_ball.in_net = is_goal
	if _is_trying:
		drill.on_penalty(is_goal, miss)


## The drill says when the next one is.
func _next_penalty() -> void:
	pass
