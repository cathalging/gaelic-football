class_name PlaceGuide
extends Node2D
## PlaceGuide — for a person who plays as one player: a ring on the grass where their team needs
## them, with dots leading to it. It is where their player would go if left alone, so it is a
## suggestion and nothing more. At a restart it shows the run that a team-mate would be sent on. PRESENTATION ONLY.

const EASE := 5.0             # how quickly the ring slides when the place changes
const NEAR := 55.0            # world px: this close they are there, and nothing shows
const FADES_OVER := 50.0      # …and this much farther out it shows fully
const MOST_ALPHA := 0.75
const RADIUS := 17.0
const FLATNESS := 0.55        # as the rings under players
const C_NOW := Color(1.0, 0.85, 0.2)   # for where a shot will pass a goalkeeper
const DOT_SPACING := 30.0
const DOT_SIZE := 4.0

var _from := Vector2.ZERO
var _to := Vector2.INF
var _colour := Color.WHITE
var _rings_both := false     # one under `_from` as well


func _ready() -> void:
	z_index = -1   # on the grass, as the kick preview


## Point the player at `from` to `to`, both on the flat pitch.
func show_place(from: Vector2, to: Vector2, colour: Color, delta: float) -> void:
	_from = from
	_to = to if not _to.is_finite() else _to.lerp(to, clampf(EASE * delta, 0.0, 1.0))
	_colour = colour
	modulate.a = MOST_ALPHA * clampf((_from.distance_to(_to) - NEAR) / FADES_OVER, 0.0, 1.0)
	queue_redraw()


## Show `to` at once, as plain as can be: there is no time to lose.
func show_now(from: Vector2, to: Vector2) -> void:
	_from = from
	_to = to
	_colour = C_NOW
	modulate.a = 1.0
	queue_redraw()


## Show the run from a player at `from` to `to`, with a ring under them too.
func show_run(from: Vector2, to: Vector2) -> void:
	show_now(from, to)
	_colour = PlayerVisual.C_RUN
	_rings_both = true


func clear() -> void:
	if _to.is_finite():
		_to = Vector2.INF
		queue_redraw()


func _draw() -> void:
	if not _to.is_finite() or modulate.a <= 0.0:
		return
	var way := _from.direction_to(_to)
	var at := DOT_SPACING
	while at < _from.distance_to(_to) - RADIUS - DOT_SIZE:
		var p := _from + way * at
		var size := Vector2.ONE * DOT_SIZE * PitchProjection.scale_at(p.y)
		draw_rect(Rect2(PitchProjection.ground(p) - size, size * 2.0), MatchSprites.OUTLINE)
		draw_rect(Rect2(PitchProjection.ground(p) - size * 0.5, size), _colour)
		at += DOT_SPACING
	_draw_ring(_to)
	if _rings_both:
		_draw_ring(_from)


func _draw_ring(at: Vector2) -> void:
	var depth := PitchProjection.scale_at(at.y)
	draw_set_transform(PitchProjection.ground(at), 0.0, Vector2(depth, depth * FLATNESS))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, MatchSprites.OUTLINE, 7.0)
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, _colour, 4.0)
	draw_set_transform(Vector2.ZERO)
