class_name KickPreview
extends Node2D
## KickPreview — shows where the ball is going: a dotted path, a marker where it lands and
## a ring under the teammate likely to gather it. PRESENTATION ONLY.
##
## Before a kick it follows the kick the player would make right now; in flight it marks
## where the ball will come down. match_scene hands it a KickForecast, so nothing here
## knows how far a kick goes.
##
## Width and distance are on the grass and height is in the air, so that neither hides the other. The cone on
## the grass covers everywhere the kick can go: as far as it flies, and as wide as its aim error. For a shot, what
## would miss the posts is red, so how much is not red is the chance of a score. The dots over it are the height.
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
const CONE_STEPS  := 14     # slices along the cone, as a curler bends it
const CONE_SLICE  := 0.06   # radians across at most, so that its end is round
const CONE_LEAST  := 5.0    # px either side at the end: a kick that can't stray still has a line on the grass
const CONE_NEAR   := 0.10   # alpha at the kicker's feet …
const CONE_FAR    := 0.42   # … and at the far end
const CONE_EDGE   := 1.8    # times that along its sides
const TWO_ABOVE   := 44.0   # screen px the 2 stands above a two-pointer's ring
const AIR_Z       := 5      # over the players and goals

# Rings on the grass, in art pixels.
const LANDING_RING  := Vector2i(31, 17)
const RECEIVER_RING := Vector2i(27, 15)
const CROSSHAIR     := Vector2i(41, 25)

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
var _shows_cone := false
var _is_high := false
var _favour := 0
var _crosshair := Vector2.INF
var _is_on_it := false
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
	_shows_cone = committed
	modulate.a = 1.0 if committed else IDLE_ALPHA


## Show where the kicker wants a free or a kickout to land, after show_kick(). `is_on_it` is while the kick being held
## would land there.
func show_crosshair(spot: Vector2, is_on_it: bool) -> void:
	_crosshair = spot
	_is_on_it = is_on_it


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
	_crosshair = Vector2.INF
	position = Vector2.ZERO
	queue_redraw()
	_air.queue_redraw()


func _draw() -> void:
	if _forecast == null:
		return
	if _show_path:
		if _shows_cone:
			_draw_cone()
		_draw_roll()
	# Until the button is held, the crosshair itself says where it lands.
	if (_forecast.landing_height <= 0.0 or _lost) and (_shows_cone or not _crosshair.is_finite()):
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


## The ground the kick can go over, from the kicker's feet to where it comes down, or to the end line for a
## shot that gets there.
func _draw_cone() -> void:
	var from := Vector2(_forecast.flight[0].x, _forecast.flight[0].y)
	var line := _path_on_grass(from)
	var length := line[-1].length()
	if length < DOT_SPACING:
		return
	var half := maxf(_spread, CONE_LEAST / length)
	var at_posts := _forecast.goes_out and _forecast.result != &"" and absf(from.x + line[-1].x) >= PitchGeometry.HALF_LENGTH
	var cuts: Array[float] = [-half, half]
	if at_posts:
		for side: float in [-1.0, 1.0]:
			var post := Vector2(signf(line[-1].x) * PitchGeometry.HALF_LENGTH, side * (PitchGeometry.GOAL_HW + Referee.SCORE_MARGIN))
			var turn := line[-1].angle_to(post - from)
			if absf(turn) < half:
				cuts.append(turn)
		cuts.sort()
	for i in cuts.size() - 1:
		var middle := line[-1].rotated((cuts[i] + cuts[i + 1]) * 0.5)
		var misses := at_posts and absf(from.y + middle.y * line[-1].x / middle.x) > PitchGeometry.GOAL_HW + Referee.SCORE_MARGIN
		_draw_sector(from, line, cuts[i], cuts[i + 1], at_posts, C_LOST if misses else _colour)


## The way the ball goes over the grass, as steps away from `from`.
func _path_on_grass(from: Vector2) -> PackedVector2Array:
	var all := PackedVector2Array()
	for p in _forecast.flight:
		all.append(Vector2(p.x, p.y) - from)
	if _forecast.result != &"":   # a low shot rolls the last of the way
		for p in _forecast.roll:
			all.append(p - from)
		all.append(_forecast.end - from)
	var out := PackedVector2Array()
	for i in CONE_STEPS + 1:
		out.append(all[(all.size() - 1) * i / CONE_STEPS])
	return out


## The part of the cone between two angles off the aim. `to_line` is for one that stops at the end line.
func _draw_sector(from: Vector2, line: PackedVector2Array, left: float, right: float, to_line: bool, colour: Color) -> void:
	var across := ceili((right - left) / CONE_SLICE)
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for j in across + 1:
		var turn := lerpf(left, right, float(j) / across)
		var reach := line[-1].x / line[-1].rotated(turn).x if to_line else 1.0
		for i in line.size():
			points.append(PitchProjection.ground(from + line[i].rotated(turn) * reach))
			colours.append(Color(colour, lerpf(CONE_NEAR, CONE_FAR, float(i) / CONE_STEPS)))
			if i > 0 and j > 0:
				var here := j * line.size() + i
				var beside := here - line.size()
				corners.append_array([here, here - 1, beside, here - 1, beside - 1, beside])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, points, colours)
	if (right - left) * line[-1].length() < CONE_LEAST * 3.0:
		return   # a line already
	for j: int in [0, across]:
		var at := j * line.size()
		var edge := colours.slice(at, at + line.size())
		for i in edge.size():
			edge[i].a *= CONE_EDGE
		draw_polyline_colors(points.slice(at, at + line.size()), edge, PIXEL)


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
	if _crosshair.is_finite():
		_stamp(_air, &"crosshair", _crosshair, 0.0, Color(C_OURS if _is_on_it else _colour, 1.0 / modulate.a), position)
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
			&"crosshair": img = _sight()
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


## A crosshair lying on the grass: a ring with a stroke through each side of it, and a spot in the middle.
static func _sight() -> Image:
	var img := Image.create_empty(CROSSHAIR.x, CROSSHAIR.y, false, Image.FORMAT_RGBA8)
	var half := Vector2(CROSSHAIR) * 0.5
	var ring := half - Vector2(6.0, 4.0)
	for grown: float in [1.0, 0.0]:   # the outline, and then what is tinted inside it
		for y in CROSSHAIR.y:
			for x in CROSSHAIR.x:
				var p := Vector2(x + 0.5, y + 0.5) - half
				var on_ring := _in_ellipse(p, ring + Vector2.ONE * grown) and not _in_ellipse(p, ring - Vector2.ONE * (2.0 + grown))
				var across := absf(p.y) < 1.0 + grown and absf(p.x) > half.x * 0.5 - grown and absf(p.x) < half.x - 1.0 + grown
				var up := absf(p.x) < 1.0 + grown and absf(p.y) > half.y * 0.5 - grown and absf(p.y) < half.y - 1.0 + grown
				if on_ring or across or up or _in_ellipse(p, Vector2(2.0, 1.5) + Vector2.ONE * grown):
					img.set_pixel(x, y, MatchSprites.OUTLINE if grown > 0.0 else Color.WHITE)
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
