class_name PitchBoard
extends Control
## PitchBoard — a pitch seen from above, with players and runs to pick up and move. The team
## attacks to the right.
##
## With a mouse, drag a spot. With keys or a controller, the directions go from spot to spot,
## accept picks one up, the directions then move it, and accept puts it down (cancel puts it
## back). The board only reports a move; whoever shows it decides, and calls show_spots() again.

signal picked(index: int)
signal moved(index: int, place: Vector2)

const METRE := PitchGeometry.PX_PER_METRE
const LINES_M: Array[float] = [13.0, 20.0, 45.0, 65.0]   # from each end line
const STRIPES := 14
const REACH := 46.0          # px on the board from a spot that still grab it
const CARRY_SPEED := 420.0   # pitch px a second for keys and sticks
const FIGURE_SCALE := 1.45
const GRASS := Color("3f7d3a")
const GRASS_LIGHT := Color("478a41")
const LINE := Color(1.0, 1.0, 1.0, 0.75)
const ARROW := Color("ffd75e")
const ARROW_DIM := Color(1.0, 1.0, 1.0, 0.55)
const WITHOUT := Color("8fc7ff")   # where a player goes without the ball; ARROW is with it
const SHADE := Color(0.05, 0.07, 0.1, 0.75)
const FACING_RIGHT := 0

var selected := -1
## Where the ball is, for restarts. Not finite = no ball.
var ball := Vector2.INF

## Where each spot's player goes with the ball and without it, to show when they are selected or
## in `always_guided`. Empty = nothing to show.
var with_ball: Array[Vector2] = []
var without_ball: Array[Vector2] = []
var always_guided: Array[int] = []

var _spots: Array[BoardSpot] = []
var _is_carrying := false     # moving the selected spot with keys or a controller
var _is_dragging := false     # …or with the mouse
var _put_back := Vector2.ZERO
var _ball_texture: Texture2D = null


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_entered.connect(queue_redraw)
	focus_exited.connect(_put_down.bind(false))
	resized.connect(_place_figures)
	visibility_changed.connect(_put_down.bind(false))


func show_spots(spots: Array[BoardSpot], keep_selected: int) -> void:
	for spot in _spots:
		if spot.figure != null:
			spot.figure.queue_free()
	_spots = spots
	_is_carrying = false
	_is_dragging = false
	for spot in _spots:
		if spot.figure != null:
			spot.figure.scale = Vector2.ONE * FIGURE_SCALE
			add_child(spot.figure)
			spot.figure.show_frame(&"idle", FACING_RIGHT, 0)
	selected = keep_selected if keep_selected < _spots.size() else -1
	_place_figures()


func is_busy() -> bool:
	return _is_carrying or _is_dragging


func _process(delta: float) -> void:
	if not _is_carrying:
		return
	var push := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if push != Vector2.ZERO:
		_carry_to(_spots[selected].place + push * CARRY_SPEED * delta)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_grab(event.position)
		else:
			_put_down(true)
		accept_event()
	elif event is InputEventMouseMotion and _is_dragging:
		_carry_to(_to_pitch(event.position))
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		if _is_carrying:
			_put_down(true)
		elif selected != -1 and not _spots[selected].is_fixed:
			_put_back = _spots[selected].place
			_is_carrying = true
			queue_redraw()
		accept_event()
	elif _is_carrying:
		if event.is_action_pressed("ui_cancel"):
			_put_down(false)
		accept_event()   # the directions are read in _process()
	else:
		for action: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
			if not event.is_action_pressed(action):
				continue
			# A stick sends an event for every small movement; only the first of a push counts.
			if event is InputEventJoypadMotion and not Input.is_action_just_pressed(action) \
					or _step(action):
				accept_event()
				return


## Move the selection to the nearest spot in a direction. Returns false if there is none, so
## that the focus moves on to the next control instead.
func _step(action: String) -> bool:
	if _spots.is_empty():
		return false
	if selected == -1:
		_pick(0)
		return true
	var way: Vector2 = {"ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT, "ui_up": Vector2.UP,
			"ui_down": Vector2.DOWN}[action]
	var best := -1
	var best_cost := INF
	for i in _spots.size():
		var gap := _spots[i].place - _spots[selected].place
		var ahead := gap.dot(way)
		var aside := absf(gap.dot(way.orthogonal()))
		if i == selected or ahead <= 1.0 or aside > ahead * 2.0:
			continue
		if ahead + aside * 1.5 < best_cost:
			best = i
			best_cost = ahead + aside * 1.5
	if best == -1:
		return false
	_pick(best)
	return true


func _grab(at: Vector2) -> void:
	grab_focus()
	var best := -1
	var best_gap := REACH
	for i in _spots.size():
		# Players are picked up by the body, which stands above their spot.
		var middle := _to_board(_spots[i].place) - Vector2(0.0, 24.0 if _spots[i].figure != null else 0.0)
		if middle.distance_to(at) < best_gap:
			best = i
			best_gap = middle.distance_to(at)
	if best == -1:
		return
	_pick(best)
	if not _spots[best].is_fixed:
		_put_back = _spots[best].place
		_is_dragging = true


func _pick(index: int) -> void:
	selected = index
	UiAudio.play(&"move")
	picked.emit(index)
	queue_redraw()


func _carry_to(place: Vector2) -> void:
	_spots[selected].place = place.clamp(
			-Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH),
			Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH))
	_place_figures()


