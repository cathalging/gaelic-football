class_name PlayerInput
extends Node
## One human player's input source, routed to a single device.
##
## The match scene spawns one of these per MatchPlayerSlot and assigns it to the
## AIPlayer that seat is controlling. AIPlayer reads movement and actions from
## its PlayerInput instead of the global Input singleton — that is what lets two
## pads (and a keyboard) each drive their own player on one machine. The named
## input actions (move_*, pass, shoot, …) are unchanged: this layer just filters
## them to one device, so the input map and rebinding still work.
##
## FrameInput has the same surface but is fed from InputFrames, for somebody at another
## computer, so no gameplay code has to know the difference.

## Joypad device this seat reads (ignored when is_keyboard). Set on spawn.
var device: int = 0
## True for the keyboard + mouse seat. Aims at the mouse cursor; a joypad seat
## aims along its player's facing (per the design doc).
var is_keyboard: bool = false
## The only person at this computer: they can use any device, and change it as they go.
var any_device: bool = false
## The computer they are at (see MatchPlayerSlot.peer).
var peer: int = 0
## Whoever sits here is at another computer.
var is_away: bool = false
## Seconds ago that what they press was pressed, for somebody at another computer.
var lag := 0.0
## 0 = home, 1 = away — the team this seat plays for.
var team: int = 0
## PlayerData.id of the one player this seat may control, or 0 for anyone on the team.
var player_id: int = 0
## What their own player is to do: a MatchTargets.Kind, and how much of it.
var target: int = -1
var target_amount: int = 0
## This seat's selection-marker colour, applied to whichever player it controls so
## seats can be told apart on screen (and matched to their HUD panel). Set on spawn.
var marker_color: Color = Color(1.0, 0.88, 0.1)
## Short on-screen label for this seat ("P1", "P2", …). Set on spawn.
var label: String = "P1"
## The AIPlayer this seat currently controls (set by the match scene).
var controlled: Node = null

## The view of a penalty while it is on screen, or null. A stick and a mouse then go by that.
var head_on: PenaltyView = null

# Per-seat player-switching cycle (driven by the match scene): the current
# shortlist of switch targets, the cursor into it, and the lapse timer.
var switch_cycle: Array = []
var switch_index := 0
var switch_timer := 0.0

const DEADZONE := 0.2

# Gameplay action names this layer tracks. ui_* nav is left to the global Input
# (menus), and aim is read live (mouse / stick), so neither is listed here.
const _ACTIONS: Array[String] = [
	"pass", "shoot", "sprint", "solo", "tackle", "jockey",
	"switch_player", "pause", "goal", "team_press", "quick_attack", "quick_press", "quick_sit_back",
]

# Held state, edge-updated from device-filtered events; previous-frame snapshot
# for per-physics-frame "just pressed" edge detection (see end_frame).
var _pressed: Dictionary = {}
var _prev_pressed: Dictionary = {}
# Pressed since the last physics frame, so that a tap shorter than a frame still counts.
var _tapped: Dictionary = {}

# Right-stick flick latch (joypad seats) — see right_stick / flick gating.
var _rs_ready := true


func _ready() -> void:
	for a in _ACTIONS:
		_pressed[a] = false
		_prev_pressed[a] = false
		_tapped[a] = false
	# Snapshot the held state for edge detection AFTER every other node has read
	# its input this physics frame. A high priority makes this _physics_process
	# run last, so just_pressed() reads true for the whole frame regardless of the
	# order match_scene and the AIPlayers happen to process in.
	process_physics_priority = 1000


## Only handle events from this seat's own device. Keyboard/mouse events all
## belong to the keyboard seat; joypad events belong to the seat whose `device`
## matches. This is what keeps two pads from driving the same player.
func _owns_event(event: InputEvent) -> bool:
	if is_keyboard:
		return event is InputEventKey \
			or event is InputEventMouseButton \
			or event is InputEventMouseMotion
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return event.device == device
	return false


func _input(event: InputEvent) -> void:
	if any_device:
		follow_device(event)
	if not _owns_event(event):
		return
	for a in _ACTIONS:
		if event.is_action_pressed(a):
			# A trigger reports every small movement, so only the first of them is a press.
			_tapped[a] = _tapped[a] or not _pressed[a]
			_pressed[a] = true
		elif event.is_action_released(a):
			_pressed[a] = false


