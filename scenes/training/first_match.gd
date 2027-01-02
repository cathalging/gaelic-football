class_name FirstMatch
extends "res://scenes/match/match_scene.gd"
## FirstMatch — a whole match that teaches the controls as they come up.
##
## It is the match, with nothing in it changed. FirstMatch watches it, and stops it for a CoachCard the
## first time each Lesson is of use: a tackle when the carrier flashes white, a shot when they are in
## range. The button that carries on is the control itself, so the first go is always at the right moment.
## A lesson is done when they have done it in play; until then the panel in the corner says how.

const LEAST_GAP := 5.0       # seconds between one card and the next …
const LEAST_GAP_TIMED := 1.5 # … which is less for those that can't wait
const SETTLED := 0.5         # seconds a player has had the ball, or the other side, before a card about what
							 # to do. Longer than AIPlayer.GOAL_WAIT, or the press would do nothing
const SEEN_STEPS := 3        # steps a timed moment is on before the match stops, so that its colours show
const RESTART_WAIT := 0.6    # seconds into a free or kickout, when the camera has got there
const STOPS_AGAIN := 4       # a timed lesson stops the match every so many chances, until it is done
const TRY_TIME := 1.5        # seconds the press that carried on has to come to something
const PRESS_TIME := 0.5       # seconds a team-mate has to be sent for
const SHIELD_TIME := 0.5     # seconds of holding off somebody near
const PRAISE_TIME := 3.0
const COMPANY := 70.0        # px within which an opponent is worth shielding it from
const NEAR_MATE := 170.0     # px within which a hand pass finds a team-mate
const GOAL_RANGE := 235.0    # px from goal
const GOAL_WIDTH := 150.0    # px either side of the middle
const TOO_CLOSE := 130.0     # px from goal within which a point is as well left

var lessons: Array[Lesson] = Lesson.all()
## Ids of the lessons done.
var done: Dictionary[StringName, bool] = {}

var _seat: PlayerInput = null
var _shown: Dictionary[StringName, int] = {}     # chances so far at each one the match has stopped for
var _chances: Dictionary[StringName, int] = {}   # steps that the moment for each timed lesson has lasted
var _since_card := 0.0
var _with_ball := 0.0         # seconds the same side has had the ball, and which
var _side_with_ball := -1
var _trying: Lesson = null    # the match stopped at the right moment for this, and it is being tried
var _try_left := 0.0
var _praise := ""
var _praise_left := 0.0
var _is_all_done := false

# What the person did last, to know what comes of it.
var _pass_kind: StringName = &""
var _passer: AIPlayer = null
var _is_restart := &""        # the free or kickout they kicked
var _is_my_shot := false
var _steps := 0.0
var _carrier: AIPlayer = null
var _was_wound_up := false    # a tackle on them was coming
var _dashed := false
var _pressed_for := 0.0
var _one_two: AIPlayer = null


func _ready() -> void:
	super()
	_seat = _slots[0]
	for squad in _squads:
		squad.can_be_booked = false   # there is enough to learn
	_ball.gathered.connect(func(by: Node2D) -> void: _on_gathered(by as AIPlayer))
	for t in _all_players():
		(t as AIPlayer).tackled.connect(func(by: AIPlayer, _victim: AIPlayer) -> void:
			if by == _seat.controlled:
				_did(&"tackle"))
	_hud.commentary.silence()   # the coach does the talking
	_break_hints = 0   # there is a lesson for that
	_show_panel()
	_stop_for(Lesson.welcome())


func _has_injuries() -> bool:
	return false


func _physics_process(delta: float) -> void:
	super(delta)
	_since_card += delta
	_praise_left -= delta
	_try_left -= delta
	if _try_left <= 0.0:
		_trying = null
	_watch(delta)
	if not get_tree().paused and not _full_time:
		_look_for_lesson()
	_show_panel()


# ── When to teach what ────────────────────────────────────────────────────────

func _look_for_lesson() -> void:
	for lesson in lessons:
		var is_on := not done.has(lesson.id) and _comes_up(lesson.id)
		if not lesson.is_timed:
			if is_on and not _shown.has(lesson.id) and _since_card >= LEAST_GAP:
				_shown[lesson.id] = 1
				_stop_for(lesson)
				return
			continue
		_chances[lesson.id] = _chances.get(lesson.id, 0) + 1 if is_on else 0
		if _chances[lesson.id] != SEEN_STEPS:
			continue
		var chances: int = _shown.get(lesson.id, 0)
		if chances % STOPS_AGAIN != 0:
			_shown[lesson.id] = chances + 1
		elif _since_card >= LEAST_GAP_TIMED:
			_shown[lesson.id] = chances + 1
			_trying = lesson
			_try_left = TRY_TIME
			_stop_for(lesson)
			return


