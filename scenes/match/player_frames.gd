class_name PlayerFrames
extends RefCounted
## PlayerFrames — the player's sprite sheets and the layout they share. PRESENTATION ONLY.
##
## THE FRAME CONTRACT. Replacement art from any tool drops in with no code changes as long
## as it keeps this layout (tools/sprites/render_player.py renders the current sheets):
##   • one pair of sheets per animation in assets/sprites/player/: `<name>.png` for the
##     body, `<name>_kit.png` for the jersey and socks in greys, tinted per team here;
##   • FRAME × FRAME px a frame, columns = frames 0..FRAME_COUNT-1;
##   • rows = the DIRECTIONS facings, clockwise on screen from facing right;
##   • the ground point between the feet at pixel ORIGIN of every frame.
## The art is pixel art at its real size, so draw it through pixel_art.gdshader, which keeps
## the pixels crisp while the camera scales and turns them.
## Where the held ball sits in each frame comes from PlayerBallAnchors.

const FRAME       := 48
const FRAME_COUNT := 8
const DIRECTIONS  := 8
const ORIGIN      := Vector2(24.0, 37.0)
## Height of a standing player inside a frame, in frame px.
const FIGURE_HEIGHT := 31.0
## World px drawn per frame px. To resize players, change PlayerVisual.SPRITE_HEIGHT.
const DRAW_SCALE  := PlayerVisual.SPRITE_HEIGHT / FIGURE_HEIGHT

const SHEET_DIR := "res://assets/sprites/player/"
## Every animation. The order is only used to pack a pose into an int for the goal replay.
const ANIMATIONS: Array[StringName] = [
	&"idle", &"run", &"carry", &"carry_run", &"solo", &"bounce", &"kick", &"hand_pass",
	&"catch", &"pickup", &"tackle", &"jockey", &"stunned",
	&"knocked_forward", &"knocked_back",
]

# Loaded sheets, animation → [body, kit]. Shared by every player.
static var _sheets: Dictionary = {}


## Draw one frame on `canvas`, with the ground point at the canvas item's current origin.
static func draw(canvas: CanvasItem, anim: StringName, direction: int, frame: int, kit: Color) -> void:
	var source := Rect2(frame * FRAME, direction * FRAME, FRAME, FRAME)
	var target := Rect2(-ORIGIN * DRAW_SCALE, Vector2(FRAME, FRAME) * DRAW_SCALE)
	var sheets := _sheets_for(anim)
	canvas.draw_texture_rect_region(sheets[0], target, source)
	canvas.draw_texture_rect_region(sheets[1], target, source, kit)


## Draw one frame's shape in a single colour, for a canvas item using silhouette.gdshader.
static func draw_silhouette(canvas: CanvasItem, anim: StringName, direction: int, frame: int, color: Color) -> void:
	var source := Rect2(frame * FRAME, direction * FRAME, FRAME, FRAME)
	var target := Rect2(-ORIGIN * DRAW_SCALE, Vector2(FRAME, FRAME) * DRAW_SCALE)
	for sheet in _sheets_for(anim):
		canvas.draw_texture_rect_region(sheet, target, source, color)


## Where the held ball sits in a frame: x/y in world px from the feet, z = 1 if it is in
## front of the body and 0 if the body hides it. An animation drawn without a ball, such as
## the tackle that has just won it, uses the plain carrying position.
static func ball_anchor(anim: StringName, direction: int, frame: int) -> Vector3:
	var anchors: Array = PlayerBallAnchors.ANCHORS.get(anim, PlayerBallAnchors.ANCHORS[&"carry"])
	var a: Vector3 = anchors[direction * FRAME_COUNT + frame]
	return Vector3(a.x * DRAW_SCALE, a.y * DRAW_SCALE, a.z)


static func _sheets_for(anim: StringName) -> Array:
	if not _sheets.has(anim):
		_sheets[anim] = [load(SHEET_DIR + anim + ".png"), load(SHEET_DIR + anim + "_kit.png")]
	return _sheets[anim]
