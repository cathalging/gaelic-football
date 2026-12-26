class_name MatchOfficial
extends Node2D
## MatchOfficial — the referee on the pitch. PRESENTATION ONLY.
##
## Follows play from behind and signals what match_scene has decided. Has no body, so
## neither the ball nor a player can run into them, and nothing in the match reads their
## position. The rules are in Referee and FoulAdvantage.

## A card is being held up, so the HUD can show it too.
signal card_shown(is_red: bool)

enum _Sign { NONE, ADVANTAGE, FREE, CARD }

const KIT := Color(0.20, 0.20, 0.25)   # black, unlike either team or the keepers
const CARD_COLORS := {Referee.Card.YELLOW: Color(0.98, 0.84, 0.16), Referee.Card.RED: Color(0.88, 0.14, 0.14)}
const CARD_SIZE := Vector2(5.0, 7.0)   # in art pixels

# Where to stand: behind the attack and on the far side, out of the way of the play.
const TRAIL      := 125.0
const SIDE       := 95.0
const EDGE       := 60.0     # stays this far inside the sidelines …
const END_EDGE   := 170.0    # … and the end lines
const STAY_WITHIN := 50.0    # doesn't move until this far from there
const ARRIVED    := 14.0
const JOG_SPEED  := 105.0
const RUN_SPEED  := 235.0
const RUN_FROM   := 260.0    # distance at which they run flat out
const ACCEL      := 6.0
const PERSONAL_SPACE := 46.0 # steps around players and the ball this close

const FREE_TIME  := 1.1      # seconds each signal is held
const CARD_TIME  := 1.4
const SIGNAL_FPS := 12.0

## Wired by match_scene.
var ball: Ball = null
var players: Array = []
## True during the goal replay, when match_scene shows recorded frames.
var replay := false

var _velocity := Vector2.ZERO
var _moving := false
var _attack_sign := 1.0      # the way play is going
var _side := -1.0            # -1 = far side of the ball

var _sign := _Sign.NONE
var _sign_time := 0.0
var _card := Referee.Card.NONE
var _facing := Vector2.RIGHT

var _anim: StringName = &"ref_idle"
var _direction := 0
var _frame := 0
var _phase := 0.0


func _ready() -> void:
	material = MatchSprites.pixel_art_material()


# ── Signals ───────────────────────────────────────────────────────────────────

## Raise an arm and keep running: advantage.
func signal_advantage() -> void:
	_start(_Sign.ADVANTAGE)


## Whistle and point the way `team` attacks, then show `card` if there is one.
func signal_free(team: int, card: Referee.Card) -> void:
	_start(_Sign.FREE)
	_card   = card
	_facing = Vector2(signf(Referee.attack_goal_x(team)), 0.0)


func end_signal() -> void:
	_start(_Sign.NONE)


func _start(what: _Sign) -> void:
	_sign      = what
	_sign_time = 0.0
	_card      = Referee.Card.NONE


func _tick_signal(delta: float) -> void:
	_sign_time += delta
	if _sign == _Sign.FREE and _sign_time >= FREE_TIME:
		if _card == Referee.Card.NONE:
			end_signal()
		else:
			_sign      = _Sign.CARD
			_sign_time = 0.0
			card_shown.emit(_card == Referee.Card.RED)
	elif _sign == _Sign.CARD and _sign_time >= CARD_TIME:
		end_signal()


# ── Movement ──────────────────────────────────────────────────────────────────

func _physics_process(delta: float) -> void:
	if replay or ball == null:
		return
	_tick_signal(delta)
	var standing := _sign == _Sign.FREE or _sign == _Sign.CARD
	_run_to(global_position if standing else _best_position(), delta)
	_choose_frame(delta)
	queue_redraw()


## Go straight to the best position, for a restart.
func take_position() -> void:
	global_position = _best_position()
	_velocity = Vector2.ZERO


