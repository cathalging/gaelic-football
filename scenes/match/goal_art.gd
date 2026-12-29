class_name GoalArt
extends RefCounted
## GoalArt — paints the goals as pixel art. PRESENTATION ONLY.
##
## In the broadcast view a goal is seen almost edge-on, so it runs from far to near: parts
## of it are behind a player in the goalmouth and parts are in front. It is therefore painted
## in pieces, each at one depth: two uprights, and SLICES of crossbar and net between them.
## goals.gd puts the pieces in order. The net's shadow lies on the grass, so pitch.gd paints it.

const GOAL_HW    := PitchGeometry.GOAL_HW
const GOAL_DEPTH := PitchGeometry.GOAL_DEPTH
## The crossbar sits at the ball's own crossbar height, so "over the bar" lines up with the
## ball's arc. The uprights go on well above it, so you can see if a high ball passes
## between them.
const CROSSBAR_Z := PitchGeometry.CROSSBAR_HEIGHT
const POST_TOP_Z := 170.0
## Pieces the crossbar and net are cut into, with a net cord at each cut.
const SLICES     := 12
## The uprights' depth: exactly where a ball stops counting as between them. So a score is
## always drawn inside both posts, and a wide outside one.
const POST_DEPTH := GOAL_HW + Referee.SCORE_MARGIN

## The heights that net cords run at, across and in the bends of those that go up.
const CORDS: Array[float] = [CROSSBAR_Z / 3.0, CROSSBAR_Z * 2.0 / 3.0, CROSSBAR_Z]

const C_POST      := Color8(250, 250, 255)
const C_POST_SHADE := Color8(176, 184, 206)
const C_OUTLINE   := MatchSprites.OUTLINE
const C_CROSSBAR  := Color8(255, 210, 64)   # warm, to match the ball's over-the-bar ring
const C_NET       := Color(0.92, 0.94, 1.0, 0.6)
const C_NET_FLOOR := Color(0.05, 0.10, 0.08, 0.30)


## The flat y of the far edge of slice `i`. Slice 0 is the farthest from the camera.
static func _cut(i: int) -> float:
	return -GOAL_HW + GOAL_HW * 2.0 * i / SLICES


## The flat y to sort slice `i` at.
static func slice_depth(i: int) -> float:
	return (_cut(i) + _cut(i + 1)) * 0.5


static func _back(end_x: float) -> float:
	return end_x + signf(end_x) * GOAL_DEPTH


## Canvas area that slice `i` covers, for its PixelLayer.
static func slice_area(end_x: float, i: int) -> Rect2:
	var box := Rect2(PitchProjection.at_height(Vector2(end_x, _cut(i)), CROSSBAR_Z), Vector2.ZERO)
	for y: float in [_cut(i), _cut(i + 1)]:
		box = box.expand(PitchProjection.at_height(Vector2(end_x, y), CROSSBAR_Z))
		box = box.expand(PitchProjection.at_height(Vector2(_back(end_x), y), CROSSBAR_Z))
		box = box.expand(PitchProjection.ground(Vector2(_back(end_x), y)))
	return box.grow(PixelLayer.PIXEL * 6.0 + NetShake.PUSH + NetShake.RIPPLE)


static func upright_area(end_x: float, side: float) -> Rect2:
	var foot := Vector2(end_x, side * GOAL_HW)
	return Rect2(PitchProjection.ground(foot), Vector2.ZERO) \
			.expand(PitchProjection.at_height(foot, POST_TOP_Z)).grow(PixelLayer.PIXEL * 4.0)


static func ground_area(end_x: float) -> Rect2:
	var box := Rect2(PitchProjection.ground(Vector2(end_x, GOAL_HW)), Vector2.ZERO)
	for corner in _ground_corners(end_x):
		box = box.expand(corner)
	return box.grow(PixelLayer.PIXEL * 4.0)


static func _ground_corners(end_x: float) -> PackedVector2Array:
	return PackedVector2Array([
		PitchProjection.ground(Vector2(end_x, -GOAL_HW)),
		PitchProjection.ground(Vector2(_back(end_x), -GOAL_HW)),
		PitchProjection.ground(Vector2(_back(end_x), GOAL_HW)),
		PitchProjection.ground(Vector2(end_x, GOAL_HW))])


## The net's shadow on the grass.
static func paint_ground(on: CanvasItem, end_x: float) -> void:
	on.draw_colored_polygon(_ground_corners(end_x), C_NET_FLOOR)


static func paint_upright(on: CanvasItem, end_x: float, side: float) -> void:
	_upright(on, Vector2(end_x, side * GOAL_HW))


## One slice: a net cord up the back and over the roof, the cords across to the next cut,
## and that length of crossbar. `net` says how far each cord is pushed out of place.
static func paint_slice(on: CanvasItem, end_x: float, i: int, net: NetShake) -> void:
	_cord(on, end_x, _cut(i), net)
	if i == SLICES - 1:
		_cord(on, end_x, GOAL_HW, net)
	for z in CORDS:
		PixelLayer.line(on, _knot(end_x, _cut(i), z, net), _knot(end_x, _cut(i + 1), z, net), C_NET)

	var bar_a := PitchProjection.at_height(Vector2(end_x, _cut(i)), CROSSBAR_Z)
	var bar_b := PitchProjection.at_height(Vector2(end_x, _cut(i + 1)), CROSSBAR_Z)
	PixelLayer.line(on, bar_a, bar_b, C_OUTLINE, 4)
	# This outline covers the end of the slice behind, so carry the colour back over the join.
	var overlap := (bar_a - bar_b).normalized() * PixelLayer.PIXEL * 3.0 if i > 0 else Vector2.ZERO
	PixelLayer.line(on, bar_a + overlap, bar_b, C_CROSSBAR, 2)


static func _cord(on: CanvasItem, end_x: float, y: float, net: NetShake) -> void:
	var from := _knot(end_x, y, 0.0, net)
	for z in CORDS:
		var to := _knot(end_x, y, z, net)
		PixelLayer.line(on, from, to, C_NET)
		from = to
	PixelLayer.line(on, from, PitchProjection.at_height(Vector2(end_x, y), CROSSBAR_Z), C_NET)


## Where cords cross at the back of the net.
static func _knot(end_x: float, y: float, z: float, net: NetShake) -> Vector2:
	return PitchProjection.at_height(Vector2(_back(end_x), y) + net.at(y, z), z)


## One upright: two lit pixels wide with a shaded edge, inside an outline.
static func _upright(on: CanvasItem, foot: Vector2) -> void:
	var px  := PixelLayer.PIXEL
	var top := PixelLayer.snapped_px(PitchProjection.at_height(foot, POST_TOP_Z))
	var bottom := PixelLayer.snapped_px(PitchProjection.ground(foot))
	var height := bottom.y - top.y + px
	on.draw_rect(Rect2(top.x - 2.0 * px, top.y - px, 5.0 * px, height + 2.0 * px), C_OUTLINE)
	on.draw_rect(Rect2(top.x - px, top.y, 2.0 * px, height), C_POST)
	on.draw_rect(Rect2(top.x + px, top.y, px, height), C_POST_SHADE)
