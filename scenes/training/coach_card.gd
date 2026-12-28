class_name CoachCard
extends CanvasLayer
## CoachCard — what the match stops to say in the guided first match (see FirstMatch). It is closed by the
## control it is about, which then counts as pressed in the match, or by accept, back or pause without.

## `press` is the event if it was the control itself, or null.
signal closed(press: InputEvent, action: String)

## Seconds it ignores buttons, so that one meant for the match doesn't close it unread.
const GUARD := 0.6

## The card goes at the foot of the screen when their player is higher up it than this.
const HIGH_UP := 530.0
const TOP := 96.0
const BOTTOM := 64.0

var _lesson: Lesson = null
var _seat: PlayerInput = null
var _age := 0.0


func _ready() -> void:
	visible = false


func open(lesson: Lesson, seat: PlayerInput) -> void:
	_lesson = lesson
	_seat = seat
	_age = 0.0
	visible = true
	%Press.modulate.a = 0.0
	_fill_in()
	var player := seat.controlled as AIPlayer
	var is_high_up := player != null and lesson.id != &"welcome" \
			and (player.get_canvas_transform() * PitchProjection.ground(player.global_position)).y < HIGH_UP
	%Card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM if is_high_up else Control.PRESET_CENTER_TOP)
	%Card.grow_vertical = Control.GROW_DIRECTION_BEGIN if is_high_up else Control.GROW_DIRECTION_END
	%Card.position.y += -BOTTOM if is_high_up else TOP


func _process(delta: float) -> void:
	if visible:
		_age += delta / Engine.time_scale
		%Press.modulate.a = 1.0 if _age >= GUARD else 0.0


func _fill_in() -> void:
	%Title.text = _lesson.title
	%How.text = ControlNames.fill_in(_lesson.how, _seat.is_keyboard)
	%Press.text = ControlNames.fill_in(_lesson.press, _seat.is_keyboard)
	%Card.reset_size()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var was_keyboard := _seat.is_keyboard
	_seat.follow_device(event)
	if _seat.is_keyboard != was_keyboard:
		_fill_in()
	if event.is_echo():
		return
	var is_it := event.is_action_pressed(_lesson.action)
	var is_other := event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("pause") or (_lesson.action == "ui_accept" and event.is_action_pressed("pass"))
	if not is_it and not is_other:
		return
	get_viewport().set_input_as_handled()
	if _age < GUARD:
		return
	visible = false
	closed.emit(event if is_it else null, _lesson.action)
