extends Node2D
## Pitch — the GAA pitch surface and its markings (the goals are in goals.gd), as pixel art in the tilted
## "broadcast" perspective (see PitchProjection). The geometry is defined in the flat world
## plane exactly as the simulation sees it and projected when it is painted, so the surface
## becomes a trapezoid and the goals stand up as true verticals. Scale ~13 px/m.
## Painted into a PixelLayer each at load. Only the grass is painted again, every few seconds, as it wears
## (see PitchWear),
## and a slice at a time, so that it never holds up a frame.

# Pitch half-extents, centred on origin — single source of truth in PitchGeometry.
const HALF_LENGTH := PitchGeometry.HALF_LENGTH   # goal-to-goal
const HALF_WIDTH  := PitchGeometry.HALF_WIDTH    # sideline-to-sideline

# Distances (px) from each end line where cross-lines are drawn:
# 13 m, 20 m, 45 m, 65 m — the four standard Gaelic football lines.
const LINES_FROM_END: Array[float] = [170.0, Referee.TWENTY_LINE, 585.0, 845.0]

# Small rectangle: 14 m wide × 4.5 m deep, centred on the goal.
const SMALL_SQ_DEPTH := 58.0
const SMALL_SQ_HW    := 91.0
# Large rectangle: 19 m wide × 13 m deep (front edge sits on the 13 m line).
const LARGE_SQ_DEPTH := 170.0
const LARGE_SQ_HW    := 124.0

const STRIPE_W   := 130.0   # about how wide a mowing stripe is; rounded to fit the pitch
const GOAL_WEAR  := 120.0   # how far the worn patch reaches out from each goal
const ARC_PARTS  := 48      # straight pieces the 40 m arc is painted with, and the D
const LINE_PX    := 2       # line width in art pixels
## Grass beyond the lines, up to the front of the stands (GroundPlan.GAP).
const MARGIN     := PitchGeometry.RUN_OFF

const C_LINE     := Color8(238, 244, 232)
const _GRASS     := preload("res://scenes/match/grass.gdshader")
## Kept close together in tone, so the players and ball stand out against them.
const GRASS_COLOURS: Dictionary = {
	"light_a":   Color8(50, 136, 58),
	"light_b":   Color8(66, 152, 66),
	"dark_a":    Color8(42, 120, 52),
	"dark_b":    Color8(54, 134, 60),
	"outside_a": Color8(34, 96, 48),
	"outside_b": Color8(42, 108, 54),
	"worn":      Color8(110, 124, 62),
}
## The ground under the grass. No darker than the light allows: shadows, kits and the ball have to show on it.
const C_DRY := Color8(130, 122, 76)
const C_MUD := Color8(116, 104, 60)

var _grass: PixelLayer = null
var _grass_paint: ShaderMaterial = null


func _ready() -> void:
	var corner := Vector2(HALF_LENGTH + MARGIN, HALF_WIDTH + MARGIN)
	var area := Rect2(_g(-corner), Vector2.ZERO)
	for p: Vector2 in [Vector2(corner.x, -corner.y), corner, Vector2(-corner.x, corner.y)]:
		area = area.expand(_g(p))

	_grass_paint = _grass_material()
	_grass = PixelLayer.new(area, _paint_grass)
	add_child(_grass)
	add_child(PixelLayer.new(area, _paint_lines))
	for end_x: float in [-HALF_LENGTH, HALF_LENGTH]:
		add_child(PixelLayer.new(GoalArt.ground_area(end_x), GoalArt.paint_ground.bind(end_x)))


## Have the grass wear under `players` as they run on it.
func wear_under(players: Array, weather: MatchOccasion.Weather) -> void:
	_grass_paint.set_shader_parameter("bare", C_MUD if weather == MatchOccasion.Weather.RAIN else C_DRY)
	_grass_paint.set_shader_parameter("wear_area", PitchWear.HALF)
	var wear := PitchWear.new(players, PitchWear.SOFTNESS[weather])
	wear.name = "Wear"
	_grass_paint.set_shader_parameter("wear_map", wear.map())   # now, as a shader's first use of one can take a while
	_grass.repaint()
	wear.worn.connect(_grass.repaint_in_slices)
	add_child(wear)


func _g(world: Vector2) -> Vector2:
	return PitchProjection.ground(world)


# ── Grass ─────────────────────────────────────────────────────────────────────

func _paint_grass(on: CanvasItem) -> void:
	on.material = _grass_paint
	var x := HALF_LENGTH + MARGIN
	var y := HALF_WIDTH + MARGIN
	on.draw_colored_polygon(PackedVector2Array([
		_g(Vector2(-x, -y)), _g(Vector2(x, -y)), _g(Vector2(x, y)), _g(Vector2(-x, y))]), Color.WHITE)


