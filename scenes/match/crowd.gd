extends Node2D
## Crowd — the stands around the pitch and the people in them, in pixel art. Purely for
## atmosphere. Projected through PitchProjection like the pitch, so the far stand rises
## behind play and the near one is seen from behind. Sits under the pitch (z_index -2).
##
## The stands are painted once (see PixelLayer). The spectators are one MultiMesh that the
## GPU animates (crowd.gdshader), so they cost nothing per frame here.

# Pitch half-extents — single source of truth in PitchGeometry.
const HALF_LENGTH := PitchGeometry.HALF_LENGTH
const HALF_WIDTH  := PitchGeometry.HALF_WIDTH

const STAND_GAP   := PitchGeometry.RUN_OFF   # grass between the lines and the advertising boards
const STAND_DEPTH := 234.0  # how far the terraces run back
# Sized from the pixel, so people stay the same size as the players and just as closely
# packed if SPRITE_HEIGHT changes.
const ROW_DEPTH   := 14.4 * PixelLayer.PIXEL   # from one terrace step to the next
const ROW_RISE    := 5.0 * PixelLayer.PIXEL    # and how much higher it is. The near stand is
											   # drawn flat, or it would climb over the pitch.
const SEAT_STEP   := 11.6 * PixelLayer.PIXEL   # between spectators along a row
const ROWS        := int(STAND_DEPTH / ROW_DEPTH)
const AISLE_EVERY := 260.0  # a stairway this often along a stand …
const AISLE_WIDTH := 14.0 * PixelLayer.PIXEL
const EMPTY_SEATS := 0.12   # share of seats left empty
const BOARD_HEIGHT := 13.0
const BOARD_LENGTH := 90.0
const WALL_HEIGHT  := 46.0  # back wall above the last row of the far and end stands

const CELL  := Vector2(13.0, 18.0)   # one spectator in crowd.png
const LOOKS := 6                     # rows in the atlas, front view; the back view follows
const DIM   := 0.72                  # the crowd is darkened so play stands out
const CHEER_FADE := 0.28             # excitement lost per second

const C_OUTSIDE   := Color8(26, 28, 40)
const C_TREAD     := Color8(74, 78, 94)
const C_TREAD_ALT := Color8(68, 72, 88)
const C_RISER     := Color8(48, 50, 66)
const C_AISLE     := Color8(104, 108, 122)
const C_WALL      := Color8(40, 42, 58)
const C_WALL_TRIM := Color8(88, 94, 116)
const BOARD_COLOURS: Array[Color] = [
	Color8(36, 74, 140), Color8(222, 224, 230), Color8(28, 104, 84), Color8(214, 160, 46),
	Color8(140, 40, 48),
]

const OTHER_SHIRTS: Array[Color] = [
	Color8(214, 214, 222), Color8(96, 100, 116), Color8(66, 110, 82), Color8(196, 164, 92),
	Color8(62, 58, 78),
]

const _SHADER := preload("res://scenes/match/crowd.gdshader")
const _BODY   := preload("res://assets/sprites/stadium/crowd.png")
const _KIT    := preload("res://assets/sprites/stadium/crowd_kit.png")

## The supporters did something, so that a computer that only shows the match can have them do the
## same (see MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

var _rng := RandomNumberGenerator.new()
var _cheering := Vector2.ZERO   # home, away
var _shader_material: ShaderMaterial = null
var _spectators: MultiMesh = null
var _seats: Array[Dictionary] = []


func _ready() -> void:
	z_index = -2   # behind the pitch surface (pitch sits at -1)
	_rng.seed = 0xC0FFEE   # fixed so the crowd looks the same every match
	add_child(PixelLayer.new(_stand_area(), _paint_stands))
	add_child(_build_spectators())
	set_process(false)


## Put each side's supporters in their team's colours.
func dress(home: KitData, away: KitData) -> void:
	var shirts: Array[Array] = []
	for kit: KitData in [home, away]:
		shirts.append([kit.primary, kit.primary.darkened(0.18), kit.primary.darkened(0.08), kit.secondary])
	for i in _seats.size():
		var side: int = _seats[i]["custom"].b
		if side < 2:
			_spectators.set_instance_color(i, shirts[side][_seats[i]["pick"] % 4])


