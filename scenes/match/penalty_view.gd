class_name PenaltyView
extends CanvasLayer
## PenaltyView — a penalty seen from behind the kicker, facing the goal: the goal, the goalkeeper, the taker with
## the ball in front of them, and where the kick is aimed. PRESENTATION ONLY. It covers the usual view while it is
## open and draws the same players and ball, from where the match has them, through HeadOn. No rule may ask it
## anything.
##
## Left is left in it, so whoever steers has to be turned as well: match_scene gives it to every PlayerInput
## while it is open (PlayerInput.head_on).

## This was opened or closed, for a computer that only shows the match (see MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)
## It has been opened or closed.
signal changed

const RUN_UP := Vector2(30.0, 17.0)   # flat px behind the ball and to the side that the taker waits …
const AT_BALL := Vector2(9.0, 7.0)    # … and where they are as they strike it
const STEP_UP := 62.0                 # px/s between the two
const HURRY := 320.0                  # … once the ball has gone
const BALL_SIZE := 7.6                # flat px across. In the usual view it is far bigger than life, to be seen
const NET_SHOWS := 2.2                # how much more the net moves than it does in the usual view
const RING := 9                       # art px across the ring where a kick is aimed
const C_SHADOW := Color(0.0, 0.0, 0.0, 0.28)

var is_open := false
var taker: AIPlayer = null
var keeper: AIPlayer = null

var _players: Array = []
var _ball: Ball = null
var _goals: Node2D = null
var _preview: KickPreview = null
var _views: Dictionary[float, HeadOn] = {}
var _view: HeadOn = null
var _stage := Node2D.new()
var _grounds: Dictionary[float, PenaltyGround] = {}
var _actors: Array[Actor] = []        # taker, keeper
var _net: Node2D = null
var _frame: Node2D = null
var _ball_art := Node2D.new()
var _aim := Node2D.new()
var _run := Vector2.ZERO              # how far from the ball the taker is drawn: behind it, and to the side


## One person in the view.
class Actor extends Node2D:
	var figure: PlayerFigure = null
	var player: AIPlayer = null
	var marker := Color.TRANSPARENT

	func dress(who: AIPlayer) -> void:
		player = who
		if figure != null:
			figure.queue_free()
		figure = PlayerFigure.new(who.look, who.kit, who.shirt)
		add_child(figure)

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, C_SHADOW)
		draw_set_transform(Vector2.ZERO)
		if marker.a > 0.0:
			var tip := Vector2(0.0, PlayerVisual.SEL_Y)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-6.0, -8.0), tip + Vector2(6.0, -8.0), tip + Vector2(0.0, 1.0)]),
					MatchSprites.OUTLINE)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-3.8, -6.8), tip + Vector2(3.8, -6.8), tip + Vector2(0.0, -1.4)]),
					marker)


func _ready() -> void:
	layer = 0
	visible = false
	set_process(false)
	_stage.y_sort_enabled = true
	_stage.scale = Vector2.ONE * HeadOn.UNIT
	add_child(_stage)
	_net = _add_part(_paint_net)
	_frame = _add_part(_paint_frame)
	for i in 2:
		_actors.append(Actor.new())
		_stage.add_child(_actors[i])
	_ball_art.material = MatchSprites.pixel_art_material()
	_ball_art.draw.connect(_draw_ball)
	_stage.add_child(_ball_art)
	_aim.z_index = 2
	_aim.draw.connect(_draw_aim)
	_stage.add_child(_aim)


func _add_part(paint: Callable) -> Node2D:
	var part := Node2D.new()
	part.draw.connect(paint.bind(part))
	_stage.add_child(part)
	return part


## Get both ends ready, once the ground is built, so that nothing has to be painted as a penalty is given.
## `players` are everybody in the match.
func set_up(players: Array, ball: Ball, goals: Node2D, preview: KickPreview, crowd: Node2D, pitch: Node2D, is_evening: bool) -> void:
	_players = players
	_ball = ball
	_goals = goals
	_preview = preview
	for end: float in [-1.0, 1.0]:
		_views[end] = HeadOn.new(end)
		_grounds[end] = PenaltyGround.new(_views[end], crowd, pitch.modulate, is_evening)
		_grounds[end].z_index = -1
		_grounds[end].visible = false
		_stage.add_child(_grounds[end])


## Show a penalty at `end` (1 or -1) between two of the players in the list of everybody.
func open(end: float, taker_number: int, keeper_number: int) -> void:
	if not _views.has(end) or mini(taker_number, keeper_number) < 0 or maxi(taker_number, keeper_number) >= _players.size():
		return
	cued.emit(&"open", [end, taker_number, keeper_number])
	is_open = true
	taker = _players[taker_number]
	keeper = _players[keeper_number]
	_view = _views[end]
	for each: float in _grounds:
		_grounds[each].visible = each == end
	_actors[0].dress(taker)
	_actors[1].dress(keeper)
	_run = RUN_UP
	set_process(true)
	_process(0.0)
	_net.queue_redraw()
	_frame.queue_redraw()
	changed.emit()


