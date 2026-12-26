extends Node2D
## WarmUp — the players behind the menus: some jog the ball along a loop, others stand and
## stretch. Only drawing: these are not AIPlayers and there is no match behind them.

const HOME := Color(0.20, 0.45, 1.00)
const AWAY := Color(1.00, 0.25, 0.20)
const RUN_SPEED := 74.0   # px/s along the flat pitch

## A lap is solo runs with plain running between them, counted in run cycles.
const CYCLES_PER_SOLO := 3

## Joggers: the ends of the line they run up and down, their colour and a head start (px).
const JOGGERS: Array[Array] = [
	[Vector2(60, -60), Vector2(1000, -60), HOME, 380.0, true],
	[Vector2(120, -210), Vector2(1000, -210), AWAY, 900.0, true],
	[Vector2(180, 40), Vector2(1060, 40), HOME, 120.0, false],
	[Vector2(150, 58), Vector2(1030, 58), HOME, 120.0, false],
]
## Standing players: where, their colour and which way they face (see PlayerFrames).
const STANDING: Array[Array] = [
	[Vector2(620, -330), AWAY, 2], [Vector2(668, -318), AWAY, 4], [Vector2(716, -350), AWAY, 3],
	[Vector2(420, -140), HOME, 1], [Vector2(880, -16), HOME, 5],
]


func _ready() -> void:
	material = MatchSprites.pixel_art_material()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var figures: Array[Dictionary] = []
	for j in JOGGERS:
		figures.append(_jogger(j[0], j[1], j[2], now * RUN_SPEED + j[3], j[4]))
	for i in STANDING.size():
		var s := STANDING[i]
		figures.append({"at": s[0], "kit": s[1], "direction": s[2], "anim": &"idle",
				"frame": int(now * PlayerAnimator.IDLE_FPS + i * 3) % PlayerFrames.FRAME_COUNT, "ball": false})
	figures.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)
	for f in figures:
		_draw_figure(f)


## Where a jogger is after covering `distance` px, up and down the line from `a` to `b`.
func _jogger(a: Vector2, b: Vector2, kit: Color, distance: float, has_ball: bool) -> Dictionary:
	var length := a.distance_to(b)
	var along := fposmod(distance, length * 2.0)
	var out := along < length
	var cycle := distance / PlayerAnimator.STRIDE
	var soloing := has_ball and int(cycle) % CYCLES_PER_SOLO == 0
	return {
		"at": a.move_toward(b, along if out else length * 2.0 - along),
		"kit": kit,
		"direction": 0 if out else 4,
		"anim": &"solo" if soloing else (&"carry_run" if has_ball else &"run"),
		"frame": int(fposmod(cycle, 1.0) * PlayerFrames.FRAME_COUNT),
		"ball": has_ball,
	}


func _draw_figure(f: Dictionary) -> void:
	var at: Vector2 = f["at"]
	var s := PitchProjection.scale_at(at.y)
	draw_set_transform(PitchProjection.ground(at), 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
	draw_set_transform(PitchProjection.ground(at), 0.0, Vector2(s, s))
	var anchor := Vector3.ZERO
	if f["ball"]:
		anchor = PlayerFrames.ball_anchor(f["anim"], f["direction"], f["frame"])
		if anchor.z < 0.5:
			_draw_ball(anchor)
	PlayerFrames.draw(self, f["anim"], f["direction"], f["frame"], f["kit"])
	if f["ball"] and anchor.z >= 0.5:
		_draw_ball(anchor)


func _draw_ball(at: Vector3) -> void:
	var ball := MatchSprites.held_ball()
	var ball_size := ball.get_size() * PlayerFrames.DRAW_SCALE
	draw_texture_rect(ball, Rect2(Vector2(at.x, at.y) - ball_size * 0.5, ball_size), false)
