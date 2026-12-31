extends Node2D
## Goals — both goals, cut into parts that are depth-sorted with the players and the ball, so
## each part hides what is behind it and is hidden by what is in front. See GoalArt.
##
## Depth in the broadcast view is the flat y alone: the camera looks across the pitch from
## the near touchline. So every part is a node at its own y, and the match's y-sort does the
## rest. Keep them, the players, the referee and the ball at the same z_index.
##
## The net shakes when the ball gets to it. That goes by where the ball is drawn and nothing else, so it
## does the same in a replay and at another computer.

const HARD := 420.0        # px/s of a shot that shakes it the most
const LEAST := 0.35        # share of that for a ball that rolls in
const NEAR := 3.0          # px from the net that counts as there

## The ball to watch.
var ball: Ball = null
## How fast time goes, for a replay.
var pace := 1.0

var _nets: Array[NetShake] = [NetShake.new(), NetShake.new()]   # left, right
var _slices: Array[Array] = [[], []]                            # their PixelLayers
var _is_in_net := false
var _strength := 1.0
var _was_at := Vector2.ZERO
var _speed := 0.0


func _ready() -> void:
	y_sort_enabled = true
	for end in 2:
		var end_x := PitchGeometry.HALF_LENGTH * (-1.0 if end == 0 else 1.0)
		for side: float in [-1.0, 1.0]:
			_add_part(side * GoalArt.POST_DEPTH, GoalArt.upright_area(end_x, side),
					GoalArt.paint_upright.bind(end_x, side))
		for i in GoalArt.SLICES:
			_slices[end].append(_add_part(GoalArt.slice_depth(i), GoalArt.slice_area(end_x, i),
					GoalArt.paint_slice.bind(end_x, i, _nets[end])))


func _add_part(depth: float, area: Rect2, paint: Callable) -> PixelLayer:
	var part := Node2D.new()
	part.position.y = depth
	var art := PixelLayer.new(area, paint)
	art.position.y = -depth   # it paints in canvas coordinates
	part.add_child(art)
	add_child(part)
	return art


## The net of the goal at `end`: -1 for the left, 1 for the right.
func net_at(end: float) -> NetShake:
	return _nets[0 if end < 0.0 else 1]


func _process(delta: float) -> void:
	if ball != null:
		_watch(delta)
	for end in 2:
		if _nets[end].is_moving():
			_nets[end].advance(delta * pace)
			for slice: PixelLayer in _slices[end]:
				slice.repaint(true)


func _watch(delta: float) -> void:
	var seen := ball.drawn_at()   # not where the match has it, which only changes every step
	var at := Vector2(seen.x, seen.y)
	var moved := at - _was_at
	_was_at = at
	var past := absf(at.x) - PitchGeometry.HALF_LENGTH
	if past <= 0.0 or seen.z > PitchGeometry.CROSSBAR_HEIGHT:
		_is_in_net = false
		_speed = moved.length() / maxf(delta, 0.001)
		return
	var room := PitchGeometry.GOAL_HW - Ball.RADIUS - NEAR - absf(at.y)
	if _is_in_net or absf(at.y) > PitchGeometry.GOAL_HW \
			or (room > 0.0 and past < PitchGeometry.GOAL_DEPTH - Ball.RADIUS - NEAR):
		return
	_is_in_net = true
	if not ball.replay_frozen:   # as hard as it was the first time
		_strength = clampf(_speed / HARD, LEAST, 1.0)
	var way := Vector2(signf(at.x), 0.0) if room > 0.0 else Vector2(signf(at.x) * 0.5, signf(at.y)).normalized()
	_nets[0 if at.x < 0.0 else 1].hit(Vector2(at.y, seen.z), way, _strength)
