class_name ControlNames
extends RefCounted
## ControlNames — what to call each control in a sentence, on the keyboard or a controller.
## Read from the input map, so that changing a binding changes the words.

const MOUSE_BUTTONS := {
	MOUSE_BUTTON_LEFT: "left click", MOUSE_BUTTON_RIGHT: "right click", MOUSE_BUTTON_MIDDLE: "middle click",
}
const PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "left bumper", JOY_BUTTON_RIGHT_SHOULDER: "right bumper",
	JOY_BUTTON_START: "Start", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
## Controls stand out from the words around them in this colour.
const COLOUR := Color8(255, 200, 60)
const PAD_AXES := {JOY_AXIS_TRIGGER_LEFT: "left trigger", JOY_AXIS_TRIGGER_RIGHT: "right trigger"}
const _ACTIONS: Array[String] = [
	"pass", "shoot", "sprint", "solo", "tackle", "jockey", "switch_player", "pause", "goal", "team_press",
	"quick_attack", "quick_press", "quick_sit_back", "ui_accept",
]


## `text` with each action in braces, such as {tackle}, replaced by its control. {move},
## {aim} and {aim_at} (somebody) work too, and {line_up} for aiming a shot. `colour` marks the controls with BBCode.
static func fill_in(text: String, is_keyboard: bool, colour := true) -> String:
	var names := {
		"move": "WASD" if is_keyboard else "the left stick",
		"line_up": "Aim with the mouse" if is_keyboard else "The stick then moves your aim up and down the goal",
		"aim": "Aim with the mouse" if is_keyboard else "Face the way you want to aim",
		"aim_at": "Point the mouse at" if is_keyboard else "Face",
	}
	for action in _ACTIONS:
		names[action] = ("[color=#%s]%%s[/color]" % COLOUR.to_html(false) if colour else "%s") % of(action, is_keyboard)
	return text.format(names)


## The control for `action`: "F", "left click", "right bumper".
static func of(action: String, is_keyboard: bool) -> String:
	for event in InputMap.action_get_events(action):
		if is_keyboard and event is InputEventKey:
			var key := event as InputEventKey
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return "Esc" if code == KEY_ESCAPE else OS.get_keycode_string(code)
		if is_keyboard and event is InputEventMouseButton:
			return MOUSE_BUTTONS.get((event as InputEventMouseButton).button_index, "mouse")
		if not is_keyboard and event is InputEventJoypadButton:
			return PAD_BUTTONS.get((event as InputEventJoypadButton).button_index, "a button")
		if not is_keyboard and event is InputEventJoypadMotion:
			return PAD_AXES.get((event as InputEventJoypadMotion).axis, "the stick")
	return action
