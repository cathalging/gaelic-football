class_name PitchActor
extends Node2D
## PitchActor — somebody on the pitch while there is no play, such as a player walking off at half
## time. PRESENTATION ONLY. It has no body and knows nothing of the match: MatchCeremony tells it
## where to go and what to do there.

const ARRIVED := 3.0
const FADE_TIME := 0.5
## How fast each animation goes round, in frames per second.
const FPS := {&"idle": 6.0, &"dejected": 5.0, &"celebrate": 11.0, &"applaud": 13.0, &"lift": 9.0}
## Flat px covered in one cycle of each way of getting about.
const STRIDES := {&"run": PlayerAnimator.STRIDE, &"walk": 48.0, &"march": 48.0}

## Something held over the head or, in a band, played. Or null.
var held: Texture2D = null
## How they get about, one of STRIDES.
var gait: StringName = &"run"

var _look: LookData
var _figure: PlayerFigure
var _shadow: CastShadow
var _wait := 0.0
var _target := Vector2.ZERO
var _speed := 0.0
var _anim: StringName = &"idle"    # once there
var _toward := Vector2.INF         # … and what to face
var _leaves := false
var _drawn: StringName = &"idle"
var _direction := 0
var _phase := 0.0


## `phase` (0 to 1) keeps a crowd of them from moving as one.
func _init(look: LookData, kit: KitData, shirt: int, at: Vector2, facing: Vector2, phase: float) -> void:
	_look = look
	position = at
	_target = at
	_phase = phase
	_direction = PlayerAnimator.turned(0, facing)
	_shadow = CastShadow.new(look)
	add_child(_shadow)
	_figure = PlayerFigure.new(look, kit, shirt)
	add_child(_figure)


## Do `anim` on the spot, facing `toward` if it is given.
func perform(anim: StringName, toward: Vector2 = Vector2.INF) -> void:
	go_to(position, 0.0, anim, toward)


## After `wait` seconds go to a spot on the flat pitch at `speed`, and do `anim` there.
func go_to(target: Vector2, speed: float, anim: StringName = &"idle", toward: Vector2 = Vector2.INF,
		wait: float = 0.0) -> void:
	_target = target
	_speed = speed
	_anim = anim
	_toward = toward
	_wait = wait


## Go there and out of sight.
func leave_by(target: Vector2, speed: float, wait: float) -> void:
	go_to(target, speed, &"idle", Vector2.INF, wait)
	_leaves = true


func _process(delta: float) -> void:
	_wait -= delta
	var gap := _target - position
	var facing := Vector2.ZERO
	if _wait <= 0.0 and gap.length() > ARRIVED:
		position += gap.limit_length(_speed * delta)
		facing = gap
		_drawn = gait
		_phase += _speed / STRIDES[gait] * delta
	else:
		if _toward.is_finite():
			facing = _toward - position
		_drawn = _anim if _wait <= 0.0 else &"idle"
		_phase += FPS[_drawn] / PlayerFrames.FRAME_COUNT * delta
		if _leaves and _wait <= 0.0:
			modulate.a = maxf(0.0, modulate.a - delta / FADE_TIME)
	_phase = fposmod(_phase, 1.0)
	_direction = PlayerAnimator.turned(_direction, facing)
	queue_redraw()


func _draw() -> void:
	var s := PitchProjection.scale_at(position.y)
	var base := PitchProjection.ground(position) - position
	draw_set_transform(base, 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
	var frame := int(_phase * PlayerFrames.FRAME_COUNT)
	_figure.transform = Transform2D(0.0, Vector2(s, s) * _look.height, 0.0, base)
	_shadow.transform = _figure.transform
	_shadow.show_frame(_drawn, _direction, frame)
	_figure.show_frame(_drawn, _direction, frame, held if _drawn in [&"lift", &"march"] else null)