## Back to the usual view.
func close() -> void:
	if not is_open:
		return
	cued.emit(&"close", [])
	is_open = false
	visible = false
	set_process(false)
	changed.emit()


## What was sent to open it, for somebody who has come back.
func as_it_is() -> Array:
	return [_view.end, _players.find(taker), _players.find(keeper)]


## The flat spot that a mouse aims at, wherever it is on screen: the one on the goal line above or below it.
func aim_spot() -> Vector2:
	return _view.on_goal_line(_stage.get_local_mouse_position().x)


## The way on the flat pitch that a stick is pushed.
func turned(way: Vector2) -> Vector2:
	return _view.turned(way)


# ── Every frame ───────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	visible = not _ball.replay_frozen
	_stage.position.x = get_viewport().get_visible_rect().size.x * 0.5
	var goal := Vector2(_view.end * PitchGeometry.HALF_LENGTH, 0.0)
	_frame.position.y = _view.spot(goal).y
	_net.position.y = _view.spot(goal + Vector2(_view.end * PitchGeometry.GOAL_DEPTH, 0.0)).y
	if _goals.net_at(_view.end).is_moving():
		_net.queue_redraw()
	_show_taker(delta)
	_show(_actors[1], keeper.drawn_spot())
	var seen := _ball.drawn_at()
	_ball_art.position = _view.spot(Vector2(seen.x, seen.y))
	_ball_art.queue_redraw()
	_aim.queue_redraw()


## The taker waits a few steps back, comes up to the ball as they charge the kick, and is there when they strike it.
func _show_taker(delta: float) -> void:
	var animator := taker.animator()
	var has_ball := animator.ball_is_down
	var goes := not has_ball or animator.anim == &"kick" or taker.windup_power() >= 0.0
	if goes:
		_run = _run.move_toward(AT_BALL, (STEP_UP if has_ball else HURRY) * delta)
	var foot := -1.0 if taker.data == null or taker.data.foot != PlayerData.Foot.LEFT else 1.0
	var at := taker.drawn_spot() + Vector2(-_run.x * _view.end, _run.y * foot * _view.end)
	var runs := goes and has_ball and _run.distance_to(AT_BALL) > 6.0
	_show(_actors[0], at, &"run" if runs else animator.anim,
			int(Time.get_ticks_msec() * 0.018) % PlayerFrames.FRAME_COUNT if runs else animator.frame)


func _show(actor: Actor, at: Vector2, anim: StringName = &"", frame := 0) -> void:
	var animator := actor.player.animator()
	if anim == &"":
		anim = animator.anim
		frame = animator.frame
	# A dive is turned a little in the usual view, to be seen. Here it is straight across.
	var faces := 2 if String(anim).begins_with("dive_") else _view.direction(animator.direction)
	var in_hands := animator.shows_ball and not animator.ball_is_down
	actor.figure.show_frame(anim, faces, frame, MatchSprites.held_ball() if in_hands else null)
	actor.position = _view.spot(at)
	actor.scale = Vector2.ONE * _view.scale_at(at)
	var marker := actor.player.marker_color if actor.player == keeper and keeper.is_human_controlled else Color.TRANSPARENT
	if marker != actor.marker:
		actor.marker = marker
		actor.queue_redraw()


# ── The goal ──────────────────────────────────────────────────────────────────

func _paint_frame(on: Node2D) -> void:
	on.draw_set_transform(Vector2(0.0, -on.position.y))
	var px := PixelLayer.PIXEL
	for side: float in [-1.0, 1.0]:
		var foot := _goal_spot(side * PitchGeometry.GOAL_HW, 0.0)
		var top := _goal_spot(side * PitchGeometry.GOAL_HW, GoalArt.POST_TOP_Z)
		foot = PixelLayer.snapped_px(foot)
		on.draw_rect(Rect2(foot.x - 2.0 * px, top.y, 5.0 * px, foot.y - top.y + px), GoalArt.C_OUTLINE)
		on.draw_rect(Rect2(foot.x - px, top.y, 2.0 * px, foot.y - top.y), GoalArt.C_POST)
		on.draw_rect(Rect2(foot.x + px, top.y, px, foot.y - top.y), GoalArt.C_POST_SHADE)
	var from := PixelLayer.snapped_px(_goal_spot(-PitchGeometry.GOAL_HW * _view.end, GoalArt.CROSSBAR_Z)) + Vector2(2.0 * px, 0.0)
	var to := PixelLayer.snapped_px(_goal_spot(PitchGeometry.GOAL_HW * _view.end, GoalArt.CROSSBAR_Z)) - Vector2(px, 0.0)
	on.draw_rect(Rect2(from.x, from.y - 2.0 * px, to.x - from.x, 4.0 * px), GoalArt.C_OUTLINE)
	on.draw_rect(Rect2(from.x, from.y - px, to.x - from.x, 2.0 * px), GoalArt.C_CROSSBAR)


