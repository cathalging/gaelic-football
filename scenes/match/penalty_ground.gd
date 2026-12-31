class_name PenaltyGround
extends Node2D
## PenaltyGround — what is behind a penalty seen head-on: the grass and its lines, the stand behind the goal with
## the crowd in it, and the sky. PRESENTATION ONLY. Drawn from the same GroundPlan and PitchGeometry as the
## usual view, once, as the match opens.

const Crowd := preload("res://scenes/match/crowd.gd")
const Pitch := preload("res://scenes/match/pitch.gd")

const REACH := 460.0         # units painted either side of the middle, for a wide screen
const ABOVE_TOP := 60.0      # … above the top, and below the bottom
const BELOW := 340.0
const WIDE := 420.0          # flat px of the stand either side of the goal
const BLADES := 2600         # tufts of grass
const LINE := 2.0            # flat px that a line is wide
const BOARD := 70.0          # flat px that an advertising board is long
const TREES := 46

const C_SKY := Color8(134, 178, 214)
const C_NIGHT := Color8(20, 24, 44)
const C_TREE := Color8(30, 70, 44)
const C_TREE_LIT := Color8(42, 88, 50)

var _view: HeadOn
var _plan: GroundPlan
var _is_evening := false


## `crowd` is where the stands and the people in them come from, and `grass_light` what the weather does to the grass.
func _init(view: HeadOn, crowd: Node2D, grass_light: Color, is_evening: bool) -> void:
	_view = view
	_plan = crowd.plan()
	_is_evening = is_evening
	var area := Rect2(-REACH, -ABOVE_TOP, REACH * 2.0, BELOW + ABOVE_TOP)
	add_child(PixelLayer.new(area, _paint_sky))
	var stand := PixelLayer.new(area, _paint_stand)
	stand.modulate = crowd.modulate
	add_child(stand)
	var people: Node2D = crowd.people_behind(view)
	people.modulate = crowd.modulate
	add_child(people)
	var grass := PixelLayer.new(area, _paint_grass)
	grass.modulate = grass_light
	add_child(grass)


# ── Sky, and what is outside ──────────────────────────────────────────────────

func _paint_sky(on: CanvasItem) -> void:
	on.draw_rect(Rect2(-REACH, -ABOVE_TOP, REACH * 2.0, BELOW + ABOVE_TOP), C_NIGHT if _is_evening else C_SKY)
	if _plan.outside != GroundPlan.Outside.COUNTRY:
		return   # there is a wall at the back of the stand, higher than the screen
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x7EE5
	var dark := 0.45 if _is_evening else 0.0
	on.draw_rect(Rect2(-REACH, -ABOVE_TOP, REACH * 2.0, BELOW + ABOVE_TOP), C_TREE.darkened(dark + 0.35))
	var s := _plan.behind_goal(_view.end)
	for row: float in [6.0, 3.0]:   # steps behind the bank
		for i in TREES:
			var foot := _at(s, s.rows + row, 0.0, 0.0)
			foot.x = lerpf(-REACH, REACH, (i + rng.randf()) / TREES)
			var wide := rng.randf_range(10.0, 17.0)
			var top := foot.y - rng.randf_range(62.0, 96.0) - row * 4.0
			var shade := dark + row * 0.05
			on.draw_rect(Rect2(foot.x - wide, top, wide * 2.0, foot.y - top), C_TREE.darkened(shade))
			on.draw_circle(Vector2(foot.x, top), wide, C_TREE.darkened(shade))
			for leaf in 5:
				on.draw_circle(Vector2(foot.x + rng.randf_range(-0.7, 0.5) * wide, top + rng.randf_range(-6.0, 50.0)),
						rng.randf_range(2.5, 5.5), C_TREE_LIT.darkened(shade))


# ── The stand ─────────────────────────────────────────────────────────────────

