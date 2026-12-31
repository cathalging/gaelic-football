extends Node2D
## Crowd — the stands around the pitch and the people in them, in pixel art. Purely for
## atmosphere. Projected through PitchProjection like the pitch, so the far stand rises
## behind play and the near one is seen from behind. Sits under the pitch (z_index -2).
##
## The stands are painted once (see PixelLayer). The spectators are one MultiMesh that the
## GPU animates (crowd.gdshader), so they cost nothing per frame here.

const SEAT_STEP   := 11.6 * PixelLayer.PIXEL   # between spectators along a row
const AISLE_EVERY := 260.0  # a stairway this often along a stand …
const AISLE_WIDTH := 14.0 * PixelLayer.PIXEL
const BOARD_HEIGHT := 13.0
const BOARD_LENGTH := 90.0
const WALL_HEIGHT  := 46.0  # back wall above the last row of the far and end stands
const ROOF_DEPTH   := 74.0  # canvas px of roof seen above the back wall
const ROOF_POST_EVERY := 130.0

const CELL  := Vector2(13.0, 18.0)   # one spectator in crowd.png
const LOOKS := 6                     # rows in the atlas, front view; the back view follows
const POSES := 5                     # columns in the atlas, see draw_crowd.py
const UMBRELLAS := 0.4               # share of those in the open who brought one
const FLASHES := 0.0004              # chance of each person's camera going off, 12 times a second
const DIM   := 0.72                  # the crowd is darkened so play stands out
const CHEER_FADE := 0.28             # excitement lost per second

const C_TREAD     := Color8(74, 78, 94)
const C_TREAD_ALT := Color8(68, 72, 88)
const C_RISER     := Color8(48, 50, 66)
const C_AISLE     := Color8(104, 108, 122)
const C_WALL      := Color8(40, 42, 58)
const C_WALL_TRIM := Color8(88, 94, 116)
const C_BANK      := Color8(48, 104, 52)
const C_BANK_ALT  := Color8(42, 94, 48)
const C_BANK_STEP := Color8(34, 78, 42)
const C_FASCIA    := Color8(120, 126, 148)
const C_TIER      := Color8(30, 40, 72)     # the front of an upper tier
const C_ROOF      := Color8(66, 72, 92)
const C_ROOF_RIB  := Color8(56, 61, 80)
const C_LAMP      := Color8(226, 230, 236)
const C_RAIL      := Color8(206, 210, 214)
const BOARD_COLOURS: Array[Color] = [
	Color8(36, 74, 140), Color8(222, 224, 230), Color8(28, 104, 84), Color8(214, 160, 46),
	Color8(140, 40, 48),
]

const OTHER_SHIRTS: Array[Color] = [
	Color8(214, 214, 222), Color8(96, 100, 116), Color8(66, 110, 82), Color8(196, 164, 92),
	Color8(62, 58, 78),
]

const _SHADER := preload("res://scenes/match/crowd.gdshader")
const _OUTSIDE_LIGHT := preload("res://scenes/match/outside_light.gdshader")
const _BODY   := preload("res://assets/sprites/stadium/crowd.png")
const _KIT    := preload("res://assets/sprites/stadium/crowd_kit.png")

## The supporters did something, so that a computer that only shows the match can have them do the
## same (see MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

var _rng := RandomNumberGenerator.new()
var _plan: GroundPlan = null
var _occasion: MatchOccasion = null
var _outside_layer: PixelLayer = null
var _outside: GroundOutside = null   # kept until it has painted
var _cheering := Vector2.ZERO   # home, away
var _shader_material: ShaderMaterial = null
var _spectators: MultiMesh = null
var _behind_goals: Array[MultiMesh] = []   # the same people, for a penalty seen head-on
var _shirts: Array[Array] = []             # colours, for each side
var _is_empty := false


func _ready() -> void:
	z_index = -2   # behind the pitch surface (pitch sits at -1)
	set_process(false)


