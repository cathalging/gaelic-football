class_name PlayerGlow
extends Node2D
## PlayerGlow — a bright outline around a player, drawn behind their figure. PRESENTATION
## ONLY. PlayerVisual owns one and calls show_frame() with the figure's current frame.

const _SILHOUETTE := preload("res://scenes/match/silhouette.gdshader")

static var _material: ShaderMaterial = null

var _color := Color.TRANSPARENT
var _width := 0.0            # outline thickness in art pixels
var _anim: StringName = &"idle"
var _direction := 0
var _frame := 0
var _look: LookData


func _init(look: LookData) -> void:
	_look = look


func _ready() -> void:
	show_behind_parent = true
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SILHOUETTE
	material = _material


## Outline this frame, `width` art pixels thick. A transparent colour hides the glow.
func show_frame(color: Color, width: float, anim: StringName, direction: int, frame: int) -> void:
	visible = color.a > 0.0
	if not visible:
		return
	_color     = color
	_width     = width
	_anim      = anim
	_direction = direction
	_frame     = frame
	queue_redraw()


func _draw() -> void:
	var step := _width * PlayerFrames.DRAW_SCALE
	for i in 8:
		draw_set_transform(Vector2.RIGHT.rotated(i * TAU / 8.0) * step)
		PlayerFrames.draw(self, _anim, _direction, _frame, _look, _color, _color)