func _paint_stand(on: CanvasItem) -> void:
	var s := _plan.behind_goal(_view.end)
	var back := s.height(s.rows - 1)
	if not s.is_bank:
		_wall(on, s, s.rows, back, back + Crowd.WALL_HEIGHT, Crowd.C_WALL)
		if s.has_roof:
			_wall(on, s, s.rows, back + Crowd.WALL_HEIGHT, back + Crowd.WALL_HEIGHT + 16.0, Crowd.C_ROOF)
			_wall(on, s, s.rows, back + Crowd.WALL_HEIGHT - 3.0, back + Crowd.WALL_HEIGHT, Crowd.C_FASCIA)
	for row in range(s.rows - 1, -1, -1):   # the back first, as each one hides the foot of the one behind
		var high := s.height(row)
		var tread := (Crowd.C_BANK if row % 2 == 0 else Crowd.C_BANK_ALT) if s.is_bank \
				else (Crowd.C_TREAD if row % 2 == 0 else Crowd.C_TREAD_ALT)
		_quad(on, _at(s, row, -WIDE, high), _at(s, row, WIDE, high), _at(s, row + 1.0, WIDE, high),
				_at(s, row + 1.0, -WIDE, high), tread)
		_wall(on, s, row, s.height(row - 1) if row > 0 else 0.0, high,
				Crowd.C_BANK_STEP if s.is_bank else Crowd.C_TIER if row == s.upper_from else Crowd.C_RISER)


func _paint_boards(on: CanvasItem) -> void:
	var s := _plan.behind_goal(_view.end)
	for i in ceili(WIDE * 2.0 / BOARD):
		var from := -WIDE + i * BOARD
		var to := from + BOARD
		if fposmod(i * 0.618, 1.0) >= _plan.boards:
			for post in 3:
				var x := lerpf(from, to, post / 3.0)
				PixelLayer.line(on, _at(s, 0.0, x, 0.0), _at(s, 0.0, x, Crowd.BOARD_HEIGHT), Crowd.C_RAIL)
			PixelLayer.line(on, _at(s, 0.0, from, Crowd.BOARD_HEIGHT), _at(s, 0.0, to, Crowd.BOARD_HEIGHT), Crowd.C_RAIL)
			continue
		_board(on, s, from, to, 0.0, 1.0, Crowd.BOARD_COLOURS[i % Crowd.BOARD_COLOURS.size()])
		_board(on, s, from + BOARD * 0.2, to - BOARD * 0.2, 0.36, 0.66, Crowd.BOARD_COLOURS[(i + 1) % Crowd.BOARD_COLOURS.size()])
		PixelLayer.line(on, _at(s, 0.0, from, Crowd.BOARD_HEIGHT), _at(s, 0.0, to, Crowd.BOARD_HEIGHT), Crowd.C_WALL_TRIM)


func _board(on: CanvasItem, s: GroundPlan.Stand, from: float, to: float, low: float, high: float, colour: Color) -> void:
	_quad(on, _at(s, 0.0, from, Crowd.BOARD_HEIGHT * low), _at(s, 0.0, to, Crowd.BOARD_HEIGHT * low),
			_at(s, 0.0, to, Crowd.BOARD_HEIGHT * high), _at(s, 0.0, from, Crowd.BOARD_HEIGHT * high), colour)


func _wall(on: CanvasItem, s: GroundPlan.Stand, row: float, low: float, high: float, colour: Color) -> void:
	_quad(on, _at(s, row, -WIDE, low), _at(s, row, WIDE, low), _at(s, row, WIDE, high), _at(s, row, -WIDE, high), colour)


## `row` steps back in the stand, and `across` px from the middle of the goal.
func _at(s: GroundPlan.Stand, row: float, across: float, height: float) -> Vector2:
	return _view.spot(Vector2(s.start.x + s.out.x * row * GroundPlan.ROW_DEPTH, across), height)


# ── The grass ─────────────────────────────────────────────────────────────────