## Build the ground for `occasion` (an ordinary county one if null) and fill it, each side's
## supporters in their team's colours. Call once.
func dress(home: KitData, away: KitData, occasion: MatchOccasion = null) -> void:
	_occasion = occasion if occasion != null else MatchOccasion.new()
	_plan = GroundPlan.of(_occasion.ground)
	_rng.seed = 0xC0FFEE   # fixed so a ground looks the same every match
	_outside = GroundOutside.new(_plan)
	_outside_layer = PixelLayer.new(GroundOutside.AREA, _outside.paint)
	add_child(_outside_layer)
	add_child(PixelLayer.new(_stand_area(), _paint_stands))
	for kit: KitData in [home, away]:
		_shirts.append([kit.primary, kit.primary.darkened(0.18), kit.primary.darkened(0.08), kit.secondary])
	add_child(_build_spectators())


func plan() -> GroundPlan:
	return _plan


## The people in the stand behind a goal, as seen from in front of it (see PenaltyGround). They cheer with the
## others. Call after dress().
func people_behind(view: HeadOn) -> MultiMeshInstance2D:
	var s := _plan.behind_goal(view.end)
	var seats: Array[Dictionary] = []
	for row in range(s.rows - 1, -1, -1):   # the back first
		var at := SEAT_STEP * (0.5 if row % 2 == 0 else 0.9)
		while at < s.length:
			if _rng.randf() < _occasion.filled * s.filled:
				var seat := _spectator(s, row, at + _rng.randf_range(-2.0, 2.0))
				var world := s.start + s.out * (row + 0.5) * GroundPlan.ROW_DEPTH + s.along * at
				var size := view.scale_at(world) * PixelLayer.PIXEL
				seat["transform"] = Transform2D(0.0, Vector2(size, size), 0.0, view.spot(world, s.height(row)))
				seats.append(seat)
			at += SEAT_STEP
	var node := _show_people(seats)
	_behind_goals.append(node.multimesh)
	if _is_empty:
		node.multimesh.visible_instance_count = 0
	return node


## Canvas positions of the floodlights.
func lamps() -> Array[Vector2]:
	return _plan.lamps()


## The light on the stands and on what lies outside. Call after dress().
func light_up(stands: Color, outside: Color, is_evening: bool) -> void:
	modulate = stands
	var lit := ShaderMaterial.new()
	lit.shader = _OUTSIDE_LIGHT
	# The whole ground is tinted already, so this is only what the outside has on top.
	lit.set_shader_parameter("light", Vector3(outside.r / stands.r, outside.g / stands.g, outside.b / stands.b))
	lit.set_shader_parameter("window", GroundOutside.LIT)
	lit.set_shader_parameter("window_light", Vector3(1.0 / stands.r, 1.0 / stands.g, 1.0 / stands.b))
	_outside_layer.material = lit
	_outside.is_evening = is_evening
	_shader_material.set_shader_parameter("flashes", FLASHES if is_evening or _occasion.is_final else 0.0)


## It is raining, or not: put the umbrellas up.
func shelter(is_raining: bool) -> void:
	_shader_material.set_shader_parameter("umbrellas", UMBRELLAS if is_raining else 0.0)


## Nobody has come, as on the training ground.
func empty_stands() -> void:
	_is_empty = true
	for people: MultiMesh in _behind_goals + [_spectators]:
		people.visible_instance_count = 0


## `team` (0 = home, 1 = away) scored: its supporters jump up, then settle again.
func cheer(team: int, is_goal: bool) -> void:
	cued.emit(&"cheer", [team, is_goal])
	_cheering[team] = 1.3 if is_goal else 0.75
	set_process(true)


## Something short of a score has some of `team`'s supporters on their feet: about `share` of them.
func stir(team: int, share: float) -> void:
	cued.emit(&"stir", [team, share])
	_cheering[team] = maxf(_cheering[team], share)
	set_process(true)


