class_name PlayerLook
extends Control
## One player standing on their own, large, and turning around slowly: for screens about them.

const FILLS := 0.78            # how much of the height a player of average size takes up
const NARROWEST := 0.45        # width they need for each px of height
const CLOSE := 2.1             # how many times its own height a portrait's figure would be
const TURN_TIME := 1.6         # seconds facing each way
const FACING_DOWN := 2         # a PlayerFrames direction

## Only the head and shoulders, facing the front: a portrait.
@export var close_up := false

var _figure: PlayerFigure = null
var _height := 1.0             # as LookData.height
var _time := 0.0


func show_look(look: LookData, kit: KitData, number: int = 0) -> void:
	if _figure != null:
		_figure.queue_free()
	_figure = PlayerFigure.new(look, kit, number)
	_height = look.height
	add_child(_figure)
	_place()


func _ready() -> void:
	resized.connect(_place)
	clip_contents = close_up


func _process(delta: float) -> void:
	if _figure == null or not is_visible_in_tree():
		return
	_time += delta
	_figure.show_frame(&"idle", FACING_DOWN if close_up \
			else (FACING_DOWN + int(_time / TURN_TIME)) % PlayerFrames.DIRECTIONS,
			int(_time * PlayerAnimator.IDLE_FPS) % PlayerFrames.FRAME_COUNT)


## The feet go near the bottom, in the middle.
func _place() -> void:
	if _figure != null and close_up:
		_figure.scale = Vector2.ONE * size.y * CLOSE / PlayerVisual.SPRITE_HEIGHT
		_figure.position = Vector2(size.x * 0.5, size.y * CLOSE)
	elif _figure != null:
		var tall := minf(size.y * FILLS, size.x / NARROWEST)
		_figure.scale = Vector2.ONE * tall / PlayerVisual.SPRITE_HEIGHT * _height
		_figure.position = Vector2(size.x * 0.5, size.y * 0.92)
