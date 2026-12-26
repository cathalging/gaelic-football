class_name GoalArt
extends RefCounted
## GoalArt — paints one goal as pixel art, in two halves. PRESENTATION ONLY.
##
## In the broadcast view a goal is seen almost edge-on. pitch.gd paints the back half (net,
## crossbar and far upright) behind play, and goal_fronts.gd paints the near upright above
## play, so a ball between the posts passes behind the near one and reads as inside.

const GOAL_HW    := PitchGeometry.GOAL_HW
const GOAL_DEPTH := PitchGeometry.GOAL_DEPTH
## The crossbar sits at the ball's own crossbar height, so "over the bar" lines up with the
## ball's arc. The uprights go on well above it, so you can see if a high ball passes
## between them.
const CROSSBAR_Z := PitchGeometry.CROSSBAR_HEIGHT
const POST_TOP_Z := 170.0
const NET_STEP   := 10.0    # world px between net cords

const C_POST      := Color8(250, 250, 255)
const C_POST_SHADE := Color8(176, 184, 206)
const C_OUTLINE   := MatchSprites.OUTLINE
const C_CROSSBAR  := Color8(255, 210, 64)   # warm, to match the ball's over-the-bar ring
const C_NET       := Color(0.92, 0.94, 1.0, 0.6)
const C_NET_FLOOR := Color(0.05, 0.10, 0.08, 0.30)


## Canvas area that one goal covers, for its PixelLayer.
static func area(end_x: float) -> Rect2:
	var out := 1.0 if end_x > 0.0 else -1.0
	var box := Rect2(PitchProjection.ground(Vector2(end_x, GOAL_HW)), Vector2.ZERO)
	for y: float in [-GOAL_HW, GOAL_HW]:
		box = box.expand(PitchProjection.ground(Vector2(end_x + out * GOAL_DEPTH, y)))
		box = box.expand(PitchProjection.at_height(Vector2(end_x, y), POST_TOP_Z))
	return box.grow(PixelLayer.PIXEL * 4.0)


static func paint_back(on: CanvasItem, end_x: float) -> void:
	var out    := 1.0 if end_x > 0.0 else -1.0
	var back_x := end_x + out * GOAL_DEPTH
	var far    := Vector2(end_x, -GOAL_HW)
	var near   := Vector2(end_x,  GOAL_HW)

	on.draw_colored_polygon(PackedVector2Array([
		PitchProjection.ground(far), PitchProjection.ground(Vector2(back_x, -GOAL_HW)),
		PitchProjection.ground(Vector2(back_x, GOAL_HW)), PitchProjection.ground(near)]), C_NET_FLOOR)

	# Net: cords up the back and forward over the roof, and across both.
	var y := -GOAL_HW
	while y <= GOAL_HW + 0.1:
		var foot := Vector2(back_x, y)
		PixelLayer.line(on, PitchProjection.ground(foot), PitchProjection.at_height(foot, CROSSBAR_Z), C_NET)
		PixelLayer.line(on, PitchProjection.at_height(foot, CROSSBAR_Z),
				PitchProjection.at_height(Vector2(end_x, y), CROSSBAR_Z), C_NET)
		y += GOAL_HW * 2.0 / roundf(GOAL_HW * 2.0 / NET_STEP)
	for z: float in [CROSSBAR_Z / 3.0, CROSSBAR_Z * 2.0 / 3.0, CROSSBAR_Z]:
		PixelLayer.line(on, PitchProjection.at_height(Vector2(back_x, -GOAL_HW), z),
				PitchProjection.at_height(Vector2(back_x, GOAL_HW), z), C_NET)

	_upright(on, far)
	var bar_a := PitchProjection.at_height(far, CROSSBAR_Z)
	var bar_b := PitchProjection.at_height(near, CROSSBAR_Z)
	PixelLayer.line(on, bar_a, bar_b, C_OUTLINE, 4)
	PixelLayer.line(on, bar_a, bar_b, C_CROSSBAR, 2)


static func paint_front(on: CanvasItem, end_x: float) -> void:
	_upright(on, Vector2(end_x, GOAL_HW))


## One upright: two lit pixels wide with a shaded edge, inside an outline.
static func _upright(on: CanvasItem, foot: Vector2) -> void:
	var px  := PixelLayer.PIXEL
	var top := PixelLayer.snapped_px(PitchProjection.at_height(foot, POST_TOP_Z))
	var bottom := PixelLayer.snapped_px(PitchProjection.ground(foot))
	var height := bottom.y - top.y + px
	on.draw_rect(Rect2(top.x - 2.0 * px, top.y - px, 5.0 * px, height + 2.0 * px), C_OUTLINE)
	on.draw_rect(Rect2(top.x - px, top.y, 2.0 * px, height), C_POST)
	on.draw_rect(Rect2(top.x + px, top.y, px, height), C_POST_SHADE)