func _process(delta: float) -> void:
	_cheering = (_cheering - Vector2.ONE * CHEER_FADE * delta).max(Vector2.ZERO)
	_shader_material.set_shader_parameter("cheering", _cheering)
	if _cheering == Vector2.ZERO:
		set_process(false)


func _draw() -> void:
	# Beyond the ground, however far the camera sees.
	draw_rect(GroundOutside.AREA.grow(4000.0), GroundOutside.BASE[_plan.outside if _plan != null else 0])


func _stand_area() -> Rect2:
	var area := Rect2()
	for foot in _plan.pylons():
		area = area.expand(PitchProjection.at_height(foot, GroundPlan.PYLON_HEIGHT + 30.0))
	for s in _plan.stands:
		for at: float in [0.0, s.length]:
			for row: float in [0.0, float(s.rows)]:
				area = area.expand(s.spot(row, at, 0.0))
				area = area.expand(s.spot(row, at, s.height(row)) - Vector2(0.0, WALL_HEIGHT + ROOF_DEPTH))
	return area.grow(PixelLayer.PIXEL * 2.0)


## Offsets along a stand where its stairways start.
func _aisles(s: GroundPlan.Stand) -> Array[float]:
	var out: Array[float] = []
	if s.is_bank:
		return out
	var count := maxi(1, roundi(s.length / AISLE_EVERY))
	for i in range(1, count):
		out.append(s.length * i / count - AISLE_WIDTH * 0.5)
	return out


# ── Painting the stands ───────────────────────────────────────────────────────

func _paint_stands(on: CanvasItem) -> void:
	for s in _plan.stands:
		var tread := C_BANK if s.is_bank else C_TREAD
		var tread_alt := C_BANK_ALT if s.is_bank else C_TREAD_ALT
		var riser := C_BANK_STEP if s.is_bank else C_RISER
		for row in s.rows:
			var high := s.height(row)
			_quad(on, s.spot(row, 0.0, high), s.spot(row, s.length, high),
					s.spot(row + 1, s.length, high), s.spot(row + 1, 0.0, high),
					tread if row % 2 == 0 else tread_alt)
			if s.rise > 0.0:
				var low := s.height(row - 1)
				_quad(on, s.spot(row, 0.0, low), s.spot(row, s.length, low),
						s.spot(row, s.length, high), s.spot(row, 0.0, high),
						C_TIER if row == s.upper_from else riser)
				if row == s.upper_from:
					PixelLayer.line(on, s.spot(row, 0.0, high), s.spot(row, s.length, high), C_FASCIA)
			else:
				PixelLayer.line(on, s.spot(row, 0.0, 0.0), s.spot(row, s.length, 0.0),
						C_TIER if row == s.upper_from else riser, 4 if row == s.upper_from else 1)
			for at in _aisles(s):
				_quad(on, s.spot(row + 0.25, at, high), s.spot(row + 0.25, at + AISLE_WIDTH, high),
						s.spot(row + 0.85, at + AISLE_WIDTH, high), s.spot(row + 0.85, at, high), C_AISLE)
		if s.rise > 0.0 and not s.is_bank:
			_paint_wall(on, s)
		_paint_front(on, s)
	for foot in _plan.pylons():
		_paint_pylon(on, foot)


