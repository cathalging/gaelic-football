class_name GroundOutside
extends RefCounted
## GroundOutside — paints what can be seen beyond the stands: fields and hedges round a parish
## ground, houses round a town's, bigger buildings in a city. Made up as it goes, the same every
## time. Painted into a PixelLayer by Crowd, under the stands.

## Canvas area painted: as much as the camera sees when it pulls back.
const AREA := Rect2(-PitchGeometry.HALF_LENGTH - 660.0, -900.0, PitchGeometry.HALF_LENGTH * 2.0 + 1320.0, 1900.0)
## The plain colour everywhere else.
const BASE := {
	GroundPlan.Outside.COUNTRY: Color8(44, 96, 50),
	GroundPlan.Outside.TOWN: Color8(52, 56, 66),
	GroundPlan.Outside.CITY: Color8(34, 37, 50),
}

const _FIELDS: Array[Color] = [Color8(52, 110, 54), Color8(66, 122, 56), Color8(92, 128, 58),
		Color8(44, 98, 52), Color8(120, 124, 62)]
const _HEDGE := Color8(24, 58, 38)
const _HEDGE_LIT := Color8(38, 82, 44)
const _TRUNK := Color8(58, 44, 40)
const _ROAD := Color8(66, 68, 78)
const _ROAD_LINE := Color8(168, 168, 160)
const _GARDEN := Color8(50, 84, 54)
const _YARD := Color8(92, 92, 92)
const _WALLS: Array[Color] = [Color8(196, 188, 170), Color8(168, 108, 84), Color8(208, 204, 198),
		Color8(150, 158, 168), Color8(186, 160, 112)]
const _SLATES: Array[Color] = [Color8(62, 66, 82), Color8(76, 74, 84), Color8(104, 66, 58)]
const _BLOCKS: Array[Color] = [Color8(58, 64, 84), Color8(70, 72, 90), Color8(50, 56, 74), Color8(82, 78, 88)]
const _WINDOW := Color8(44, 52, 70)
const LIT := Color8(236, 204, 124)
const _CARS: Array[Color] = [Color8(176, 44, 48), Color8(208, 210, 216), Color8(44, 66, 120),
		Color8(52, 54, 62), Color8(120, 126, 136), Color8(40, 96, 78)]
const _GLASS := Color8(36, 44, 60)

const _FIELD := Vector2(560.0, 420.0)
const _HOUSE := 92.0
const _REACH := Vector2(3400.0, 2900.0)   # how far out things are put, in world px …
const _NEAREST := 1250.0                  # … and towards the camera, where they'd be huge

## After dark most windows are lit. Set it before the first frame.
var is_evening := false

var _plan: GroundPlan
var _rng := RandomNumberGenerator.new()


func _init(plan: GroundPlan) -> void:
	_plan = plan


func paint(on: CanvasItem) -> void:
	_rng.seed = 0xF1E1D
	on.draw_rect(AREA, BASE[_plan.outside])
	match _plan.outside:
		GroundPlan.Outside.COUNTRY: _paint_country(on)
		_: _paint_streets(on)


# ── Country ───────────────────────────────────────────────────────────────────

func _paint_country(on: CanvasItem) -> void:
	var edge := _plan.outer()
	var y := -_REACH.y
	while y < _NEAREST:
		var x := -_REACH.x + _rng.randf_range(0.0, 200.0)
		while x < _REACH.x:
			var wide := _FIELD.x * _rng.randf_range(0.7, 1.3)
			_ground_quad(on, Rect2(x, y, wide, _FIELD.y), _FIELDS[_rng.randi() % _FIELDS.size()])
			if _rng.randf() < 0.3:
				_furrows(on, Rect2(x, y, wide, _FIELD.y))
			_hedge(on, Vector2(x, y), Vector2(x, y + _FIELD.y))
			x += wide
		_hedge(on, Vector2(-_REACH.x, y), Vector2(_REACH.x, y))
		y += _FIELD.y
	# The club's own grounds, with a hedge round them, the road past the gate and its car park.
	var own := edge + Vector2(190.0, 150.0)
	_ground_quad(on, Rect2(-own, own * 2.0), Color8(46, 102, 52))
	_ground_quad(on, Rect2(-_REACH.x, -own.y - 92.0, _REACH.x * 2.0, 70.0), _ROAD)
	var dash := -_REACH.x
	while dash < _REACH.x:
		_ground_quad(on, Rect2(dash, -own.y - 59.0, 40.0, 5.0), _ROAD_LINE)
		dash += 90.0
	_ground_quad(on, Rect2(330.0, -own.y + 10.0, 560.0, 130.0), _YARD)
	_hedge(on, Vector2(-own.x, -own.y), Vector2(300.0, -own.y))
	_hedge(on, Vector2(910.0, -own.y), Vector2(own.x, -own.y))
	_cars(on, Rect2(345.0, -own.y + 50.0, 540.0, 70.0))
	_house(on, Vector2(-620.0, -own.y + 95.0), 210.0, 30.0, _WALLS[2], _SLATES[0], false)   # the clubhouse
	for side: float in [-1.0, 1.0]:
		_hedge(on, Vector2(side * own.x, -own.y), Vector2(side * own.x, own.y))
	_hedge(on, Vector2(-own.x, own.y), Vector2(own.x, own.y))
	# Trees, from the furthest to the nearest.
	var spots: Array[Vector2] = []
	for i in 150:
		var at := Vector2(_rng.randf_range(-_REACH.x, _REACH.x), _rng.randf_range(-_REACH.y, _NEAREST))
		if absf(at.x) > own.x or absf(at.y) > own.y + 120.0:
			spots.append(at)
	for i in 26:
		var along := _rng.randf_range(-own.x, own.x)
		if along < 300.0 or along > 910.0:
			spots.append(Vector2(along, -own.y + _rng.randf_range(4.0, 26.0)))
		spots.append(Vector2(own.x * (1.0 if i % 2 == 0 else -1.0), _rng.randf_range(-own.y, own.y)))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for at in spots:
		_tree(on, at, _rng.randf_range(0.8, 1.5))


