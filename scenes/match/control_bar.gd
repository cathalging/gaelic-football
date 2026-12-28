class_name ControlBar
extends CenterContainer
## ControlBar — one line at the foot of the screen with what the person can press now. It only shows
## what it is told (see match_scene._update_control_bar), and nothing in the match depends on it.

const TEXT_SIZE := 22
const GAP := "   "
const BOTTOM := 12.0   # px from the bottom of the screen
const HEIGHT := 40.0
## A moment has to last this long to be shown, so that the line doesn't flicker as the ball changes hands.
const SETTLE := 0.12

var _text := RichTextLabel.new()
var _shown := ControlGuide.Moment.NONE
var _is_keyboard := true
var _next := ControlGuide.Moment.NONE
var _waited := 0.0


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


## Show what can be pressed at `moment`. Call it every frame.
func follow(moment: ControlGuide.Moment, is_keyboard: bool, delta: float) -> void:
	if moment != _next:
		_next = moment
		_waited = 0.0
	_waited += delta
	if (moment == _shown and is_keyboard == _is_keyboard) or _waited < SETTLE:
		return
	_shown = moment
	_is_keyboard = is_keyboard
	visible = moment != ControlGuide.Moment.NONE
	if visible:
		_text.text = ControlNames.fill_in(GAP.join(PackedStringArray(ControlGuide.AT[moment])), is_keyboard)