## The back wall, and the roof if there is one. The roof is seen from above, behind the last row,
## so that it hides nobody.
func _paint_wall(on: CanvasItem, s: GroundPlan.Stand) -> void:
	var up := Vector2(0.0, -WALL_HEIGHT)
	var high := s.height(s.rows - 1)
	var a := s.spot(s.rows, 0.0, high)
	var b := s.spot(s.rows, s.length, high)
	_quad(on, a, b, b + up, a + up, C_WALL)
	if not s.has_roof:
		PixelLayer.line(on, a + up, b + up, C_WALL_TRIM, 2)
		return
	var posts := maxi(1, roundi(s.length / ROOF_POST_EVERY))
	for i in posts + 1:
		var foot := a.lerp(b, float(i) / posts)
		PixelLayer.line(on, foot, foot + up, C_WALL_TRIM, 1)
	# Back and up the screen for the far stand; outwards for the ends.
	var back := s.spot(s.rows + ROOF_DEPTH / GroundPlan.ROW_DEPTH, 0.0, high) - a + up * 0.35
	_quad(on, a + up, b + up, b + up + back, a + up + back, C_ROOF)
	for i in posts * 3:
		var at := (a + up).lerp(b + up, float(i) / (posts * 3))
		PixelLayer.line(on, at, at + back, C_ROOF_RIB, 1)
	PixelLayer.line(on, a + up + back, b + up + back, C_WALL_TRIM, 1)
	PixelLayer.line(on, a + up, b + up, C_FASCIA, 3)


## What is along the front of a stand: advertising boards, or a rail. The near ones are seen from
## behind.
func _paint_front(on: CanvasItem, s: GroundPlan.Stand) -> void:
	var count := maxi(1, roundi(s.length / BOARD_LENGTH))
	for i in count:
		var a := s.start + s.along * s.length * i / count
		var b := s.start + s.along * s.length * (i + 1) / count
		if fposmod(i * 0.618, 1.0) >= _plan.boards:
			_paint_rail(on, a, b)
			continue
		var colour := C_RISER if s.from_behind else BOARD_COLOURS[i % BOARD_COLOURS.size()]
		_board(on, a, b, 0.0, 1.0, colour)
		if not s.from_behind:
			# A plain band of contrast, so they read as signs without naming anyone.
			var ink := BOARD_COLOURS[(i + 1) % BOARD_COLOURS.size()]
			_board(on, a.lerp(b, 0.2), a.lerp(b, 0.8), 0.38, 0.66, ink)
		PixelLayer.line(on, PitchProjection.at_height(a, BOARD_HEIGHT),
				PitchProjection.at_height(b, BOARD_HEIGHT), C_WALL_TRIM)


func _paint_pylon(on: CanvasItem, foot: Vector2) -> void:
	var top := PitchProjection.at_height(foot, GroundPlan.PYLON_HEIGHT)
	var base := PitchProjection.ground(foot)
	for side: float in [-5.0, 5.0]:
		PixelLayer.line(on, base + Vector2(side, 0.0), top + Vector2(side * 0.4, 0.0), C_WALL_TRIM, 2)
	var steps := int(base.distance_to(top) / 16.0)
	for i in steps:
		var a := base.lerp(top, float(i) / steps)
		var b := base.lerp(top, float(i + 1) / steps)
		var wide := lerpf(5.0, 2.0, float(i) / steps)
		PixelLayer.line(on, a + Vector2(-wide, 0.0), b + Vector2(wide, 0.0), C_WALL_TRIM)
	var panel := Rect2(top - Vector2(24.0, 13.0), Vector2(48.0, 26.0))
	on.draw_rect(panel, C_WALL)
	for i in 8:
		on.draw_rect(Rect2(panel.position + Vector2(3.0 + (i % 4) * 11.0, 3.0 + (i / 4) * 11.0), Vector2(8.0, 8.0)), C_LAMP)


func _paint_rail(on: CanvasItem, a: Vector2, b: Vector2) -> void:
	for i in 3:
		var post := a.lerp(b, i / 3.0)
		PixelLayer.line(on, PitchProjection.ground(post), PitchProjection.at_height(post, BOARD_HEIGHT), C_RAIL)
	PixelLayer.line(on, PitchProjection.at_height(a, BOARD_HEIGHT),
			PitchProjection.at_height(b, BOARD_HEIGHT), C_RAIL)