## Whether this is the moment for a lesson.
func _comes_up(id: StringName) -> bool:
	var me := _seat.controlled as AIPlayer
	if me == null or _halftime_pause:
		return false
	var moment := _moment_of(me)
	if id in [&"free", &"kickout", &"restart_runs"] and (_sp_timer < RESTART_WAIT or me.is_winding_up()):
		return false
	match id:
		&"free": return moment in [ControlGuide.Moment.FREE, ControlGuide.Moment.SOLO_FREE] \
				and _sp_label in [FREE_KICK, FREE_OUT]
		&"kickout": return moment == ControlGuide.Moment.KICKOUT
		&"restart_runs": return me == _sp_taker and _restart_runs != null and _restart_runs.can_call() \
				and (_shown.has(&"free") or _shown.has(&"kickout"))
		&"catch": return me.catch_on and me.can_pick_up()
		&"dash": return _windup_victim == me
		&"tackle": return moment == ControlGuide.Moment.DEFENDING and _lunger == null \
				and me.is_ready_to_tackle() and me.tackle_phase() == TackleRules.Phase.WHITE
		&"switch": return moment == ControlGuide.Moment.DEFENDING and _with_ball > SETTLED and _is_far_off(me)
		&"team_press": return moment == ControlGuide.Moment.DEFENDING and _with_ball > SETTLED and _shown.has(&"switch")
		&"quick": return moment == ControlGuide.Moment.DEFENDING and _with_ball > SETTLED and _shown.has(&"team_press")
	if moment != ControlGuide.Moment.ON_BALL or _ball.carried_for < SETTLED or _windup_victim == me or me.is_winding_up():
		return false
	var to_goal := absf(me._goal_centre.x - me.global_position.x)
	match id:
		&"goal": return to_goal < GOAL_RANGE and absf(me.global_position.y) < GOAL_WIDTH
		&"point": return to_goal < AIPlayer.EASY_POINT_RANGE and to_goal > TOO_CLOSE
		&"solo": return me.steps_taken >= 2.0
		&"hand_pass": return _mate_near(me)
		&"kick_pass": return done.has(&"hand_pass")
		&"shield": return _shown.has(&"kick_pass") and _has_company(me) and me.stamina >= ShieldRules.LEAST
		&"one_two": return done.has(&"kick_pass") and done.has(&"solo") and _mate_near(me)
		&"runner": return _shown.has(&"one_two") and me.global_position.x < 100.0
	return false


func _mate_near(me: AIPlayer) -> bool:
	return me.teammates.any(func(t: AIPlayer) -> bool:
		return t != me and not t.is_keeper and t.global_position.distance_to(me.global_position) < NEAR_MATE)


## Whether an opponent is close enough to shield the ball from.
func _has_company(me: AIPlayer) -> bool:
	return me._nearest_enemy_distance() < COMPANY


## Whether a team-mate is a good deal nearer to the ball than `me`.
func _is_far_off(me: AIPlayer) -> bool:
	var ball_at := _ball.global_position
	var nearest := _switch_shortlist(_seat, ball_at)
	return not nearest.is_empty() and me.global_position.distance_to(ball_at) \
			> (nearest[0] as AIPlayer).global_position.distance_to(ball_at) + 80.0


func _stop_for(lesson: Lesson) -> void:
	_since_card = 0.0
	get_tree().paused = true
	%CoachPanel.visible = false
	%CoachCard.open(lesson, _seat)


## The card is closed, by `press` if it was the control itself.
func _on_coach_card_closed(press: InputEvent, action: String) -> void:
	get_tree().paused = false
	_seat.catch_up(press, action)
	if press == null:
		_trying = null


# ── What they do ──────────────────────────────────────────────────────────────

## Follow the ball and the person for what no signal tells.
func _watch(delta: float) -> void:
	var carrier := _current_carrier()
	if carrier != null and carrier.team == _side_with_ball:
		_with_ball += delta
	elif carrier != null:
		_side_with_ball = carrier.team
		_with_ball = 0.0
	var me := _seat.controlled as AIPlayer
	var is_on_ball := me != null and carrier == me
	if is_on_ball and _carrier == me and _play_state == Play.LIVE and me.steps_taken < _steps:
		_did(&"solo")
	_carrier = carrier
	_steps = me.steps_taken if is_on_ball else 0.0
	_watch_dash(me, is_on_ball)
	if is_on_ball and me.shielded_for() >= SHIELD_TIME and _has_company(me):
		_did(&"shield")
	if not _seat.pressed("team_press"):
		_pressed_for = 0.0
	elif _presses[_seat.team].sent != null:   # it goes on through a pass
		_pressed_for += delta
	if _pressed_for >= PRESS_TIME:
		_did(&"team_press")
	if _is_my_shot and _ball.is_goal_attempt:
		_did(&"goal")
	for t in _team_a:
		var ai := t as AIPlayer
		if ai.link.kind == LinkPlay.Kind.ONE_TWO and ai.link.is_asked:
			_one_two = ai
		elif is_on_ball and ai.link.kind == LinkPlay.Kind.CALLED and ai.link.mate == me.jersey \
				and _seat.just_pressed("switch_player"):
			_did(&"runner")