## Let go. `keep` reports the move, otherwise the spot goes back to where it was.
func _put_down(keep: bool) -> void:
	queue_redraw()
	if not is_busy():
		return
	_is_carrying = false
	_is_dragging = false
	var place := _spots[selected].place
	_spots[selected].place = _put_back
	_place_figures()
	if keep and place.distance_to(_put_back) >= 1.0:
		moved.emit(selected, place)


# ── Drawing ───────────────────────────────────────────────────────────────────

func _scale_factor() -> float:
	return minf(size.x / (PitchGeometry.HALF_LENGTH * 2.0 + 40.0),
			size.y / (PitchGeometry.HALF_WIDTH * 2.0 + 40.0))


func _to_board(place: Vector2) -> Vector2:
	return size * 0.5 + place * _scale_factor()


func _to_pitch(at: Vector2) -> Vector2:
	return (at - size * 0.5) / _scale_factor()


func _place_figures() -> void:
	for spot in _spots:
		if spot.figure != null:
			spot.figure.position = _to_board(spot.place).round()
	queue_redraw()


func _draw() -> void:
	_draw_pitch()
	for i in _spots.size():
		var spot := _spots[i]
		if spot.from != -1:
			_draw_run(_spots[spot.from].place, spot.place, selected in [i, spot.from], selected == i)
	if not is_busy():
		for i in always_guided:
			if i != selected:
				_draw_guides(i, 0.45)
		if selected != -1:
			_draw_guides(selected, 1.0)
	for i in _spots.size():
		if _spots[i].figure != null:
			_draw_under(i)
	if ball.is_finite():
		draw_circle(_to_board(ball), 7.0, Color.WHITE)
		draw_arc(_to_board(ball), 7.0, 0.0, TAU, 16, SHADE, 2.0)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), ARROW, false, 4.0)


func _draw_pitch() -> void:
	var half := Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH)
	draw_rect(Rect2(Vector2.ZERO, size), GRASS.darkened(0.25))
	for i in STRIPES:
		var x := -half.x + half.x * 2.0 * i / STRIPES
		draw_rect(_board_rect(Vector2(x, -half.y), Vector2(x + half.x * 2.0 / STRIPES, half.y)),
				GRASS if i % 2 == 0 else GRASS_LIGHT)
	draw_rect(_board_rect(-half, half), LINE, false, 2.0)
	draw_line(_to_board(Vector2(0.0, -half.y)), _to_board(Vector2(0.0, half.y)), LINE, 2.0)
	for side: float in [-1.0, 1.0]:
		for metres in LINES_M:
			var x := side * (half.x - metres * METRE)
			draw_line(_to_board(Vector2(x, -half.y)), _to_board(Vector2(x, half.y)),
					Color(LINE, 0.35), 2.0)
		var d := PackedVector2Array()
		for i in 17:
			d.append(_to_board(Vector2(side * (half.x - Referee.TWENTY_LINE), 0.0)
					- side * Vector2.from_angle(PI * (i / 16.0 - 0.5)) * Referee.D_RADIUS))
		draw_polyline(d, Color(LINE, 0.35), 2.0)
		draw_rect(_board_rect(Vector2(side * half.x, -PitchGeometry.GOAL_HW),
				Vector2(side * (half.x + 18.0), PitchGeometry.GOAL_HW)).abs(), Color.WHITE)


func _board_rect(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(_to_board(a), _to_board(b) - _to_board(a))


func _draw_guides(i: int, strength: float) -> void:
	if i >= with_ball.size() or i >= without_ball.size():
		return
	_draw_arrow(_spots[i].place, without_ball[i], Color(WITHOUT, strength))
	_draw_arrow(_spots[i].place, with_ball[i], Color(ARROW, strength))


func _draw_run(from: Vector2, to: Vector2, is_lit: bool, is_picked: bool) -> void:
	_draw_arrow(from, to, ARROW if is_lit else ARROW_DIM)
	if is_picked:
		draw_arc(_to_board(to), 18.0, 0.0, TAU, 24, ARROW, 4.0)


func _draw_arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var a := _to_board(from)
	var b := _to_board(to)
	if a.distance_to(b) < 20.0:
		return
	var way := (b - a).normalized()
	draw_line(a, b - way * 12.0, color, 4.0)
	var side := way.orthogonal() * 9.0
	draw_colored_polygon(PackedVector2Array([b, b - way * 18.0 + side, b - way * 18.0 - side]), color)


## The ring and the name under a player. Drawn before the figure, which is a child.
func _draw_under(index: int) -> void:
	var at := _to_board(_spots[index].place)
	if index == selected:
		draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, 26.0, Color(ARROW, 0.35 if not is_busy() else 0.7))
		draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 24, ARROW, 4.0)
		draw_set_transform(Vector2.ZERO)
	var font := get_theme_default_font()
	var font_size := get_theme_font_size(&"font_size", &"SmallLabel")
	var width := font.get_string_size(_spots[index].caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var text_at := Vector2(clampf(at.x - width * 0.5, 4.0, size.x - width - 4.0), at.y + font_size)
	draw_rect(Rect2(text_at - Vector2(4.0, font_size * 0.78), Vector2(width + 8.0, font_size)), SHADE)
	draw_string(font, text_at, _spots[index].caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			ARROW if index == selected else Color.WHITE)