func _paint_grass(on: CanvasItem) -> void:
	var colours := Pitch.GRASS_COLOURS
	var line := PitchGeometry.HALF_LENGTH
	var stripe := line * 2.0 / roundf(line * 2.0 / Pitch.STRIPE_W)
	_strip(on, line, line + PitchGeometry.RUN_OFF, colours["outside_a"])
	for i in 4:
		_strip(on, line - stripe * (i + 1), line - stripe * i, colours["light_a" if i % 2 == 0 else "dark_a"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x96A55
	for i in BLADES:
		var at := Vector2(_view.end * (line + PitchGeometry.RUN_OFF - rng.randf() * 330.0), rng.randf_range(-420.0, 420.0))
		var from_goal := Vector2(line - at.x * _view.end, at.y * 0.8)
		var from_spot := Vector2(from_goal.x - Referee.PENALTY_DIST, at.y).length()
		var is_worn := from_goal.x > 0.0 and (from_goal.length() < Pitch.GOAL_WEAR * 0.75 * rng.randf() or from_spot < 16.0 * rng.randf())
		var is_light := int(floorf(from_goal.x / stripe)) % 2 == 0
		var colour: Color = colours["worn"] if is_worn else colours["outside_b"] if from_goal.x < 0.0 \
				else colours["light_b" if is_light else "dark_b"]
		var tuft := PixelLayer.snapped_px(_view.spot(at))
		on.draw_rect(Rect2(tuft, Vector2(3.0 if is_worn else 1.0, 1.0 if is_worn else 2.0) * PixelLayer.PIXEL), colour)
	on.draw_colored_polygon(PackedVector2Array([_ground(0.0, -PitchGeometry.GOAL_HW), _ground(0.0, PitchGeometry.GOAL_HW),
			_ground(-PitchGeometry.GOAL_DEPTH, PitchGeometry.GOAL_HW), _ground(-PitchGeometry.GOAL_DEPTH, -PitchGeometry.GOAL_HW)]),
			GoalArt.C_NET_FLOOR)
	_line(on, 0.0, -PitchGeometry.HALF_WIDTH, 0.0, PitchGeometry.HALF_WIDTH)
	for box: Vector2 in [Vector2(Pitch.SMALL_SQ_DEPTH, Pitch.SMALL_SQ_HW), Vector2(Pitch.LARGE_SQ_DEPTH, Pitch.LARGE_SQ_HW)]:
		_line(on, 0.0, -box.y, box.x, -box.y)
		_line(on, 0.0, box.y, box.x, box.y)
		_line(on, box.x, -box.y, box.x, box.y)
	for out: float in [Pitch.LINES_FROM_END[0]]:
		_line(on, out, -PitchGeometry.HALF_WIDTH, out, PitchGeometry.HALF_WIDTH)
	_paint_boards(on)


## Grass from one distance from halfway to another, right across.
func _strip(on: CanvasItem, from: float, to: float, colour: Color) -> void:
	var near := _view.spot(Vector2(from * _view.end, 0.0)).y
	var far := _view.spot(Vector2(to * _view.end, 0.0)).y
	on.draw_rect(Rect2(-REACH, far, REACH * 2.0, minf(near, BELOW) - far + 1.0), colour)


## A spot `out` px from the end line and `across` from the middle of the goal.
func _ground(out: float, across: float) -> Vector2:
	return _view.spot(Vector2(_view.end * (PitchGeometry.HALF_LENGTH - out), across))


func _line(on: CanvasItem, out_a: float, across_a: float, out_b: float, across_b: float) -> void:
	var wide := (Vector2(out_b, across_b) - Vector2(out_a, across_a)).normalized().orthogonal() * LINE * 0.5
	_quad(on, _ground(out_a + wide.x, across_a + wide.y), _ground(out_b + wide.x, across_b + wide.y),
			_ground(out_b - wide.x, across_b - wide.y), _ground(out_a - wide.x, across_a - wide.y), Pitch.C_LINE)


static func _quad(on: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, colour: Color) -> void:
	var colours := PackedColorArray([colour, colour, colour])
	on.draw_primitive(PackedVector2Array([a, b, c]), colours, PackedVector2Array())
	on.draw_primitive(PackedVector2Array([a, c, d]), colours, PackedVector2Array())
