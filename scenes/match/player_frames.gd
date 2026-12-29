class_name PlayerFrames
extends RefCounted
## PlayerFrames — the player's sprite sheets and the layout they share. PRESENTATION ONLY.
##
## THE FRAME CONTRACT. Replacement art from any tool drops in with no code changes as long
## as it keeps this layout (tools/sprites/render_player.py renders the current sheets):
##   • three sheets per animation in assets/sprites/player/: `<name>.png` for the bald body,
##     `<name>_kit.png` for the jersey and socks, `<name>_hair.png` for hair and beards;
##   • FRAME × FRAME px a frame, columns = frames 0..FRAME_COUNT-1;
##   • rows = the DIRECTIONS facings, clockwise on screen from facing right, repeated for
##     each LookData.Build (ref_* sheets have only the first set, the standard build);
##   • the ground point between the feet at pixel ORIGIN of every frame;
##   • hair frames are HAIR_FRAME px, centred on PlayerBodyAnchors.HEAD, with the rows
##     repeated for each LookData.Hair after BALD and then for the beard.
## The sheets' colours are stand-ins and the kit is data, both turned into each player's own
## colours by player_figure.gdshader. Draw people with PlayerFigure, not from here.
## Where the held ball sits in each frame comes from PlayerBallAnchors.

const FRAME       := 48
const FRAME_COUNT := 8
const DIRECTIONS  := 8
const HAIR_FRAME  := 24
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
	&"celebrate", &"dejected", &"applaud", &"lift", &"walk", &"march",
	&"dive_left", &"dive_right", &"dive_high_left", &"dive_high_right", &"block",
	&"stagger_forward", &"stagger_back",
]

# Loaded sheets, animation → [body, kit, hair]. Shared by every player.
static var _sheets: Dictionary = {}


## Draw one frame of someone with this look, with the ground point at the canvas item's
## current origin. The colours are passed to the canvas item's shader as they are.
static func draw(canvas: CanvasItem, anim: StringName, direction: int, frame: int, look: LookData,
		body_color: Color, kit_color: Color) -> void:
	var sheets := _sheets_for(anim)
	var set_row := look.build * DIRECTIONS if sheets[0].get_height() > DIRECTIONS * FRAME else 0
	var source := Rect2(frame * FRAME, (set_row + direction) * FRAME, FRAME, FRAME)
	var target := Rect2(-ORIGIN * DRAW_SCALE, Vector2(FRAME, FRAME) * DRAW_SCALE)
	canvas.draw_texture_rect_region(sheets[0], target, source, body_color)
	canvas.draw_texture_rect_region(sheets[1], target, source, kit_color)

	var head: Vector2i = PlayerBodyAnchors.HEAD[anim][direction * FRAME_COUNT + frame]
	target = Rect2((Vector2(head) - Vector2.ONE * HAIR_FRAME * 0.5) * DRAW_SCALE,
			Vector2.ONE * HAIR_FRAME * DRAW_SCALE)
	if look.has_beard:
		_draw_hair(canvas, sheets[2], LookData.Hair.size() - 1, direction, frame, target, body_color)
	if look.hair != LookData.Hair.BALD:
		_draw_hair(canvas, sheets[2], look.hair - 1, direction, frame, target, body_color)


static func _draw_hair(canvas: CanvasItem, sheet: Texture2D, style: int, direction: int, frame: int,
		target: Rect2, color: Color) -> void:
	var source := Rect2(frame * HAIR_FRAME, (style * DIRECTIONS + direction) * HAIR_FRAME, HAIR_FRAME, HAIR_FRAME)
	canvas.draw_texture_rect_region(sheet, target, source, color)


## Where the held ball sits in a frame: x/y in world px from the feet, z = 1 if it is in
## front of the body and 0 if the body hides it. An animation drawn without a ball, such as
## the tackle that has just won it, uses the plain carrying position.
static func ball_anchor(anim: StringName, direction: int, frame: int) -> Vector3:
	var anchors: Array = PlayerBallAnchors.ANCHORS.get(anim, PlayerBallAnchors.ANCHORS[&"carry"])
	var a: Vector3 = anchors[direction * FRAME_COUNT + frame]
	return Vector3(a.x * DRAW_SCALE, a.y * DRAW_SCALE, a.z)


## Load every sheet now, so that nothing waits for one the first time somebody dives or is fouled.
static func load_all() -> void:
	for anim in ANIMATIONS + MatchOfficial.ANIMATIONS:
		_sheets_for(anim)


static func _sheets_for(anim: StringName) -> Array:
	if not _sheets.has(anim):
		_sheets[anim] = [load(SHEET_DIR + anim + ".png"), load(SHEET_DIR + anim + "_kit.png"),
				load(SHEET_DIR + anim + "_hair.png")]
	return _sheets[anim]