## Nobody has come, as on the training ground.
func empty_stands() -> void:
	_spectators.visible_instance_count = 0


## `team` (0 = home, 1 = away) scored: its supporters jump up, then settle again.
func cheer(team: int, is_goal: bool) -> void:
	cued.emit(&"cheer", [team, is_goal])
	_cheering[team] = 1.3 if is_goal else 0.75
	set_process(true)


func _process(delta: float) -> void:
	_cheering = (_cheering - Vector2.ONE * CHEER_FADE * delta).max(Vector2.ZERO)
	_shader_material.set_shader_parameter("cheering", _cheering)
	if _cheering == Vector2.ZERO:
		set_process(false)


func _draw() -> void:
	# Beyond the ground, however far the camera sees.
	draw_rect(_stand_area().grow(4000.0), C_OUTSIDE)


# ── Stand layout ──────────────────────────────────────────────────────────────
# A stand is described by the pitch edge it faces. `edge` is where its front row starts,
# `out` points away from the pitch and `along` runs down its length.

class Stand:
	var start: Vector2     # front corner
	var along: Vector2
	var out: Vector2
	var length: float
	var rise: float        # height gained per row
	var from_behind := false


func _stands() -> Array[Stand]:
	var x := HALF_LENGTH + STAND_GAP
	var y := HALF_WIDTH + STAND_GAP
	var depth := ROWS * ROW_DEPTH
	# Painted in this order: the far stand, both ends, then the near one.
	return [
		_stand(Vector2(-x - depth, -y), Vector2.RIGHT, Vector2.UP, (x + depth) * 2.0, ROW_RISE),
		_stand(Vector2(-x, -y), Vector2.DOWN, Vector2.LEFT, y * 2.0, ROW_RISE),
		_stand(Vector2(x, -y), Vector2.DOWN, Vector2.RIGHT, y * 2.0, ROW_RISE),
		_stand(Vector2(-x - depth, y), Vector2.RIGHT, Vector2.DOWN, (x + depth) * 2.0, 0.0),
	]


func _stand(start: Vector2, along: Vector2, out: Vector2, length: float, rise: float) -> Stand:
	var s := Stand.new()
	s.start  = start
	s.along  = along
	s.out    = out
	s.length = length
	s.rise   = rise
	s.from_behind = out == Vector2.DOWN
	return s


## Canvas position of a point in a stand: `row` steps back and `at` world px along it.
func _seat(s: Stand, row: float, at: float, height_row: float) -> Vector2:
	return PitchProjection.at_height(s.start + s.out * row * ROW_DEPTH + s.along * at,
			height_row * s.rise)


func _stand_area() -> Rect2:
	var area := Rect2()
	for s in _stands():
		for at: float in [0.0, s.length]:
			for row: float in [0.0, float(ROWS)]:
				area = area.expand(_seat(s, row, at, row))
				if s.rise > 0.0:
					area = area.expand(_seat(s, row, at, row) - Vector2(0.0, WALL_HEIGHT * 1.5))
	return area.grow(PixelLayer.PIXEL * 2.0)


## Offsets along a stand where its stairways start.
func _aisles(s: Stand) -> Array[float]:
	var out: Array[float] = []
	var count := maxi(1, roundi(s.length / AISLE_EVERY))
	for i in range(1, count):
		out.append(s.length * i / count - AISLE_WIDTH * 0.5)
	return out


# ── Painting the stands ───────────────────────────────────────────────────────

func _paint_stands(on: CanvasItem) -> void:
	for s in _stands():
		for row in ROWS:
			_quad(on, _seat(s, row, 0.0, row), _seat(s, row, s.length, row),
					_seat(s, row + 1, s.length, row), _seat(s, row + 1, 0.0, row),
					C_TREAD if row % 2 == 0 else C_TREAD_ALT)
			if s.rise > 0.0:
				_quad(on, _seat(s, row, 0.0, row - 1), _seat(s, row, s.length, row - 1),
						_seat(s, row, s.length, row), _seat(s, row, 0.0, row), C_RISER)
			else:
				PixelLayer.line(on, _seat(s, row, 0.0, 0.0), _seat(s, row, s.length, 0.0), C_RISER)
			for at in _aisles(s):
				_quad(on, _seat(s, row + 0.25, at, row), _seat(s, row + 0.25, at + AISLE_WIDTH, row),
						_seat(s, row + 0.85, at + AISLE_WIDTH, row), _seat(s, row + 0.85, at, row), C_AISLE)
		if s.rise > 0.0:
			_paint_wall(on, s)
		_paint_boards(on, s)


