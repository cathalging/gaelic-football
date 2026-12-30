class_name MatchSprites
extends RefCounted
## The pixel-art textures of the match ball, the referee's cards and the cup, and the material pixel art is drawn with —
## PRESENTATION ONLY.
##
## The ball is generated once per size and shared. To swap in finished art, assign a
## `Texture2D` to `Ball.sprite` before it draws. Players come from sprite sheets instead
## (see PlayerFrames).

const OUTLINE     := Color8(22, 20, 30)      # the same outline the players have
const BALL_LIGHT  := Color8(255, 250, 232)
const BALL_MID    := Color8(236, 220, 184)
const BALL_SHADOW := Color8(190, 160, 118)
const BALL_SEAM   := Color8(134, 92, 56)

## Ball sizes in art pixels, outline included. In flight it has to stand out; in the hands
## it is drawn smaller.
const FLYING_SIZE := 13
const HELD_SIZE   := 9

const _PIXEL_ART := preload("res://scenes/match/pixel_art.gdshader")

# The cup for winning a competition: # outline, o silver, + highlight, - shadow, b its base.
const _CUP: Array[String] = [
	"  #########  ",
	" #+++oooo--# ",
	"###+ooooo-###",
	"# #+ooooo-# #",
	"# #+ooooo-# #",
	" ###+ooo-### ",
	"   #+oo-#    ",
	"    #oo#     ",
	"    #o-#     ",
	"   #+oo-#    ",
	"  #bbbbbb#   ",
	"  ########   ",
]
const _CUP_COLOURS := {"#": OUTLINE, "o": Color8(196, 204, 220), "+": Color8(248, 250, 255),
		"-": Color8(136, 146, 172), "b": Color8(96, 62, 40)}

# What a band plays: a drum with white cords, and a brass horn.
const _DRUM: Array[String] = [
	" ####### ",
	"#wwwwwww#",
	"#yyyyyyy#",
	"#rwrrrwr#",
	"#rrwrwrr#",
	"#rrrwrrr#",
	"#yyyyyyy#",
	" ####### ",
]
const _HORN: Array[String] = [
	"   ### ",
	"  #yyy#",
	"###yhy#",
	"#yyyyy#",
	"#y#yhy#",
	"#yyyyy#",
	" ##### ",
]
const _BAND_COLOURS := {"#": OUTLINE, "w": Color8(240, 240, 236), "r": Color8(196, 44, 48),
		"y": Color8(236, 184, 64), "h": Color8(255, 236, 160)}

const _CARD_SIZE := Vector2i(7, 9)   # outline included

static var _cards: Dictionary = {}   # Color → ImageTexture
static var _card_icons: Dictionary = {}   # the same
static var _cup: ImageTexture = null
static var _instruments: Array[ImageTexture] = []
static var _balls: Dictionary = {}   # size in px → ImageTexture
static var _material: ShaderMaterial = null


## The ball on its own, in flight or loose.
static func ball() -> ImageTexture:
	return _ball_of(FLYING_SIZE)


## The ball in a player's hands.
static func held_ball() -> ImageTexture:
	return _ball_of(HELD_SIZE)


## A card for the referee to hold up.
static func card(color: Color) -> ImageTexture:
	if not _cards.has(color):
		var img := Image.create_empty(_CARD_SIZE.x, _CARD_SIZE.y, false, Image.FORMAT_RGBA8)
		img.fill(OUTLINE)
		img.fill_rect(Rect2i(Vector2i.ONE, _CARD_SIZE - Vector2i(2, 2)), color)
		_cards[color] = ImageTexture.create_from_image(img)
	return _cards[color]


## A card for a list, with a light edge so that a black one shows on a dark panel.
static func card_icon(color: Color) -> ImageTexture:
	if not _card_icons.has(color):
		var img := Image.create_empty(14, 18, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		img.fill_rect(Rect2i(2, 2, 10, 14), color)
		_card_icons[color] = ImageTexture.create_from_image(img)
	return _card_icons[color]


## The cup, for a captain to lift.
static func cup() -> ImageTexture:
	if _cup == null:
		_cup = _picture(_CUP, _CUP_COLOURS)
	return _cup


static func drum() -> ImageTexture:
	return _instrument(0)


static func horn() -> ImageTexture:
	return _instrument(1)


static func _instrument(which: int) -> ImageTexture:
	if _instruments.is_empty():
		_instruments = [_picture(_DRUM, _BAND_COLOURS), _picture(_HORN, _BAND_COLOURS)]
	return _instruments[which]


## A picture from rows of characters, with a colour for each.
static func _picture(rows: Array[String], colours: Dictionary) -> ImageTexture:
	var img := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != " ":
				img.set_pixel(x, y, colours[rows[y][x]])
	return ImageTexture.create_from_image(img)


## Shared material that keeps pixel art crisp when it is scaled or turned.
static func pixel_art_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _PIXEL_ART
	return _material


static func _ball_of(size: int) -> ImageTexture:
	if not _balls.has(size):
		_balls[size] = _build_ball(size)
	return _balls[size]


## An outlined ball in three flat tones, lit from the top left, with one bowed panel seam
## each way.
static func _build_ball(size: int) -> ImageTexture:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var p := (Vector2(x + 0.5, y + 0.5) - Vector2(r, r)) / r   # −1 … 1 across the ball
			if p.length() > 1.0:
				continue
			var col := BALL_MID
			var lit := -(p.x + p.y)
			if p.length() > 1.0 - 0.9 / r:
				col = OUTLINE
			elif _on_seam(p, r):
				col = BALL_SEAM
			elif lit > 0.45:
				col = BALL_LIGHT
			elif lit < -0.5:
				col = BALL_SHADOW
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _on_seam(p: Vector2, r: float) -> bool:
	var half_px := 0.5 / r
	return absf(p.x - 0.35 * (1.0 - p.y * p.y) + 0.1) < half_px \
			or absf(p.y - 0.35 * (1.0 - p.x * p.x) + 0.1) < half_px
