class_name PlayerFigure
extends Node2D
## PlayerFigure — one person on the pitch, in their own colours. PRESENTATION ONLY.
##
## Combines a LookData, a KitData and a shirt number with a frame from PlayerFrames. Place
## it at the feet, scaled for depth, and call show_frame() whenever the frame changes.

const _SHADER := preload("res://scenes/match/player_figure.gdshader")

# The palette column of each part's shadow, middle and highlight colours. For the first four
# these are the shader's own; the rest are the red values that part has in the body and hair
# sheets, from PALETTE in tools/sprites/render_player.py.
const _PRIMARY   := [0, 1, 2]
const _SECONDARY := [3, 4, 5]
const _SOCKS     := [6, 7, 8]
const _NUMBER    := [9, 10, 11]
const _OUTLINE   := [22]
const _BOOTS     := [30, 48, 74]
const _HAIR      := [52, 84, 112]
const _SHORTS    := [168, 228, 255]
const _SKIN      := [176, 226, 244]
const _HANDS     := [177, 227, 245]

# What the vertex colour tells the shader (see player_figure.gdshader).
const _BODY_SHEET := Color(0.0, 0.0, 0.0)
const _KIT_SHEET  := Color(0.5, 0.0, 0.0)

# Digits, 5 rows of 3 pixels. "1" is a single column, so that 10 to 19 fit across a back.
const _DIGITS: Array[Array] = [
	["###", "# #", "# #", "# #", "###"], ["#", "#", "#", "#", "#"],
	["###", "  #", "###", "#  ", "###"], ["###", "  #", " ##", "  #", "###"],
	["# #", "# #", "###", "  #", "  #"], ["###", "#  ", "###", "  #", "###"],
	["###", "#  ", "###", "# #", "###"], ["###", "  #", "  #", "  #", "  #"],
	["###", "# #", "###", "# #", "###"], ["###", "# #", "###", "  #", "###"],
]
const _NUMBER_HEIGHT := 5

var _look: LookData
var _material := ShaderMaterial.new()
var _number_width := 0
var _anim: StringName = &"idle"
var _direction := 0
var _frame := 0
var _held: Texture2D = null
var _held_at := Vector3.INF


## `number` 0 leaves the back of the jersey plain.
func _init(look: LookData, kit: KitData, number: int = 0) -> void:
	_look = look
	_material.shader = _SHADER
	material = _material
	_material.set_shader_parameter("palette", _palette(look, kit))
	_material.set_shader_parameter("pattern", kit.pattern)
	if number > 0:
		_set_number(number)


## `held` is a texture to draw in the hands, such as the ball, or null. `at` puts it somewhere else: x and y from
## the feet, and z = 1 for in front of the body.
func show_frame(anim: StringName, direction: int, frame: int, held: Texture2D = null, at := Vector3.INF) -> void:
	if anim == _anim and direction == _direction and frame == _frame and held == _held and at == _held_at:
		return
	_anim      = anim
	_direction = direction
	_frame     = frame
	_held      = held
	_held_at   = at
	_place_number()
	queue_redraw()


func _draw() -> void:
	var anchor := Vector3.ZERO
	if _held != null:
		anchor = _held_at if _held_at.is_finite() else PlayerFrames.ball_anchor(_anim, _direction, _frame)
		if anchor.z < 0.5:
			_draw_held(anchor)
	PlayerFrames.draw(self, _anim, _direction, _frame, _look, _BODY_SHEET, _KIT_SHEET)
	if _held != null and anchor.z >= 0.5:
		_draw_held(anchor)


func _draw_held(at: Vector3) -> void:
	var size := _held.get_size() * PlayerFrames.DRAW_SCALE   # same pixel size as the figure
	draw_texture_rect(_held, Rect2(Vector2(at.x, at.y) - size * 0.5, size), false)


# ── Shirt number ──────────────────────────────────────────────────────────────

func _set_number(number: int) -> void:
	var rows := PackedInt32Array()
	rows.resize(_NUMBER_HEIGHT)
	_number_width = -1
	for digit in str(number):
		var shape: Array = _DIGITS[digit.to_int()]
		_number_width += 1   # the gap between digits
		for y in _NUMBER_HEIGHT:
			var row: String = shape[y]
			for x in row.length():
				if row[x] == "#":
					rows[y] |= 1 << (_number_width + x)
		_number_width += (shape[0] as String).length()
	_material.set_shader_parameter("number_rows", rows)
	_material.set_shader_parameter("number_size", Vector2i(_number_width, _NUMBER_HEIGHT))
	_place_number()


func _place_number() -> void:
	if _number_width == 0:
		return
	var at: Vector3i = PlayerBodyAnchors.NUMBER[_anim][_direction * PlayerFrames.FRAME_COUNT + _frame]
	_material.set_shader_parameter("number_shown", at.z == 1)
	_material.set_shader_parameter("number_at", Vector2i(PlayerFrames.ORIGIN)
			+ Vector2i(at.x - _number_width / 2, at.y - _NUMBER_HEIGHT / 2))


# ── Colours ───────────────────────────────────────────────────────────────────

static func _palette(look: LookData, kit: KitData) -> ImageTexture:
	var image := Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	_put(image, _PRIMARY, kit.primary)
	_put(image, _SECONDARY, kit.secondary)
	_put(image, _SOCKS, kit.socks)
	_put(image, _BOOTS, look.boots)
	_put(image, _HAIR, look.hair_color)
	_put(image, _SHORTS, kit.shorts)
	_put(image, _SKIN, look.skin)
	_put(image, _HANDS, look.gloves if look.has_gloves else look.skin)
	image.set_pixel(_OUTLINE[0], 0, MatchSprites.OUTLINE)
	for column: int in _NUMBER:
		image.set_pixel(column, 0, _number_color(kit.primary))
	return ImageTexture.create_from_image(image)


## Fill a part's three columns with a colour's shadow, itself and its highlight.
static func _put(image: Image, columns: Array, color: Color) -> void:
	image.set_pixel(columns[0], 0, color * Color(0.74, 0.70, 0.74))
	image.set_pixel(columns[1], 0, color)
	image.set_pixel(columns[2], 0, color.lerp(Color.WHITE, 0.16))


static func _number_color(behind: Color) -> Color:
	return Appearance.BLACK if KitRules.color_gap(behind, Appearance.BLACK) \
			> KitRules.color_gap(behind, Appearance.WHITE) else Appearance.WHITE