func _furrows(on: CanvasItem, field: Rect2) -> void:
	var y := field.position.y + 20.0
	while y < field.end.y:
		PixelLayer.line(on, PitchProjection.ground(Vector2(field.position.x, y)),
				PitchProjection.ground(Vector2(field.end.x, y)), Color8(74, 116, 52))
		y += 34.0


func _hedge(on: CanvasItem, from: Vector2, to: Vector2) -> void:
	var steps := int(from.distance_to(to) / 13.0)
	for i in steps + 1:
		var at := from.lerp(to, float(i) / maxi(steps, 1)) + Vector2(_rng.randf_range(-4.0, 4.0), 0.0)
		var canvas := PitchProjection.ground(at)
		if AREA.has_point(canvas):
			var s := PitchProjection.scale_at(at.y)
			var r := _rng.randf_range(8.0, 12.0) * s
			on.draw_circle(canvas - Vector2(0.0, r * 0.7), r, _HEDGE)
			on.draw_circle(canvas - Vector2(r * 0.25, r * 1.2), r * 0.55, _HEDGE_LIT)


func _tree(on: CanvasItem, at: Vector2, size: float) -> void:
	var foot := PitchProjection.ground(at)
	var s := PitchProjection.scale_at(at.y) * size
	if not AREA.grow(60.0).has_point(foot):
		return
	on.draw_set_transform(foot, 0.0, Vector2(1.0, 0.45))
	on.draw_circle(Vector2(6.0, 0.0) * s, 22.0 * s, Color(0.05, 0.12, 0.08, 0.45))
	on.draw_set_transform(Vector2.ZERO)
	on.draw_rect(Rect2(foot - Vector2(3.0, 20.0) * s, Vector2(6.0, 20.0) * s), _TRUNK)
	for blob: Vector3 in [Vector3(-11.0, -28.0, 14.0), Vector3(11.0, -29.0, 14.0), Vector3(0.0, -42.0, 16.0)]:
		on.draw_circle(foot + Vector2(blob.x, blob.y) * s, blob.z * s, _HEDGE)
	for blob: Vector3 in [Vector3(-13.0, -33.0, 8.0), Vector3(6.0, -36.0, 7.0), Vector3(-4.0, -49.0, 9.0)]:
		on.draw_circle(foot + Vector2(blob.x, blob.y) * s, blob.z * s, _HEDGE_LIT)


# ── Streets ───────────────────────────────────────────────────────────────────

## Rows of buildings on every side, with a road between each row, and a car park by the ground.
func _paint_streets(on: CanvasItem) -> void:
	var is_city := _plan.outside == GroundPlan.Outside.CITY
	var edge := _plan.outer() + Vector2(150.0, 120.0)
	var y := -_REACH.y
	while y < _NEAREST:
		var beside := absf(y) < edge.y + 60.0
		_ground_quad(on, Rect2(-_REACH.x, y + 8.0, _REACH.x * 2.0, 56.0), _ROAD)
		if not is_city:
			_ground_quad(on, Rect2(-_REACH.x, y - 126.0, _REACH.x * 2.0, 120.0), _GARDEN)
		var x := -_REACH.x
		while x < _REACH.x:
			var wide := _HOUSE * _rng.randf_range(0.8, 1.3) * (1.9 if is_city else 1.0)
			var is_clear := beside and x + wide > -edge.x and x < edge.x
			if not is_clear and _rng.randf() > 0.07:
				var at := Vector2(x + wide * 0.5, y)
				if is_city:
					_block(on, at, wide * 0.94, _rng.randf_range(50.0, 130.0))
				else:
					_house(on, at, wide, _rng.randf_range(26.0, 40.0), _WALLS[_rng.randi() % _WALLS.size()],
							_SLATES[_rng.randi() % _SLATES.size()], true)
			elif not is_clear and not is_city:
				_tree(on, Vector2(x + wide * 0.5, y), 1.1)
			x += wide
		y += 190.0 if not is_city else 300.0
	var inner := _plan.outer() + Vector2(130.0, 90.0)
	_ground_quad(on, Rect2(-inner, inner * 2.0), Color8(60, 63, 74) if not is_city else Color8(48, 52, 68))


