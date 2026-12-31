class_name KickPreview
extends Node2D
## KickPreview — shows where the ball is going: a dotted path, a marker where it lands and
## a ring under the teammate likely to gather it. PRESENTATION ONLY.
##
## Before a kick it follows the kick the player would make right now; in flight it marks
## where the ball will come down. match_scene hands it a KickForecast, so nothing here
## knows how far a kick goes.
##
## Marks on the grass are drawn here, under the players. The path through the air is drawn
## by a child, over them.

const PIXEL := PlayerFrames.DRAW_SCALE   # one art pixel, the same size as the players'

const C_FLIGHT   := Color(1.0, 0.97, 0.88)   # a ball in flight belongs to nobody yet
const C_LOST     := Color(1.0, 0.36, 0.28)   # an opponent gets there first, or it goes out
const C_DROP     := Color(1.0, 0.86, 0.20)   # where a ball to be won in the air lands
const C_OURS     := Color(0.36, 0.90, 0.40)   # … with somebody at this computer the better placed for it
const C_TWO      := Color(1.0, 0.62, 0.16)   # over the bar for two, like the umpire's orange flag
const IDLE_ALPHA := 0.7                      # the hand pass on offer before pass is pressed

const DOT_SPACING := 26.0   # world px between dots, so more dots means farther
const DOT_SIZE    := 3      # art px
const ROLL_DOT    := 2      # art px
const DROP_SPACING := 9.0   # world px between the dots below a shot's ring
const TWO_ABOVE   := 44.0   # screen px the 2 stands above a two-pointer's ring
const AIR_Z       := 5      # over the players and goals

# Rings on the grass, in art pixels.
const LANDING_RING  := Vector2i(31, 17)
const RECEIVER_RING := Vector2i(27, 15)

# Marks as art pixels: # is tinted, o is the dark outline.
const _CROSS: Array[String] = [
	".oooo...................oooo.",
	"o####oo...............oo####o",
	".oo####oo...........oo####oo.",
	"...oo####oo.......oo####oo...",
	".....oo####oo...oo####oo.....",
	".......oo####ooo####oo.......",
	".........oo#######oo.........",
	".......oo####ooo####oo.......",
	".....oo####oo...oo####oo.....",
	"...oo####oo.......oo####oo...",
	".oo####oo...........oo####oo.",
	"o####oo...............oo####o",
	".oooo...................oooo.",
]
# Four arrows pointing at the spot where a high ball lands.
const _DROP: Array[String] = [
	".............ooooooooo.............",
	".............o#######o.............",
	"..............o#####o..............",
	"...............o###o...............",
	"................o#o................",
	".................o.................",
	"ooo.............................ooo",
	"o##oo.........................oo##o",
	"o####oo.........ooo.........oo####o",
	"o######o.......o###o.......o######o",
	"o####oo.........ooo.........oo####o",
	"o##oo.........................oo##o",
	"ooo.............................ooo",
	".................o.................",
	"................o#o................",
	"...............o###o...............",
	"..............o#####o..............",
	".............o#######o.............",
	".............ooooooooo.............",
]
const _ARROW: Array[String] = [
	"ooooooooooo",
	"o#########o",
	".o#######o.",
	"..o#####o..",
	"...o###o...",
	"....o#o....",
	".....o.....",
]

const _TWO: Array[String] = [
	".ooooooo.",
	"oo#####oo",
	"o##ooo##o",
	"ooo.oo##o",
	"..ooo##oo",
	".oo##ooo.",
	"oo##ooooo",
	"o#######o",
	"ooooooooo",
]

static var _textures: Dictionary = {}   # mark name → ImageTexture

var _forecast: KickForecast = null
var _receiver: AIPlayer = null
var _colour := C_FLIGHT
var _spread := 0.0
var _lost := false
var _is_two := false
var _show_path := false
var _is_high := false
var _favour := 0
var _air: Node2D = null


func _ready() -> void:
	z_index = -1   # on the grass: level with the pitch, and later in the tree
	material = MatchSprites.pixel_art_material()
	_air = Node2D.new()
	_air.z_as_relative = false
	_air.z_index = AIR_Z
	_air.material = material
	_air.draw.connect(_draw_air)
	add_child(_air)