func _paint_wall(on: CanvasItem, s: Stand) -> void:
	var up := Vector2(0.0, -WALL_HEIGHT)
	var a := _seat(s, ROWS, 0.0, ROWS - 1)
	var b := _seat(s, ROWS, s.length, ROWS - 1)
	_quad(on, a, b, b + up, a + up, C_WALL)
	PixelLayer.line(on, a + up, b + up, C_WALL_TRIM, 2)


## Advertising boards along the front of a stand. The near ones are seen from behind.
func _paint_boards(on: CanvasItem, s: Stand) -> void:
	var count := maxi(1, roundi(s.length / BOARD_LENGTH))
	for i in count:
		var a := s.start + s.along * s.length * i / count
		var b := s.start + s.along * s.length * (i + 1) / count
		var colour := C_RISER if s.from_behind else BOARD_COLOURS[i % BOARD_COLOURS.size()]
		_board(on, a, b, 0.0, 1.0, colour)
		if not s.from_behind:
			# A plain band of contrast, so they read as signs without naming anyone.
			var ink := BOARD_COLOURS[(i + 1) % BOARD_COLOURS.size()]
			_board(on, a.lerp(b, 0.2), a.lerp(b, 0.8), 0.38, 0.66, ink)
	PixelLayer.line(on, PitchProjection.at_height(s.start, BOARD_HEIGHT),
			PitchProjection.at_height(s.start + s.along * s.length, BOARD_HEIGHT), C_WALL_TRIM)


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
	for s in _stands():
		var aisles := _aisles(s)
		for row in ROWS:
			var at := SEAT_STEP * (0.5 if row % 2 == 0 else 0.9)
			while at < s.length - SEAT_STEP * 0.4:
				if not _in_aisle(aisles, at) and _rng.randf() > EMPTY_SEATS:
					seats.append(_spectator(s, row, at + _rng.randf_range(-2.0, 2.0)))
				at += SEAT_STEP
	# Furthest from the camera first, so nearer rows overlap the ones behind.
	seats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["depth"] < b["depth"])

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _spectator_quad()
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform_2d(i, seats[i]["transform"])
		mm.set_instance_color(i, seats[i]["shirt"])
		mm.set_instance_custom_data(i, seats[i]["custom"])

	_shader_material = ShaderMaterial.new()
	_shader_material.shader = _SHADER
	_shader_material.set_shader_parameter("kit", _KIT)
	_shader_material.set_shader_parameter("cells", Vector2(4.0, LOOKS * 2.0))
	_shader_material.set_shader_parameter("dim", DIM)
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	_spectators = mm
	_seats = seats
	node.texture   = _BODY
	node.material  = _shader_material
	return node


func _in_aisle(aisles: Array[float], at: float) -> bool:
	for a in aisles:
		if at > a - SEAT_STEP * 0.4 and at < a + AISLE_WIDTH + SEAT_STEP * 0.4:
			return true
	return false


## One spectator. Home support fills the left of the ground and away the right, mixing in
## the middle, with neutrals throughout.
func _spectator(s: Stand, row: int, at: float) -> Dictionary:
	var world := s.start + s.out * (row + 0.5) * ROW_DEPTH + s.along * at
	var side := 2
	if _rng.randf() > 0.3:
		var lean := clampf(0.5 + world.x / HALF_LENGTH * 0.45, 0.04, 0.96)
		side = 1 if _rng.randf() < lean else 0
	var pick := _rng.randi()
	var look := _rng.randi() % LOOKS + (LOOKS if s.from_behind else 0)
	var size := PitchProjection.scale_at(world.y) * PixelLayer.PIXEL
	return {
		"depth": world.y,
		"transform": Transform2D(0.0, Vector2(size, size), 0.0, _seat(s, row + 0.5, at, row)),
		"pick": pick,
		"shirt": OTHER_SHIRTS[pick % OTHER_SHIRTS.size()],   # until dress()
		"custom": Color(look, _rng.randf(), side, 0.0),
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
