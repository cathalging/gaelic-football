extends Node2D
## WarmUp — the players behind the menus: some jog the ball along a loop, others stand and
## stretch. Only drawing: these are not AIPlayers and there is no match behind them.

enum { HOME, AWAY }

const RUN_SPEED := 74.0   # px/s along the flat pitch

## They solo once in this many run cycles.
const CYCLES_PER_SOLO := 3

## Joggers: the ends of the line they run up and down, their side and a head start (px), and whether
## they have a ball.
const JOGGERS: Array[Array] = [
	[Vector2(60, -60), Vector2(850, -60), HOME, 380.0, true],
	[Vector2(120, -210), Vector2(850, -210), AWAY, 900.0, true],
	[Vector2(60, 40), Vector2(850, 40), HOME, 120.0, false],
	[Vector2(30, 64), Vector2(820, 64), HOME, 120.0, false],
]
## Standing players: where, their side and which way they face (see PlayerFrames).
const STANDING: Array[Array] = [
	[Vector2(620, -330), AWAY, 2], [Vector2(668, -318), AWAY, 4], [Vector2(716, -350), AWAY, 3],
	[Vector2(420, -140), HOME, 1], [Vector2(780, 100), HOME, 5],
]

var _figures: Array[PlayerFigure] = []   # joggers, then standing players


func _ready() -> void:
	y_sort_enabled = true
	var sides := {HOME: Appearance.exhibition_club(0), AWAY: Appearance.exhibition_club(1)}
	for person in JOGGERS + STANDING:
		var club: ClubData = sides[person[2] if person.size() == 5 else person[1]]
		var number := _figures.size() + 2
		var figure := PlayerFigure.new(Appearance.look_of(club.squad[number - 1]), club.home_kit, number)
		add_child(figure)
		_figures.append(figure)


func _process(_delta: float) -> void:
	queue_redraw()
	var now := Time.get_ticks_msec() / 1000.0
	for i in JOGGERS.size():
		var j := JOGGERS[i]
		_show_jogger(_figures[i], j[0], j[1], now * RUN_SPEED + j[3], j[4])
	for i in STANDING.size():
		var s := STANDING[i]
		var figure := _figures[JOGGERS.size() + i]
		_place(figure, s[0])
		figure.show_frame(&"idle", s[2], int(now * PlayerAnimator.IDLE_FPS + i * 3) % PlayerFrames.FRAME_COUNT)


## Someone who has covered `distance` px, up and down the line from `a` to `b`.
func _show_jogger(figure: PlayerFigure, a: Vector2, b: Vector2, distance: float, has_ball: bool) -> void:
	var length := a.distance_to(b)
	var along := fposmod(distance, length * 2.0)
	var out := along < length
	var cycle := distance / PlayerAnimator.STRIDE
	var soloing := has_ball and int(cycle) % CYCLES_PER_SOLO == 0
	_place(figure, a.move_toward(b, along if out else length * 2.0 - along))
	figure.show_frame(&"solo" if soloing else (&"carry_run" if has_ball else &"run"), 0 if out else 4,
			int(fposmod(cycle, 1.0) * PlayerFrames.FRAME_COUNT), MatchSprites.held_ball() if has_ball else null)


func _place(figure: PlayerFigure, at: Vector2) -> void:
	figure.position = PitchProjection.ground(at)
	figure.scale = Vector2.ONE * PitchProjection.scale_at(at.y)


func _draw() -> void:
	for figure in _figures:
		draw_set_transform(figure.position, 0.0, figure.scale * Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