## Take over whichever device was used last.
func follow_device(event: InputEvent) -> void:
	var is_pad := event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	var is_key := event is InputEventKey or event is InputEventMouseButton
	if (is_pad and (is_keyboard or device != event.device)) or (is_key and not is_keyboard):
		release_all()
		is_keyboard = is_key
		device = event.device if is_pad else 0


## Carry on after a pause in which no input came: let go of what is no longer held, and take `event`, a press of
## `action` that ended the pause, as if it came now. `event` can be null.
func catch_up(event: InputEvent, action: String) -> void:
	for a in _ACTIONS:
		_pressed[a] = _pressed[a] and Input.is_action_pressed(a)
	if event != null and action in _ACTIONS:
		_pressed[action] = true
		_prev_pressed[action] = false
		_tapped[action] = true


## Leaving the window means missing buttons being let go.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not is_away:
		release_all()


## Forget every held button, because events were missed while the game was paused or in the
## background.
func release_all() -> void:
	for a in _ACTIONS:
		_pressed[a] = false
		_prev_pressed[a] = false
		_tapped[a] = false


## Snapshot the held state at the end of each physics frame (runs last — see the
## process_priority set in _ready) so just_pressed() reports a clean one-frame
## edge to every reader during the next frame.
func _physics_process(_delta: float) -> void:
	for a in _ACTIONS:
		_prev_pressed[a] = _pressed[a]
		_tapped[a] = false


## True while the action is held on this seat's device.
func pressed(action: String) -> bool:
	return _pressed.get(action, false) or _tapped.get(action, false)


## True on the physics frame this seat's device first pressed the action.
func just_pressed(action: String) -> bool:
	return _tapped.get(action, false) \
			or (_pressed.get(action, false) and not _prev_pressed.get(action, false))


## Normalised movement on the pitch for this seat (≤1 in length, zero inside the deadzone).
func move_vector() -> Vector2:
	return head_on.turned(_steered()) if head_on != null else _steered()


## The same as it is on screen.
func _steered() -> Vector2:
	if is_keyboard:
		var kx := _key_axis("move_right") - _key_axis("move_left")
		var ky := _key_axis("move_down") - _key_axis("move_up")
		return Vector2(kx, ky).limit_length(1.0)
	var v := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	if v.length() < DEADZONE:
		return Vector2.ZERO
	return v.limit_length(1.0)


## 1.0 if any keyboard key bound to `action` is held, else 0.0. Reads the action
## map (so rebinding still applies) but only the key events — never a joypad
## axis — so the keyboard seat stays isolated from the pads.
func _key_axis(action: String) -> float:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var kc: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
			if kc != 0 and Input.is_physical_key_pressed(kc):
				return 1.0
	return 0.0


## The spot on the pitch a mouse points at, as seen by `player`. Only for a seat with a mouse.
func aim_spot(player: CanvasItem) -> Vector2:
	if head_on != null:
		return head_on.aim_spot()
	# The cursor is over the drawn, tilted pitch, so find the spot on the pitch under it.
	return PitchProjection.unproject(player.get_global_mouse_position())


## Shake the controller, from 0 to 1 for each of its motors. Nothing for a keyboard.
func rumble(weak: float, strong: float, seconds: float) -> void:
	if not is_keyboard and not is_away:
		Input.start_joy_vibration(device, weak, strong, seconds)


## Right-stick vector for a joypad seat (zero for the keyboard seat — its switch
## uses the button only). Used by the match scene for the flick-to-switch.
func right_stick() -> Vector2:
	if is_keyboard:
		return Vector2.ZERO
	return Vector2(
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))


## Edge-triggered right-stick flick: returns a unit direction once when the stick
## is pushed past `on`, then re-arms only after it falls back below `off`. Mirrors
## the old single-player flick, now per-seat. Returns ZERO when no flick fires.
func flick(on: float, off: float) -> Vector2:
	var rs := right_stick()
	var mag := rs.length()
	if mag < off:
		_rs_ready = true
		return Vector2.ZERO
	if mag >= on and _rs_ready:
		_rs_ready = false
		return rs.normalized()
	return Vector2.ZERO
