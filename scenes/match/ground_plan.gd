class_name GroundPlan
extends RefCounted
## GroundPlan — how each MatchOccasion.Ground is laid out: which stands it has, how many rows,
## roofs, floodlights and what lies outside. Crowd builds the ground from it.
## Distances are world px on the flat plane, as in PitchGeometry.

const GAP := PitchGeometry.RUN_OFF   # grass between the lines and the front of the stands
# Sized from the pixel, so people stay the same size as the players and just as closely
# packed if SPRITE_HEIGHT changes.
const ROW_DEPTH   := 14.4 * PixelLayer.PIXEL   # from one terrace step to the next
const ROW_RISE    := 5.0 * PixelLayer.PIXEL    # and how much higher it is. The near stand is
											   # drawn flat, or it would climb over the pitch.
const PYLON_HEIGHT := 250.0
const ROOF_LAMP_EVERY := 210.0
const TIER_STEP := 30.0     # how much higher an upper tier starts

enum Outside { COUNTRY, TOWN, CITY }


## One side of the ground, described by the pitch edge it faces. `start` is a front corner,
## `out` points away from the pitch and `along` runs down its length.
class Stand:
	var start: Vector2
	var along: Vector2
	var out: Vector2
	var length: float
	var rows: int
	var rise := ROW_RISE       # height gained per row
	var from_behind := false
	var is_bank := false       # grass, where people stand
	var has_roof := false
	var upper_from := 1000     # the row where the upper tier starts
	var filled := 1.0          # how full it is, next to the best stand in the ground

	## Height of a row's floor.
	func height(row: float) -> float:
		return row * rise + (TIER_STEP if row >= upper_from and rise > 0.0 else 0.0)

	## Canvas position of a point `at` px along it and `row` steps back, `height` px up.
	func spot(row: float, at: float, high: float) -> Vector2:
		return PitchProjection.at_height(start + out * row * ROW_DEPTH + along * at, high)

	func depth() -> float:
		return rows * ROW_DEPTH


var stands: Array[Stand] = []   # in the order to paint them, the furthest from the camera first
var outside := Outside.TOWN
var has_pylons := false         # floodlights on a pole at each far corner; else along the roof
var boards := 1.0               # share of the front that has advertising boards; a rail elsewhere


static func of(ground: MatchOccasion.Ground) -> GroundPlan:
	var plan := GroundPlan.new()
	match ground:
		MatchOccasion.Ground.PARISH:
			plan.outside = Outside.COUNTRY
			plan.boards = 0.25
			plan._ring(2, 2, 2, 0.35, true)
			var stand := plan._add(Vector2(-300.0, -_edge().y), Vector2.RIGHT, Vector2.UP, 520.0, 5)
			stand.has_roof = true
			# It stands in the bank, which was painted first: paint it straight after.
			plan.stands.insert(1, plan.stands.pop_back())
		MatchOccasion.Ground.TOWN:
			plan.has_pylons = true
			plan.boards = 0.7
			plan._ring(7, 4, 5, 0.75, false)
			plan.stands[0].has_roof = true
			plan.stands[0].filled = 1.0
		MatchOccasion.Ground.COUNTY:
			plan.has_pylons = true
			plan._ring(14, 14, 14, 1.0, false)
			plan.stands[0].has_roof = true
		MatchOccasion.Ground.NATIONAL:
			plan.outside = Outside.CITY
			plan._ring(22, 20, 20, 1.0, false)
			for s in plan.stands:
				s.has_roof = not s.from_behind
				s.upper_from = 10
			plan.stands[1].upper_from = 1000   # the old terrace behind one goal: a single slope
			plan.stands[1].has_roof = false
	return plan


## A stand on every side: the far one, both ends, then the near one.
func _ring(far: int, ends: int, near: int, filled: float, is_bank: bool) -> void:
	var edge := _edge()
	var corner := edge.x + ends * ROW_DEPTH
	_add(Vector2(-corner, -edge.y), Vector2.RIGHT, Vector2.UP, corner * 2.0, far)
	_add(Vector2(-edge.x, -edge.y), Vector2.DOWN, Vector2.LEFT, edge.y * 2.0, ends)
	_add(Vector2(edge.x, -edge.y), Vector2.DOWN, Vector2.RIGHT, edge.y * 2.0, ends)
	var front := _add(Vector2(-corner, edge.y), Vector2.RIGHT, Vector2.DOWN, corner * 2.0, near)
	front.from_behind = true
	front.rise = 0.0
	for s in stands:
		s.filled = filled
		s.is_bank = is_bank


func _add(start: Vector2, along: Vector2, out: Vector2, length: float, rows: int) -> Stand:
	var s := Stand.new()
	s.start  = start
	s.along  = along
	s.out    = out
	s.length = length
	s.rows   = rows
	stands.append(s)
	return s


## The stand behind the goal at `end`: 1 for the right of the usual view, -1 for the left.
func behind_goal(end: float) -> Stand:
	for s in stands:
		if s.out.x == end:
			return s
	return stands[0]


## Half-extents of the grass inside the stands.
static func _edge() -> Vector2:
	return Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH) + Vector2.ONE * GAP


## Where the floodlight pylons stand, on the flat plane.
func pylons() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if has_pylons:
		var corner := outer() + Vector2(40.0, 30.0)
		out = [Vector2(-corner.x, -corner.y), Vector2(corner.x, -corner.y),
				Vector2(-corner.x, corner.y * 0.35), Vector2(corner.x, corner.y * 0.35)]
	return out


## Canvas positions of the lamps.
func lamps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for foot in pylons():
		out.append(PitchProjection.at_height(foot, PYLON_HEIGHT))
	if out.is_empty():
		for s in stands:
			if s.has_roof and outside == Outside.CITY:
				var count := roundi(s.length / ROOF_LAMP_EVERY)
				for i in count:
					out.append(s.spot(s.rows, s.length * (i + 0.5) / count, s.height(s.rows - 1)) - Vector2(0.0, 46.0))
	return out


## Half-extents of everything inside the outer walls.
func outer() -> Vector2:
	var out := Vector2.ZERO
	for s in stands:
		out = out.max((s.start + s.out * s.depth()).abs())
	return out