## Show a kick that has not been made yet. `colour` is the kicking seat's, `receiver` the
## teammate likely to gather it (or null), `lost` that the other side would. `spread` is a
## kick's aim error in radians either way. `committed` is false while no button is down.
## `is_two` is whether it would be worth two over the bar. All of it moves with `kicker` as they are drawn.
func show_kick(forecast: KickForecast, colour: Color, receiver: AIPlayer, lost: bool,
		spread: float, committed: bool, is_two: bool, kicker: AIPlayer) -> void:
	_set_marks(forecast, C_LOST if lost else colour, receiver, lost, spread, is_two)
	position = PitchProjection.ground(kicker.drawn_spot()) - PitchProjection.ground(kicker.global_position)
	_show_path = true
	modulate.a = 1.0 if committed else IDLE_ALPHA


## Show where a ball already in the air will come down. Red if it is a shot going wide.
## `is_high` is for one to be won in the air, whose spot has a mark unlike the rings on the players
## going for it (see PlayerVisual). `favour` is 1 while we are better placed for that one, which turns the mark
## green, and -1 while they are, which turns it red.
func show_flight(forecast: KickForecast, is_high: bool, is_two: bool, favour := 0) -> void:
	var wide := forecast.result == KickForecast.WIDE
	_set_marks(forecast, C_LOST if wide else C_FLIGHT, null, wide, 0.0, is_two)
	_is_high = is_high
	_favour = favour
	_show_path = false
	modulate.a = 1.0


## The kick being aimed, for the PenaltyView to show in its own way, or null.
func kick_shown() -> KickForecast:
	return _forecast if _show_path else null


func colour_shown() -> Color:
	return Color(_colour, modulate.a)


func spread_shown() -> float:
	return _spread


## Hide everything.
func clear() -> void:
	if _forecast != null:
		_set_marks(null, C_FLIGHT, null, false, 0.0, false)


func _set_marks(forecast: KickForecast, colour: Color, receiver: AIPlayer, lost: bool,
		spread: float, is_two: bool) -> void:
	_forecast = forecast
	_is_two   = is_two and forecast != null and forecast.result == KickForecast.POINT
	_colour   = colour
	_receiver = receiver
	_lost     = lost
	_spread   = spread
	_is_high = false
	position = Vector2.ZERO
	queue_redraw()
	_air.queue_redraw()


func _draw() -> void:
	if _forecast == null:
		return
	if _show_path:
		_draw_roll()
		if _spread > 0.0:
			_draw_spread()
	if _forecast.landing_height <= 0.0 or _lost:
		var is_drop := _is_high and not _lost
		_stamp(self, &"cross" if _lost else &"drop" if is_drop else &"landing", _forecast.landing, 0.0,
				_colour if not is_drop else C_DROP if _favour == 0 else C_OURS if _favour > 0 else C_LOST)
	if _receiver != null:
		_stamp(self, &"receiver", _receiver.drawn_spot(), 0.0, _colour, position)


## Small dots from the landing spot to where the ball stops rolling.
func _draw_roll() -> void:
	var last := _forecast.landing
	for p in _forecast.roll:
		if p.distance_to(last) >= DOT_SPACING:
			last = p
			_dot(self, PitchProjection.ground(p), PitchProjection.scale_at(p.y), ROLL_DOT)


## Dots either side of where a kick ends, covering where its aim error can put it.
func _draw_spread() -> void:
	var start := _forecast.flight[0]
	var from := Vector2(start.x, start.y)
	var line := _forecast.landing - from
	var steps := int(line.length() * _spread / DOT_SPACING) + 1
	for i in range(-steps, steps + 1):
		if i != 0:
			var p := from + line.rotated(_spread * i / steps)
			_dot(self, PitchProjection.at_height(p, _forecast.landing_height),
					PitchProjection.scale_at(p.y), DOT_SIZE)


