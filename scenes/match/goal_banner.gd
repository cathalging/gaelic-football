class_name GoalBanner
extends Control
## GoalBanner — "GOAL!" across the screen in the scoring team's colour, with the scorer and the score.
## PRESENTATION ONLY. It keeps to the top, clear of the celebrations in the middle of the screen.

const TOP := 116.0
const HEIGHT := 200.0
const EDGE := 10.0          # px of colour along the top and bottom
const SWEEP := 0.22         # seconds to come across the screen
const POP := 0.3            # … and for the word to land
const LEAVE := 0.2
const C_BAND := Color(0.05, 0.06, 0.10, 0.86)

var is_open := false

var _colour := Color.WHITE
var _sweep := 0.0           # share of the way across
var _word := Label.new()
var _line := Label.new()
var _tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	offset_top = TOP
	offset_bottom = TOP + HEIGHT
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	for label: Label in [_word, _line]:
		add_child(label)
		label.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.text = "GOAL!"
	_word.offset_top = -4.0
	_word.offset_bottom = -62.0
	_word.add_theme_font_size_override("font_size", 116)
	_word.add_theme_constant_override("outline_size", 22)
	_line.offset_top = HEIGHT - 62.0
	_line.offset_bottom = -EDGE
	_line.add_theme_font_size_override("font_size", 38)


func open(colour: Color, who: String, score: String) -> void:
	is_open = true
	_colour = colour
	_word.add_theme_color_override("font_color", colour)
	_line.text = "    ".join([who, score].filter(func(t: String) -> bool: return t != ""))
	visible = true
	modulate.a = 1.0
	_word.pivot_offset = Vector2(size.x, HEIGHT - 58.0) * 0.5
	_word.scale = Vector2.ONE * 2.2
	_word.modulate.a = 0.0
	_line.modulate.a = 0.0
	_start_tween()
	_tween.tween_method(_set_sweep, 0.0, 1.0, SWEEP)
	_tween.tween_property(_word, "modulate:a", 1.0, POP * 0.4)
	_tween.parallel().tween_property(_word, "scale", Vector2.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_line, "modulate:a", 1.0, 0.15)


func close() -> void:
	is_open = false
	_start_tween()
	_tween.tween_property(self, "modulate:a", 0.0, LEAVE)
	_tween.tween_callback(hide)


func _start_tween() -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()


func _set_sweep(share: float) -> void:
	_sweep = share
	queue_redraw()


func _draw() -> void:
	var wide := size.x * _sweep
	draw_rect(Rect2(0.0, 0.0, wide, HEIGHT), C_BAND)
	draw_rect(Rect2(0.0, 0.0, wide, EDGE), _colour)
	draw_rect(Rect2(size.x - wide, HEIGHT - EDGE, wide, EDGE), _colour)
