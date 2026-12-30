class_name CommentaryBar
extends CenterContainer
## CommentaryBar — one line of commentary low on the screen, with the colour of the team it is about beside
## it. PRESENTATION ONLY. It says what it is told (see Commentary), if there is room: a line stays long
## enough to be read unless something bigger happens, and small ones leave a rest between them.
##
## Times are real seconds whatever the speed of the match, because people read no faster.

const TEXT_SIZE := 26
const BOTTOM := 146.0      # px from the bottom of the screen: clear of the control bar, and of the power bar and its words
const HEIGHT := 44.0
const STRIPE := 8.0
const REACT := 0.35        # seconds before a line comes up, so that what happened is seen first
const LEAST := 1.8         # seconds a line has before another as big can take its place
const STAY := 1.5          # seconds a line stays, and more for each letter
const STAY_PER_LETTER := 0.045
const REST := 4.0          # seconds of quiet before a small line
const FADE := 0.2

## Which lines are said on this computer.
var level := GameSettings.Talk.ALL

var _panel := PanelContainer.new()
var _stripe := ColorRect.new()
var _text := Label.new()
var _weight := Commentary.Weight.SMALL
var _age := INF            # seconds the line has been up, below 0 before it is
var _stay := 0.0


func _init() -> void:
	name = "CommentaryBar"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_WIDE)
	offset_top = -BOTTOM - HEIGHT
	offset_bottom = -BOTTOM
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", HUD.backing())
	_panel.visible = false
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_stripe.custom_minimum_size.x = STRIPE
	row.add_child(_stripe)
	_text.add_theme_font_size_override("font_size", TEXT_SIZE)
	row.add_child(_text)


## Say `text`, with `colour` beside it. Returns false if there is no room for it.
func say(text: String, colour: Color, weight: Commentary.Weight) -> bool:
	if level == GameSettings.Talk.OFF or (level == GameSettings.Talk.BIG and weight != Commentary.Weight.BIG):
		return false
	var is_up := _age < _stay
	if is_up and weight != Commentary.Weight.BIG and (weight == Commentary.Weight.SMALL or weight < _weight
			or (weight == _weight and _age < LEAST)):
		return false
	if not is_up and weight == Commentary.Weight.SMALL and _age < _stay + REST:
		return false
	_text.text = text
	_stripe.color = colour
	_weight = weight
	_stay = STAY + STAY_PER_LETTER * text.length()
	_age = -REACT
	_panel.visible = false
	return true


## What is being said, or "".
func shown() -> String:
	return _text.text if _panel.visible else ""


## Nobody is commentating.
func silence() -> void:
	level = GameSettings.Talk.OFF
	_age = INF
	_panel.visible = false


func _process(delta: float) -> void:
	if _age == INF:
		return
	_age += delta / maxf(Engine.time_scale, 0.01)
	_panel.visible = _age >= 0.0 and _age < _stay
	_panel.modulate.a = clampf(minf(_age, _stay - _age) / FADE, 0.0, 1.0)