func _grass_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _GRASS
	m.set_shader_parameter("half_size", Vector2(HALF_LENGTH, HALF_WIDTH))
	m.set_shader_parameter("near_scale", PitchProjection.NEAR_SCALE)
	m.set_shader_parameter("far_scale", PitchProjection.FAR_SCALE)
	m.set_shader_parameter("vspan", PitchProjection.VSPAN)
	m.set_shader_parameter("pixel", PixelLayer.PIXEL)
	m.set_shader_parameter("stripe", HALF_LENGTH * 2.0 / roundf(HALF_LENGTH * 2.0 / STRIPE_W))
	m.set_shader_parameter("goal_wear", GOAL_WEAR)
	for key: String in GRASS_COLOURS:
		m.set_shader_parameter(key, GRASS_COLOURS[key])
	return m


# ── Markings ──────────────────────────────────────────────────────────────────

func _paint_lines(on: CanvasItem) -> void:
	# Pitch boundary
	_wline(on, Vector2(-HALF_LENGTH, -HALF_WIDTH), Vector2( HALF_LENGTH, -HALF_WIDTH))
	_wline(on, Vector2( HALF_LENGTH, -HALF_WIDTH), Vector2( HALF_LENGTH,  HALF_WIDTH))
	_wline(on, Vector2( HALF_LENGTH,  HALF_WIDTH), Vector2(-HALF_LENGTH,  HALF_WIDTH))
	_wline(on, Vector2(-HALF_LENGTH,  HALF_WIDTH), Vector2(-HALF_LENGTH, -HALF_WIDTH))
	# Halfway line (Gaelic football has no centre circle).
	_vline(on, 0.0)
	# Symmetric cross-lines from each end (13 m, 20 m, 45 m, 65 m).
	for dist in LINES_FROM_END:
		_vline(on, -HALF_LENGTH + dist)
		_vline(on,  HALF_LENGTH - dist)
	for end_x: float in [-HALF_LENGTH, HALF_LENGTH]:
		_rectangles(on, end_x, -signf(end_x))
		_arcs(on, end_x, -signf(end_x))


func _vline(on: CanvasItem, x: float) -> void:
	_wline(on, Vector2(x, -HALF_WIDTH), Vector2(x, HALF_WIDTH))


## Draw the small and large rectangles in front of one goal.
## end_x is the goal/end-line x; facing +1 means the field lies toward +x.
func _rectangles(on: CanvasItem, end_x: float, facing: float) -> void:
	_rect_open_to_field(on, end_x, facing, LARGE_SQ_DEPTH, LARGE_SQ_HW)
	_rect_open_to_field(on, end_x, facing, SMALL_SQ_DEPTH, SMALL_SQ_HW)


## Three sides of a goal-area rectangle (the goal line itself is the fourth side).
func _rect_open_to_field(on: CanvasItem, end_x: float, facing: float, depth: float, hw: float) -> void:
	var front_x := end_x + facing * depth
	_wline(on, Vector2(end_x, -hw),   Vector2(front_x, -hw))  # top side
	_wline(on, Vector2(front_x, -hw), Vector2(front_x,  hw))  # front edge
	_wline(on, Vector2(front_x,  hw), Vector2(end_x,    hw))  # bottom side


## The 40 m arc: a kick over the bar from outside it is worth two. It stops at the 20 m line. The D is a
## half circle on that line, which everybody stays out of at a penalty.
func _arcs(on: CanvasItem, end_x: float, facing: float) -> void:
	_arc(on, end_x, facing, Referee.ARC_RADIUS, acos(Referee.TWENTY_LINE / Referee.ARC_RADIUS))
	_arc(on, end_x + facing * Referee.TWENTY_LINE, facing, Referee.D_RADIUS, PI * 0.5)


## Part of a circle around the middle of the pitch at `centre_x`, `most` radians to either side of `facing`.
func _arc(on: CanvasItem, centre_x: float, facing: float, radius: float, most: float) -> void:
	var from := Vector2.INF
	for i in ARC_PARTS + 1:
		var angle := lerpf(-most, most, float(i) / ARC_PARTS)
		var to := Vector2(centre_x + facing * cos(angle) * radius, sin(angle) * radius)
		if from.is_finite():
			_wline(on, from, to)
		from = to


## A straight line between two flat world points, projected.
func _wline(on: CanvasItem, a: Vector2, b: Vector2) -> void:
	PixelLayer.line(on, _g(a), _g(b), C_LINE, LINE_PX)