## A dash broke a tackle if they still have the ball when it is over.
func _watch_dash(me: AIPlayer, is_on_ball: bool) -> void:
	if _windup_victim == me and me != null:
		_was_wound_up = true
		_dashed = _dashed or _seat.just_pressed("sprint")
	elif _was_wound_up:
		if _dashed and is_on_ball:
			_did(&"dash")
		_was_wound_up = false
		_dashed = false


## The card at the start says enough.
func _say_first_words() -> void:
	pass


func _switch_player(slot: PlayerInput) -> void:
	var before := slot.controlled
	super(slot)
	if slot.controlled != before and _opponent_carrier_of(slot.team) != null:
		_did(&"switch")


func _ask_team(team: int, kind: QuickTactics.Kind) -> void:
	super(team, kind)
	if team == _seat.team:
		_did(&"quick")


func _call_restart_runs(only: AIPlayer = null) -> bool:
	var is_on := super(only)
	if is_on:
		_did(&"restart_runs")
	return is_on


func _on_ball_struck(by: Node2D, kind: StringName, direction: Vector2) -> void:
	var is_mine := by != null and by == _seat.controlled
	_is_my_shot = is_mine and by == _ball.shooter
	_pass_kind = kind if is_mine and not _is_my_shot else &""
	_passer = by as AIPlayer
	_is_restart = &"" if _play_state != Play.SET_PIECE or not is_mine \
			else &"kickout" if _sp_taker != null and _ball.kickout_team != -1 else &"free"
	super(by, kind, direction)
	if _is_restart == &"free":
		_did(&"free")


func _on_gathered(by: AIPlayer) -> void:
	if by.team == _seat.team and by != _passer:
		if _is_restart == &"kickout":
			_did(&"kickout")
		elif _pass_kind == Ball.HAND_PASS:
			_did(&"hand_pass")
		elif _pass_kind == Ball.KICK:
			_did(&"kick_pass")
	if by == _one_two and by.is_human_controlled:
		_did(&"one_two")
	if by == _one_two or by.team != _seat.team:
		_one_two = null
	_pass_kind = &""
	_is_restart = &""
	_is_my_shot = false


func _score_for_home(is_goal: bool) -> void:
	if _is_my_shot:
		_did(&"goal" if is_goal else &"point")
	super(is_goal)


func _settle_high_ball(landed: bool, result: Dictionary, players: Array, positions: PackedVector2Array) -> void:
	var is_mine: bool = result["outcome"] == HighBall.Outcome.CATCH and not _contest_pressed.is_empty() \
			and players[result["player"]] == _seat.controlled
	super(landed, result, players, positions)
	if is_mine:
		_did(&"catch")


func _resume_play() -> void:
	# Still in hand as play resumes: they played it to themselves.
	if _play_state == Play.SET_PIECE and _sp_taker != null and _sp_taker == _seat.controlled and _sp_taker.is_carrying:
		_did(&"free")
	super()


## They have done what a lesson is about.
func _did(id: StringName) -> void:
	if done.has(id) or _full_time:
		return
	var at := lessons.find_custom(func(l: Lesson) -> bool: return l.id == id)
	if _trying == lessons[at]:   # the match stopped at the right moment for them
		_trying = null
		_say("That's the moment. Next time, wait for it yourself")
		return
	done[id] = true
	UiAudio.play(&"accept")
	_say("%s: done!" % lessons[at].title)
	if not _is_all_done and _left().is_empty():
		_is_all_done = true
		TrainingProgress.load_saved().finish(&"first_match")
		_say("That's everything! Play on, and enjoy it")


func _say(words: String) -> void:
	_praise = words
	_praise_left = PRAISE_TIME


## Those still to do, of the ones that count.
func _left() -> Array[Lesson]:
	return lessons.filter(func(l: Lesson) -> bool: return not l.is_extra and not done.has(l.id))


# ── On screen ─────────────────────────────────────────────────────────────────

func _show_panel() -> void:
	var counted := lessons.filter(func(l: Lesson) -> bool: return not l.is_extra).size()
	%CoachPanel.visible = not _halftime_pause and not _full_time and not get_tree().paused
	%Learnt.text = "Learnt %d of %d" % [counted - _left().size(), counted]
	var words := "[color=#8CE678]%s[/color]" % _praise if _praise_left > 0.0 else _reminder()
	if %Reminder.text != words:
		%Reminder.text = words
		%Reminder.visible = words != ""
		%CoachPanel.reset_size()


## How to do whatever has come up, isn't done and is of use now.
func _reminder() -> String:
	var moment := _moment_of(_seat.controlled as AIPlayer)
	for lesson in lessons:
		if _shown.has(lesson.id) and not done.has(lesson.id) and moment in lesson.moments:
			return ControlNames.fill_in(lesson.hint, _seat.is_keyboard)
	return ""


func _finish() -> void:
	await super()
	var left := _left()
	if left.is_empty():
		%MatchMenu.tell("You have learnt every control. Well played!")
	else:
		%MatchMenu.tell("Still to learn:\n%s\n\nThe Training Ground has a drill for each." % "\n".join(
				left.map(func(l: Lesson) -> String: return l.title)))