## A house from the front, with its roof sloping back. `at` is the middle of its front wall.
func _house(on: CanvasItem, at: Vector2, wide: float, high: float, wall: Color, slate: Color, chimney: bool) -> void:
	var foot := PitchProjection.ground(at)
	if not AREA.grow(120.0).has_point(foot):
		return
	var s := PitchProjection.scale_at(at.y)
	var w := wide * s * 0.5
	var h := high * s
	on.draw_rect(Rect2(foot.x - w, foot.y - h, w * 2.0, h), wall)
	on.draw_rect(Rect2(foot.x - w, foot.y - h, w * 0.18, h), wall.darkened(0.18))
	var roof := h * 0.9
	on.draw_colored_polygon(PackedVector2Array([foot + Vector2(-w - 2.0, -h), foot + Vector2(w + 2.0, -h),
			foot + Vector2(w - 5.0, -h - roof), foot + Vector2(-w + 5.0, -h - roof)]), slate)
	on.draw_line(foot + Vector2(-w + 5.0, -h - roof), foot + Vector2(w - 5.0, -h - roof), slate.lightened(0.2), 2.0)
	if chimney:
		on.draw_rect(Rect2(foot.x + w * 0.5, foot.y - h - roof - 7.0 * s, 8.0 * s, 9.0 * s), wall.darkened(0.3))
	var across := maxi(2, roundi(wide / 30.0))
	for i in across:
		var x := foot.x - w + w * 2.0 * (i + 0.5) / across
		if i == across / 2:
			on.draw_rect(Rect2(x - 3.0 * s, foot.y - 16.0 * s, 7.0 * s, 16.0 * s), slate.darkened(0.3))
		else:
			on.draw_rect(Rect2(x - 4.0 * s, foot.y - h * 0.75, 8.0 * s, 9.0 * s),
					LIT if _rng.randf() < (0.6 if is_evening else 0.05) else _WINDOW)


## A city building: flat roof, rows of windows.
func _block(on: CanvasItem, at: Vector2, wide: float, high: float) -> void:
	var foot := PitchProjection.ground(at)
	if not AREA.grow(200.0).has_point(foot):
		return
	var s := PitchProjection.scale_at(at.y)
	var w := wide * s * 0.5
	var h := high * s
	var colour := _BLOCKS[_rng.randi() % _BLOCKS.size()]
	on.draw_rect(Rect2(foot.x - w, foot.y - h, w * 2.0, h), colour)
	on.draw_rect(Rect2(foot.x - w, foot.y - h - 26.0 * s, w * 2.0, 26.0 * s), colour.lightened(0.14))
	on.draw_line(foot + Vector2(-w, -h), foot + Vector2(w, -h), colour.lightened(0.3), 1.5)
	var y := foot.y - h + 7.0 * s
	while y < foot.y - 8.0 * s:
		var x := foot.x - w + 6.0 * s
		while x < foot.x + w - 9.0 * s:
			on.draw_rect(Rect2(x, y, 6.0 * s, 7.0 * s), LIT if _rng.randf() < (0.35 if is_evening else 0.06) else _WINDOW)
			x += 13.0 * s
		y += 15.0 * s


# ── Bits ──────────────────────────────────────────────────────────────────────

func _cars(on: CanvasItem, park: Rect2) -> void:
	for row in 2:
		var x := park.position.x
		while x < park.end.x:
			if _rng.randf() < 0.85:
				var foot := PitchProjection.ground(Vector2(x, park.position.y + row * park.size.y))
				var s := PitchProjection.scale_at(park.position.y)
				var colour := _CARS[_rng.randi() % _CARS.size()]
				on.draw_rect(Rect2(foot - Vector2(0.0, 9.0) * s, Vector2(26.0, 9.0) * s), colour)
				on.draw_rect(Rect2(foot + Vector2(5.0, -16.0) * s, Vector2(16.0, 8.0) * s), colour.lightened(0.15))
				on.draw_rect(Rect2(foot + Vector2(7.0, -14.0) * s, Vector2(12.0, 5.0) * s), _GLASS)
				on.draw_rect(Rect2(foot + Vector2(3.0, -2.0) * s, Vector2(5.0, 3.0) * s), Color8(20, 20, 26))
				on.draw_rect(Rect2(foot + Vector2(18.0, -2.0) * s, Vector2(5.0, 3.0) * s), Color8(20, 20, 26))
			x += 36.0


func _ground_quad(on: CanvasItem, flat: Rect2, colour: Color) -> void:
	var a := PitchProjection.ground(flat.position)
	var b := PitchProjection.ground(Vector2(flat.end.x, flat.position.y))
	var c := PitchProjection.ground(flat.end)
	var d := PitchProjection.ground(Vector2(flat.position.x, flat.end.y))
	on.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([colour, colour, colour]), PackedVector2Array())
	on.draw_primitive(PackedVector2Array([a, c, d]), PackedColorArray([colour, colour, colour]), PackedVector2Array())