func _best_position() -> Vector2:
	if ball.carrier != null:
		_attack_sign = signf(Referee.attack_goal_x((ball.carrier as AIPlayer).team))
	var at := ball.global_position
	var room := PitchGeometry.HALF_WIDTH - EDGE
	if at.y - SIDE < -room:
		_side = 1.0
	elif at.y > -room * 0.4:
		_side = -1.0
	return Vector2(
		clampf(at.x - _attack_sign * TRAIL, -PitchGeometry.HALF_LENGTH + END_EDGE, PitchGeometry.HALF_LENGTH - END_EDGE),
		clampf(at.y + _side * SIDE, -room, room))


func _run_to(target: Vector2, delta: float) -> void:
	var gap := target - global_position
	_moving = gap.length() > (ARRIVED if _moving else STAY_WITHIN)
	var wanted := Vector2.ZERO
	if _moving:
		var speed := lerpf(JOG_SPEED, RUN_SPEED, clampf(gap.length() / RUN_FROM, 0.0, 1.0))
		wanted = (gap.normalized() + _steer_clear()).limit_length(1.0) * speed
	_velocity = _velocity.lerp(wanted, minf(ACCEL * delta, 1.0))
	global_position += _velocity * delta


## A nudge away from anyone close, and from the ball.
func _steer_clear() -> Vector2:
	var push := Vector2.ZERO
	for p: Node2D in players + [ball]:
		var off := global_position - p.global_position
		var d := off.length()
		if d > 0.01 and d < PERSONAL_SPACE:
			push += off / d * (1.0 - d / PERSONAL_SPACE)
	return push * 1.5


# ── Drawing ───────────────────────────────────────────────────────────────────

func _choose_frame(delta: float) -> void:
	var speed := _velocity.length()
	var running := speed > PlayerAnimator.RUN_START
	match _sign:
		_Sign.FREE:
			_anim  = &"ref_free"
			_frame = mini(int(_sign_time * SIGNAL_FPS), PlayerFrames.FRAME_COUNT - 1)
		_Sign.CARD:
			_anim  = &"ref_card"
			_frame = mini(int(_sign_time * SIGNAL_FPS), PlayerFrames.FRAME_COUNT - 1)
		_:
			_facing = _velocity if running else ball.global_position - global_position
			var cycles := speed / PlayerAnimator.STRIDE if running else \
					PlayerAnimator.IDLE_FPS / PlayerFrames.FRAME_COUNT
			_phase = fposmod(_phase + cycles * delta, 1.0)
			_frame = int(_phase * PlayerFrames.FRAME_COUNT)
			_anim  = &"ref_run" if running else &"ref_idle"
			if _sign == _Sign.ADVANTAGE:
				_anim = &"ref_advantage"
				if not running:
					_frame = 0
	_direction = PlayerAnimator.turned(_direction, _facing)


func _draw() -> void:
	var gp   := global_position
	var s    := PitchProjection.scale_at(gp.y)
	var base := PitchProjection.ground(gp) - gp
	draw_set_transform(base, 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
	draw_set_transform(base, 0.0, Vector2(s, s))
	PlayerFrames.draw(self, _anim, _direction, _frame, KIT)
	if _anim == &"ref_card" and _card != Referee.Card.NONE:
		var at := PlayerFrames.ball_anchor(_anim, _direction, _frame)
		var size := CARD_SIZE * PlayerFrames.DRAW_SCALE
		var card := Rect2(Vector2(at.x, at.y) - size * 0.5, size)
		draw_rect(card.grow(PlayerFrames.DRAW_SCALE), MatchSprites.OUTLINE)
		draw_rect(card, CARD_COLORS[_card])


# ── Goal replay ───────────────────────────────────────────────────────────────

## What is on show now, for the goal replay buffer.
func recorded() -> Array:
	return [global_position, _anim, _direction, _frame]


func show_recorded(shot: Array) -> void:
	global_position = shot[0]
	_anim      = shot[1]
	_direction = shot[2]
	_frame     = shot[3]
	queue_redraw()
