class_name ControlBar
extends CenterContainer
## ControlBar — one line at the foot of the screen with what the person can press now, less what they have
## shown they know (see HintProgress). It only shows what it is told (see match_scene._update_control_bar), and nothing in the match depends on it.

const TEXT_SIZE := 22
const GAP := "   "
const BOTTOM := 12.0   # px from the bottom of the screen
const HEIGHT := 40.0
## A moment has to last this long to be shown, so that the line doesn't flicker as the ball changes hands.
const SETTLE := 0.12
const TRY_TIME := 1.0   # seconds a tackle or a catch has to win the ball

var _text := RichTextLabel.new()
var _shown := ControlGuide.Moment.NONE
var _is_keyboard := true
var _next := ControlGuide.Moment.NONE
var _waited := 0.0
var _was_held: Array[String] = []   # actions held a frame ago
var _tried := ""                    # done if they win the ball soon (ControlGuide.TO_WIN_THE_BALL) …
var _try_left := 0.0                # … in this many seconds


func _init() -> void:
	name = "ControlBar"
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_WIDE)
	offset_top = -BOTTOM - HEIGHT
	offset_bottom = -BOTTOM
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", HUD.backing())
	add_child(panel)
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.mouse_filter = MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	panel.add_child(_text)


## Show what can be pressed at `moment`. Call it every frame. `progress` is what they know, or null to show
## everything.
func follow(moment: ControlGuide.Moment, is_keyboard: bool, delta: float, progress: HintProgress = null) -> void:
	if moment != _next:
		_next = moment
		_waited = 0.0
	_waited += delta
	if (moment == _shown and is_keyboard == _is_keyboard) or _waited < SETTLE:
		return
	_shown = moment
	_is_keyboard = is_keyboard
	var hints := ControlGuide.AT[moment].filter(func(hint: String) -> bool:
		return progress == null or not progress.is_known(hint, is_keyboard))
	visible = not hints.is_empty()
	if visible:
		_text.text = ControlNames.fill_in(GAP.join(PackedStringArray(hints)), is_keyboard)
		if progress != null:
			for hint: String in hints:
				progress.note_seen(hint, is_keyboard)


## See what `seat` does of what the line says, or would say if it wasn't known. Call it every frame, before
## follow(), which changes the moment a little after the press that ends it.
func watch(seat: PlayerInput, progress: HintProgress, is_keyboard: bool, delta: float) -> void:
	var held: Array[String] = []
	for hint: String in ControlGuide.AT[_shown]:
		var action := hint.get_slice("}", 0).trim_prefix("{") if hint.begins_with("{") else ""
		if action == "" or not seat.pressed(action):
			continue
		held.append(action)
		if action in _was_held:
			continue
		if hint in ControlGuide.TO_WIN_THE_BALL:
			_tried = hint
			_try_left = TRY_TIME
		else:
			progress.note_done(hint, is_keyboard)
	_was_held = held
	_try_left -= delta
	if _tried != "" and _try_left > 0.0 and seat.controlled != null and (seat.controlled as AIPlayer).is_carrying:
		progress.note_done(_tried, is_keyboard)
		_tried = ""