func _board(on: CanvasItem, a: Vector2, b: Vector2, low: float, high: float, colour: Color) -> void:
	_quad(on, PitchProjection.at_height(a, BOARD_HEIGHT * low), PitchProjection.at_height(b, BOARD_HEIGHT * low),
			PitchProjection.at_height(b, BOARD_HEIGHT * high), PitchProjection.at_height(a, BOARD_HEIGHT * high), colour)


func _quad(on: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, colour: Color) -> void:
	# Two triangles rather than draw_colored_polygon, which rejects quads this view flattens.
	on.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([colour, colour, colour]), PackedVector2Array())
	on.draw_primitive(PackedVector2Array([a, c, d]), PackedColorArray([colour, colour, colour]), PackedVector2Array())


# ── Spectators ────────────────────────────────────────────────────────────────

func _build_spectators() -> MultiMeshInstance2D:
	var seats: Array[Dictionary] = []
	for s in _plan.stands:
		var aisles := _aisles(s)
		var empty := 1.0 - _occasion.filled * s.filled
		for row in s.rows:
			var at := SEAT_STEP * (0.5 if row % 2 == 0 else 0.9)
			while at < s.length - SEAT_STEP * 0.4:
				if not _in_aisle(aisles, at) and _rng.randf() > empty:
					seats.append(_spectator(s, row, at + _rng.randf_range(-2.0, 2.0)))
				at += SEAT_STEP
	# Furthest from the camera first, so nearer rows overlap the ones behind.
	seats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["depth"] < b["depth"])
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = _SHADER
	_shader_material.set_shader_parameter("kit", _KIT)
	_shader_material.set_shader_parameter("cells", Vector2(POSES, LOOKS * 2.0))
	_shader_material.set_shader_parameter("dim", DIM)
	var node := _show_people(seats)
	_spectators = node.multimesh
	return node


## One node that draws all of `seats`, from _spectator(), in that order.
func _show_people(seats: Array[Dictionary]) -> MultiMeshInstance2D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _spectator_quad()
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform_2d(i, seats[i]["transform"])
		var side: int = seats[i]["custom"].b
		var pick: int = seats[i]["pick"]
		mm.set_instance_color(i, _shirts[side][pick % 4] if side < 2 else OTHER_SHIRTS[pick % OTHER_SHIRTS.size()])
		mm.set_instance_custom_data(i, seats[i]["custom"])
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	node.texture   = _BODY
	node.material  = _shader_material
	return node


func _in_aisle(aisles: Array[float], at: float) -> bool:
	for a in aisles:
		if at > a - SEAT_STEP * 0.4 and at < a + AISLE_WIDTH + SEAT_STEP * 0.4:
			return true
	return false


## One spectator. Home support fills the left of the ground and away the right, mixing where they
## meet, with neutrals throughout. The fewer the away supporters, the further right they start.
func _spectator(s: GroundPlan.Stand, row: int, at: float) -> Dictionary:
	var world := s.start + s.out * (row + 0.5) * GroundPlan.ROW_DEPTH + s.along * at
	var side := 2
	if _rng.randf() > 0.3:
		var lean := clampf(_occasion.away_share + world.x / PitchGeometry.HALF_LENGTH * 0.45, 0.04, 0.96)
		side = 1 if _rng.randf() < lean else 0
	var look := _rng.randi() % LOOKS + (LOOKS if s.from_behind else 0)
	var size := PitchProjection.scale_at(world.y) * PixelLayer.PIXEL
	return {
		"depth": world.y,
		"transform": Transform2D(0.0, Vector2(size, size), 0.0, s.spot(row + 0.5, at, s.height(row))),
		"pick": _rng.randi(),
		"custom": Color(look, _rng.randf(), side, 0.0 if s.has_roof and row >= s.rows / 2 else 1.0),
	}


## A quad one atlas cell in size, with its origin at the spectator's feet.
func _spectator_quad() -> ArrayMesh:
	var x := CELL.x * 0.5
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([
		Vector2(-x, -CELL.y), Vector2(x, -CELL.y), Vector2(x, 0.0), Vector2(-x, 0.0)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
