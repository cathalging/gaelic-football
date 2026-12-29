class_name PixelLayer
extends Node2D
## PixelLayer — turns ordinary drawing code into pixel art. PRESENTATION ONLY.
##
## Whatever `paint` draws (in normal canvas coordinates) is rendered once into a small
## texture with one texel per art pixel, then shown enlarged through pixel_art.gdshader.
## So the pitch, stands and goals are drawn from the live pitch geometry, share the
## players' pixel size, and cost one textured quad a frame. Changing the pitch size, the
## projection or the player size needs no new art.

## Canvas px per art pixel: the same as a player at the near touchline.
const PIXEL := PlayerFrames.DRAW_SCALE
## Slices that repaint_in_slices() paints it in, one a frame, so that no frame has the whole of it to do.
const SLICES := 24

var _area := Rect2()
var _paint := Callable()
var _view: SubViewport = null
var _painter := Node2D.new()
var _window := Control.new()   # what of it is painted now
var _slice := SLICES
var _asked := -1               # how many pictures the game had drawn when it was last to be painted


## `area` is the canvas area to cover. `paint` takes the CanvasItem to draw on, plus this
## layer's snap origin through snapped_px() if it wants to line up with the pixel grid.
func _init(area: Rect2, paint: Callable) -> void:
	_area  = Rect2(snapped_px(area.position), Vector2.ZERO)
	_area.end = snapped_px(area.end) + Vector2(PIXEL, PIXEL)
	_paint = paint
	material = MatchSprites.pixel_art_material()


## Move a canvas point to the corner of the art pixel it falls in.
static func snapped_px(p: Vector2) -> Vector2:
	return (p / PIXEL).floor() * PIXEL


func _ready() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i((_area.size / PIXEL).round())
	_view.transparent_bg = true
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_painter.scale    = Vector2.ONE / PIXEL
	_painter.position = -_area.position / PIXEL
	_painter.draw.connect(_paint.bind(_painter))
	_window.size = _view.size
	_window.clip_contents = true
	_window.add_child(_painter)
	_view.add_child(_window)
	_asked = Engine.get_frames_drawn()
	add_child(_view)
	set_process(false)


## Paint it again, after something the painter uses has changed. `is_moved` if it now draws in other
## places, and not only from a texture with something else in it.
func repaint(is_moved := false) -> void:
	if is_moved:
		_painter.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_asked = Engine.get_frames_drawn()


## The same a slice at a time, from left to right. Only for a painter that fills the whole area with solid
## colour, as each slice goes over what was there.
func repaint_in_slices() -> void:
	_slice = 0
	set_process(true)


func _process(_delta: float) -> void:
	if Engine.get_frames_drawn() != _asked:   # nothing is painted while the window is hidden, so wait
		_paint_slice()


func _paint_slice() -> void:
	_view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	var from := _view.size.x * _slice / SLICES
	_window.position.x = from
	_window.size.x = _view.size.x * (_slice + 1) / SLICES - from
	_painter.position.x = -_area.position.x / PIXEL - from
	repaint()
	_slice += 1
	set_process(_slice < SLICES)


func _draw() -> void:
	draw_texture_rect(_view.get_texture(), _area, false)


# ── Pixel drawing helpers for painters ────────────────────────────────────────

## A line `width` art pixels across, stepped pixel by pixel so it has no soft edges.
static func line(on: CanvasItem, a: Vector2, b: Vector2, colour: Color, width: int = 1) -> void:
	var from := (a / PIXEL).floor()
	var to   := (b / PIXEL).floor()
	var steps := int(maxf(absf(to.x - from.x), absf(to.y - from.y)))
	var offset := Vector2.ONE * floorf(width * 0.5)
	for i in steps + 1:
		var p := from.lerp(to, float(i) / maxf(steps, 1.0)).round() - offset
		on.draw_rect(Rect2(p * PIXEL, Vector2.ONE * width * PIXEL), colour)
