class_name CastShadow
extends Node2D
## CastShadow — the shadow a person throws on the grass, in the shape of their figure. PRESENTATION
## ONLY. The sun throws one, and floodlights a faint one from each corner. MatchWeather says which;
## with no light there is none, only the soft patch at the feet that everybody has.

const _SILHOUETTE := preload("res://scenes/match/silhouette.gdshader")

## Where the shadow of something 1 px tall falls on screen, for each light.
static var falls: Array[Vector2] = []
static var darkness := 0.0

static var _material: ShaderMaterial = null

var _look: LookData
var _anim: StringName = &"idle"
var _direction := 0
var _frame := 0


func _init(look: LookData) -> void:
	_look = look


func _ready() -> void:
	z_index = -1   # on the grass, so it never lies over another player
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SILHOUETTE
	material = _material


func show_frame(anim: StringName, direction: int, frame: int) -> void:
	visible = not falls.is_empty()
	if not visible or (anim == _anim and direction == _direction and frame == _frame):
		return
	_anim      = anim
	_direction = direction
	_frame     = frame
	queue_redraw()


func _draw() -> void:
	var shade := Color(0.0, 0.02, 0.08, darkness)
	for fall in falls:
		draw_set_transform_matrix(Transform2D(Vector2.RIGHT, -fall, Vector2.ZERO))
		PlayerFrames.draw(self, _anim, _direction, _frame, _look, shade, shade)
