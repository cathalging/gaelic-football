class_name FirstUse
extends Node2D
## FirstUse — draws one of each kind of thing a match can show, under everything else as it opens, and
## goes. PRESENTATION ONLY. A graphics card gets ready for each kind the first time it is drawn, which can
## hold up a frame, and otherwise that would be in the middle of the first tackle or the first dive.
##
## Something drawn with a shader or a style of its own needs a line in _ready().

const FRAMES := 3
const SIZE := Rect2(0.0, 0.0, 20.0, 20.0)

var _left := FRAMES


func _ready() -> void:
	z_index = RenderingServer.CANVAS_ITEM_Z_MIN
	_show(null, func(on: CanvasItem) -> void:
		on.draw_texture_rect(MatchSprites.held_ball(), SIZE, false)
		on.draw_arc(Vector2.ZERO, 10.0, 0.0, TAU, 12, Color.WHITE, 2.0, true)
		on.draw_style_box(HUD.backing(), SIZE)
		on.draw_style_box(ThemeDB.get_project_theme().get_stylebox(&"panel", &"Panel"), SIZE))
	_show(MatchSprites.pixel_art_material(), func(on: CanvasItem) -> void:
		on.draw_rect(SIZE, Color.WHITE)
		on.draw_texture_rect(MatchSprites.held_ball(), SIZE, false))
	var glow := PlayerGlow.new(LookData.new())
	add_child(glow)
	var bar := ProgressBar.new()
	bar.size = Vector2(100.0, 20.0)
	bar.value = 50.0
	add_child(bar)
	glow.show_frame(Color.WHITE, PlayerVisual.GLOW_WIDTH, &"idle", 0, 0)


func _show(with: Material, paint: Callable) -> void:
	var node := Node2D.new()
	node.material = with
	node.draw.connect(paint.bind(node))
	add_child(node)


func _process(_delta: float) -> void:
	_left -= 1
	if _left < 0:
		queue_free()