func _draw_air() -> void:
	if _forecast == null:
		return
	if _show_path:
		var last := Vector2(_forecast.flight[0].x, _forecast.flight[0].y)
		for step in _forecast.flight:
			var p := Vector2(step.x, step.y)
			# Leave the landing marker itself clear.
			if p.distance_to(last) >= DOT_SPACING and p.distance_to(_forecast.landing) > DOT_SPACING:
				last = p
				_dot(_air, PitchProjection.at_height(p, step.z), PitchProjection.scale_at(p.y), DOT_SIZE)
	# A shot that reaches the end line is marked at the height it crosses. In a tilted view that
	# alone can look inside the posts when it isn't, so dots drop to the spot below it.
	if _forecast.landing_height > 0.0 and (not _lost or _forecast.result != &""):
		var z := DROP_SPACING * 0.5
		while _forecast.result != &"" and z < _forecast.landing_height - DROP_SPACING:
			_dot(_air, PitchProjection.at_height(_forecast.landing, z),
					PitchProjection.scale_at(_forecast.landing.y), ROLL_DOT)
			z += DROP_SPACING
		var up := _forecast.landing_height * PitchProjection.Z_GAIN
		_stamp(_air, &"landing", _forecast.landing, up, C_TWO if _is_two else _colour)
		if _is_two:
			_stamp(_air, &"two", _forecast.landing, up + TWO_ABOVE, C_TWO)
	if _receiver != null:
		_stamp(_air, &"arrow", _receiver.drawn_spot(), PlayerVisual.SPRITE_HEIGHT + 10.0, _colour, position)


## An outlined square dot, `size` art pixels across.
func _dot(on: CanvasItem, at: Vector2, depth: float, size: int) -> void:
	var inner := Vector2.ONE * size * PIXEL * depth
	var outer := inner + Vector2.ONE * 2.0 * PIXEL * depth
	on.draw_rect(Rect2(at - outer * 0.5, outer), MatchSprites.OUTLINE)
	on.draw_rect(Rect2(at - inner * 0.5, inner), _colour)


## Draw a mark centred on the projected ground at `world`, raised `up` px, sized by depth. `moved` is how far
## `on` has been moved with the kicker, for a mark that doesn't go with them.
func _stamp(on: CanvasItem, mark: StringName, world: Vector2, up: float, colour: Color = _colour,
		moved := Vector2.ZERO) -> void:
	var depth := PitchProjection.scale_at(world.y)
	var tex := _texture(mark)
	var size := tex.get_size() * PIXEL * depth
	var at := PitchProjection.ground(world) - Vector2(0.0, up * depth) - moved
	on.draw_texture_rect(tex, Rect2(at - size * 0.5, size), false, colour)


static func _texture(mark: StringName) -> ImageTexture:
	if not _textures.has(mark):
		var img: Image
		match mark:
			&"landing":  img = _ring(LANDING_RING, true)
			&"receiver": img = _ring(RECEIVER_RING, false)
			&"cross":    img = _from_rows(_CROSS)
			&"drop":     img = _from_rows(_DROP)
			&"two":
				img = _from_rows(_TWO)
				img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
			_:           img = _from_rows(_ARROW)
		_textures[mark] = ImageTexture.create_from_image(img)
	return _textures[mark]


## An outlined ring lying on the grass, with a spot in the middle if `spot`.
static func _ring(size: Vector2i, spot: bool) -> Image:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var half := Vector2(size) * 0.5
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) - half
			var tinted := _in_ellipse(p, half - Vector2.ONE) and not _in_ellipse(p, half - Vector2(4.0, 3.0))
			var ring := _in_ellipse(p, half) and not _in_ellipse(p, half - Vector2(5.0, 4.0))
			if spot:
				tinted = tinted or _in_ellipse(p, Vector2(3.0, 2.0))
				ring = ring or _in_ellipse(p, Vector2(4.0, 3.0))
			if tinted:
				img.set_pixel(x, y, Color.WHITE)
			elif ring:
				img.set_pixel(x, y, MatchSprites.OUTLINE)
	return img


static func _in_ellipse(p: Vector2, radii: Vector2) -> bool:
	return (p / radii).length() <= 1.0


static func _from_rows(rows: Array[String]) -> Image:
	var img := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			match rows[y][x]:
				"#": img.set_pixel(x, y, Color.WHITE)
				"o": img.set_pixel(x, y, MatchSprites.OUTLINE)
	return img