func _paint_net(on: Node2D) -> void:
	on.draw_set_transform(Vector2(0.0, -on.position.y))
	var heights: Array[float] = [0.0]
	heights.append_array(GoalArt.CORDS)
	for i in GoalArt.SLICES + 1:
		var y := lerpf(-PitchGeometry.GOAL_HW, PitchGeometry.GOAL_HW, float(i) / GoalArt.SLICES)
		for j in heights.size() - 1:
			PixelLayer.line(on, _knot(y, heights[j]), _knot(y, heights[j + 1]), GoalArt.C_NET)
		PixelLayer.line(on, _knot(y, GoalArt.CROSSBAR_Z), _goal_spot(y, GoalArt.CROSSBAR_Z), GoalArt.C_NET)
		if i < GoalArt.SLICES:
			var next := lerpf(-PitchGeometry.GOAL_HW, PitchGeometry.GOAL_HW, float(i + 1) / GoalArt.SLICES)
			for z in heights:
				PixelLayer.line(on, _knot(y, z), _knot(next, z), GoalArt.C_NET)
	for side: float in [-PitchGeometry.GOAL_HW, PitchGeometry.GOAL_HW]:
		for z in heights:
			PixelLayer.line(on, _knot(side, z), _goal_spot(side, z), GoalArt.C_NET)


func _goal_spot(y: float, z: float) -> Vector2:
	return _view.spot(Vector2(_view.end * PitchGeometry.HALF_LENGTH, y), z)


## Where cords cross at the back of the net.
func _knot(y: float, z: float) -> Vector2:
	var pushed: Vector2 = _goals.net_at(_view.end).at(y, z) * NET_SHOWS
	return _view.spot(Vector2(_view.end * (PitchGeometry.HALF_LENGTH + PitchGeometry.GOAL_DEPTH), y) + pushed, z)


# ── The ball, and where it is aimed ───────────────────────────────────────────

func _draw_ball() -> void:
	if _ball.carrier is AIPlayer and not (_ball.carrier as AIPlayer).animator().ball_is_down:
		return   # in their hands
	var seen := _ball.drawn_at()
	var flat := Vector2(seen.x, seen.y)
	var size := _view.scale_at(flat)
	_ball_art.draw_set_transform(Vector2.ZERO, 0.0, Vector2(size, size * 0.3))
	_ball_art.draw_circle(Vector2.ZERO, BALL_SIZE * 0.55 * clampf(1.0 - seen.z / 240.0, 0.35, 1.0), C_SHADOW)
	_ball_art.draw_set_transform(_view.spot(flat, seen.z) - _view.spot(flat), 0.0, Vector2(size, size))
	_ball_art.draw_texture_rect(MatchSprites.held_ball(), Rect2(-BALL_SIZE * 0.5, -BALL_SIZE, BALL_SIZE, BALL_SIZE), false)


## A ring where the kick would cross the goal line, dots on the way there, and marks either side as far as it
## can stray.
func _draw_aim() -> void:
	var kick := _preview.kick_shown()
	if kick == null:
		return
	var colour := _preview.colour_shown()
	var last := Vector3(_ball.global_position.x, _ball.global_position.y, 0.0)
	for step in kick.flight:
		if absf(step.x - last.x) > 22.0 and absf(step.x) < PitchGeometry.HALF_LENGTH - 8.0:
			last = step
			_dot(_view.spot(Vector2(step.x, step.y), step.z), 2.0, colour)
	var at := kick.landing if kick.landing_height > 0.0 or not kick.goes_out else kick.end
	var centre := PixelLayer.snapped_px(_view.spot(at, kick.landing_height + BALL_SIZE * 0.4))
	var spread := _preview.spread_shown() * absf(at.x - _ball.global_position.x) * _view.scale_at(at)
	for side: float in [-1.0, 1.0]:
		if spread > RING:
			_dot(centre + Vector2(side * spread, 0.0), 3.0, colour)
	var px := PixelLayer.PIXEL
	var half := RING / 2
	for y in range(-half - 1, half + 2):
		for x in range(-half - 1, half + 2):
			var away := Vector2(x, y).length()
			if away < half + 1.3 and (away > half - 1.6 or away < 1.6):
				var is_ring := (away < half + 0.4 and away > half - 0.7) or away < 0.7
				_aim.draw_rect(Rect2(centre + Vector2(x, y) * px, Vector2.ONE * px), colour if is_ring else MatchSprites.OUTLINE)


func _dot(at: Vector2, size: float, colour: Color) -> void:
	var px := PixelLayer.PIXEL
	_aim.draw_rect(Rect2(at - Vector2.ONE * (size * 0.5 + 1.0) * px, Vector2.ONE * (size + 2.0) * px), MatchSprites.OUTLINE)
	_aim.draw_rect(Rect2(at - Vector2.ONE * size * 0.5 * px, Vector2.ONE * size * px), colour)
