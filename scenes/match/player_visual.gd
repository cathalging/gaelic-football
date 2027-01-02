class_name PlayerVisual
extends Node2D
## PlayerVisual — the 2.5D billboard rendering for one AIPlayer.
##
## Split out of ai_player.gd so the player script holds logic and this holds
## presentation (the "simulation ≠ presentation" split — see CLAUDE.md). An AIPlayer
## builds one of these as a child in _ready and refreshes it via AIPlayer.redraw();
## the player node itself no longer draws. All drawing reads the parent player's
## state through `_p`.
##
## Anchored at the parent's origin (local 0,0): every transform is hung off the
## player's projected ground point exactly as before the split, so y-sorting and the
## broadcast 2.5D look are unchanged (the parent CharacterBody2D is what gets sorted;
## this child renders within that sorted slot).

# Upright billboard sizing (presentation only). Indicators anchor relative to this.
const SPRITE_HEIGHT := 36.0
const SEL_Y   := -SPRITE_HEIGHT - 2.0     # selection-triangle tip, just above the head
const DOTS_Y  := -SPRITE_HEIGHT - 18.0    # step dots / stun stars, above the head

const BADGE_BESIDE := 20.0                # px from the selection triangle to the badge of what they are known for

const GLOW_WIDTH := 2.0                   # outline thickness, in art pixels

const C_CHEVRON    := Color(1.0, 1.0, 1.0, 0.5)      # ground facing chevron
const DASH_BAR     := Vector2(34.0, 5.0)             # stamina bar under the feet …
const DASH_BAR_Y   := 14.0                           # … this far below them
const C_DASH_READY := Color(0.36, 0.90, 0.40)        # a full dash
const C_DASH_PART  := Color(1.00, 0.72, 0.10)        # part of one: not yet
const C_DASH_NONE  := Color(1.00, 0.30, 0.25)        # round the bar, when they ask for a dash they don't have
const C_DASH_EMPTY := Color(0.20, 0.22, 0.28)
const C_STUN       := Color(1.0, 0.85, 0.2, 0.95)    # stun indicator
const C_TACKLE_CD  := Color(0.55, 0.30, 0.28, 0.55)  # post-tackle recovery (can't yet)
const C_RING_TRACK := Color(0.05, 0.08, 0.15, 0.45)  # carrier: tackle ring, empty part …
const C_RING_FILL  := Color(0.45, 0.78, 1.00, 0.85)  # … and the part filled so far
const C_GLOW_WHITE := Color(1.00, 1.00, 1.00)        # carrier: tackle now
const C_GLOW_LATE  := Color(1.00, 0.72, 0.10)        # carrier: late or from behind, only knocks it loose
const C_GLOW_WARN  := Color(1.00, 0.15, 0.15)        # AI about to tackle a person
const C_RUN        := Color(0.55, 0.95, 1.00)        # team-mate on a run for the ball
const LEAP_HEIGHT  := 12.0                           # px a player rises for a high ball
const CATCH_RING   := 20.0                           # px: the ring a closing one meets at the moment to go up …
const CATCH_CLOSES := 105.0                          # … and how fast that closes, px/s
const CATCH_THIN   := 2.0                            # px it stops at, long past the moment
const CATCH_FAR    := 0.5                            # how faint both are while too far from the ball
const ROCK_TIME    := 0.34                           # seconds a player is off balance on screen after a knock …
const ROCK_PEAK    := 0.05                           # … soonest at its worst
const ROCK_SHOVE   := 6.0                            # px they are drawn off their spot …
const ROCK_TILT    := 0.24                           # … and rad they lean, at most
const BEHIND_BALL  := 26.0                           # px a taker waits behind a ball on the ground …
const AT_BALL      := 12.0                           # … and is from it as they kick
const STEP_UP      := 110.0                          # px/s between the two
const STEPS_UP_IN  := 1.0                            # seconds an AI waits before going up to it
const C_JOCKEY     := Color(0.30, 0.80, 1.00, 0.85)  # contain arc
const SHIELD_RING  := AIPlayer.PLAYER_RADIUS + 12.0      # px out that the shield is drawn

## The player this renders. Set by AIPlayer right after add_child; also resolved from
## the parent as a fallback so the node still works if added without explicit wiring.
var _p: AIPlayer = null

## Chooses the animation frame. Reads the player, never changes it.
var animator := PlayerAnimator.new()

var _glow: PlayerGlow = null
var _figure: PlayerFigure = null
var _shadow: CastShadow = null
var _motion := StepMotion.new()
var _rock := Vector2.ZERO    # the last knock: which way on the flat pitch, and how hard
var _rock_time := ROCK_TIME  # seconds since it
var _behind := Vector2.ZERO  # where they are drawn from where they are, on the flat pitch, to kick off the ground
var _placed_for := 0.0       # seconds the ball has been on the ground for them


func _ready() -> void:
	if _p == null:
		_p = get_parent() as AIPlayer
	dress()
	if _p.ball != null:
		_p.ball.released.connect(_on_ball_released)
	_motion.put_at(_p.global_position)


## Draw whoever the player is now.
func dress() -> void:
	for old: Node in [_shadow, _glow, _figure]:
		if old != null:
			old.queue_free()
	_shadow = CastShadow.new(_p.look)
	add_child(_shadow)
	_glow = PlayerGlow.new(_p.look)
	add_child(_glow)
	_figure = PlayerFigure.new(_p.look, _p.kit, _p.shirt)
	add_child(_figure)


func _physics_process(delta: float) -> void:
	if _moves_in_steps():
		_motion.step_to(_p.global_position)
	else:
		_motion.put_at(_p.global_position)
	if _p.replay or _p.is_puppet:
		return   # match_scene shows the recorded poses
	animator.update(_p, delta)
	queue_redraw()


## False when they are put in a new place for every picture, as in a replay.
func _moves_in_steps() -> bool:
	return not _p.replay and (not _p.is_puppet or _p.is_steered_here)


## Where they are seen to be, on the flat pitch.
func drawn_spot() -> Vector2:
	return _motion.spot() if _moves_in_steps() else _p.global_position


## Draw them knocked along `push` on the flat pitch for a moment. They stay where they are.
func rock(push: Vector2, strength: float) -> void:
	if strength <= 0.0:
		return
	_rock = push.normalized() * minf(strength, 1.0)
	_rock_time = 0.0


## Everything is drawn from where they are, and this moves the whole of it, so that it isn't drawn again for
## every picture.
func _process(delta: float) -> void:
	position = PitchProjection.ground(drawn_spot()) - PitchProjection.ground(_p.global_position)
	if _rock_time < ROCK_TIME:
		_rock_time += delta
		queue_redraw()
	_stand_to_ball(delta)


## Behind a ball on the ground, going up to it for the kick and on through it afterwards. The ball is where it
## counts, and only the figure is anywhere else.
func _stand_to_ball(delta: float) -> void:
	if not animator.ball_is_down:
		_placed_for = 0.0
		if _behind != Vector2.ZERO:
			_behind = _behind.move_toward(Vector2.ZERO, STEP_UP * delta)
			queue_redraw()
		return
	var goes_up := animator.anim == &"kick" or (not _p.is_human_controlled and _placed_for > STEPS_UP_IN)
	var spot := Vector2.from_angle(animator.direction * TAU / PlayerFrames.DIRECTIONS) * -(AT_BALL if goes_up else BEHIND_BALL)
	_behind = _behind.move_toward(spot, STEP_UP * delta) if _placed_for > 0.0 else spot
	_placed_for += delta
	queue_redraw()


## Where the ball on the ground is from their feet, for PlayerFigure.show_frame().
func _ball_from_feet(feet: Vector2, scale_now: float) -> Vector3:
	var at := (PitchProjection.ground(_p.global_position) - feet) / scale_now
	return Vector3(at.x, at.y - MatchSprites.HELD_SIZE * PlayerFrames.DRAW_SCALE * 0.5, 1.0 if _behind.y <= 0.0 else 0.0)


## How far into the last knock they are drawn: quickly out, and slowly back.
func _rock_now() -> Vector2:
	if _rock_time >= ROCK_TIME or _p.replay:
		return Vector2.ZERO
	if _rock_time < ROCK_PEAK:
		return _rock * _rock_time / ROCK_PEAK
	var back := (ROCK_TIME - _rock_time) / (ROCK_TIME - ROCK_PEAK)
	return _rock * back * back


func _on_ball_released(by: Node2D, kind: StringName, direction: Vector2) -> void:
	if by == _p:
		animator.strike(kind, direction)


func _draw() -> void:
	if _p == null:
		return
	# 2.5D sprite billboard (see PitchProjection / PlayerFrames). Drawing happens in
	# three layered transforms, all hung off the projected ground point of the (never
	# moved) physics body:
	#   • the GROUND plane (flattened ellipse) — shadow, facing chevron and the status
	#     rings, which read best lying flat around the feet like a broadcast overlay;
	#   • the UPRIGHT figure — the depth-scaled animation frame standing feet-on-ground,
	#     drawn by the child PlayerFigure, on top of everything drawn here;
	#   • the UPRIGHT labels — selection marker, step dots, stun, anchored above
	#     the head. (KickPreview shows the aim.)
	var gp   := _p.global_position
	var s    := PitchProjection.scale_at(gp.y + _behind.y)
	var base := PitchProjection.ground(gp + _behind) - gp   # node origin → projected ground

	# ── Ground plane ────────────────────────────────────────────────────────────
	if animator.ball_is_down:
		draw_set_transform(PitchProjection.ground(gp) - gp, 0.0, Vector2(s, s * 0.5))
		draw_circle(Vector2.ZERO, MatchSprites.HELD_SIZE * 0.6, Color(0.0, 0.0, 0.0, 0.3))
	draw_set_transform(base, 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
	if not _p.replay:
		_draw_facing_chevron()
	if _p._stun_timer > 0.0 and not _p.replay:
		draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 6.0, 0.0, TAU, 28, C_STUN, 2.0, true)
	if _p.is_human_controlled and not _p.replay:
		if not _p.is_carrying:
			if _p._jockeying:
				_draw_jockey()
			if _p._tackle_cd > 0.0:
				draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 10.0, 0.0, TAU, 32, C_TACKLE_CD, 2.0, true)
	if _p.is_shielding() and not _p.replay:
		_draw_shield()
	var glow := _glow_color()
	if _p.ring_phase in [TackleRules.Phase.FILLING, TackleRules.Phase.FILLING_LOOSE] and not _p.replay:
		var ring := AIPlayer.PLAYER_RADIUS + 8.0
		draw_arc(Vector2.ZERO, ring, 0.0, TAU, 32, C_RING_TRACK, 4.0, true)
		draw_arc(Vector2.ZERO, ring, PI * 0.5, PI * 0.5 + TAU * _p.ring_fill, 32,
				C_RING_FILL if _p.ring_phase == TackleRules.Phase.FILLING else C_GLOW_LATE, 4.0, true)
	if glow.a > 0.0:
		draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 8.0, 0.0, TAU, 32, glow, 4.0, true)

	if _p.catch_left < INF and _p.is_human_controlled and not _p.replay:
		_draw_catch_ring()
	elif _p.block_left < INF and _p.is_human_controlled and not _p.replay:
		_draw_block_ring()

	# ── Upright billboard ───────────────────────────────────────────────────────
	var leap := LEAP_HEIGHT * s * sin(PI * _p.leap_left / AIPlayer.LEAP_TIME) if not _p.replay else 0.0
	var rocked := _rock_now()
	var feet := base + rocked * Vector2(1.0, 0.5) * ROCK_SHOVE * s
	var tilt := rocked.x * ROCK_TILT if not _p.is_down() else 0.0
	var standing := Transform2D(tilt, Vector2(s, s) * _p.look.height, 0.0, feet - Vector2(0.0, leap))
	_shadow.transform = Transform2D(0.0, Vector2(s, s) * _p.look.height, 0.0, feet)
	_shadow.show_frame(animator.anim, animator.direction, animator.frame)
	_glow.transform = standing
	_glow.show_frame(glow, GLOW_WIDTH, animator.anim, animator.direction, animator.frame)
	_figure.transform = standing
	_figure.show_frame(animator.anim, animator.direction, animator.frame,
			MatchSprites.held_ball() if animator.shows_ball else null,
			_ball_from_feet(base + gp, s * _p.look.height) if animator.ball_is_down else Vector3.INF)

	# ── Upright labels (above the head) ──────────────────────────
	draw_set_transform(base, 0.0, Vector2(s, s))
	if _p.replay:
		return   # a replay is to watch, with nothing over it
	if _p.is_selected:
		var tip   := Vector2(0.0, SEL_Y)
		var left  := tip + Vector2(-7.0, -13.0)
		var right := tip + Vector2( 7.0, -13.0)
		draw_colored_polygon(PackedVector2Array([left, right, tip]), _p.marker_color)
		if _p.is_open:
			_draw_open(left, right, tip)
		StyleBadge.draw(self, _p.style, Vector2(BADGE_BESIDE, SEL_Y - 6.5))
	elif _p.is_carrying:
		StyleBadge.draw(self, _p.style, Vector2(0.0, SEL_Y - 7.0))
	if _p._stun_timer > 0.0 and not _p.is_down():
		_draw_stun_stars()
	if _p.tackle_windup > 0.0:
		_draw_warning()
	elif _p.is_hurt:
		_draw_hurt()
	if _p.run_is_shown():
		_draw_run()
	if _p.calling > 0.0:
		_draw_call()
	if _p.is_human_controlled:
		_draw_dash_bar()
		if _p.is_carrying:
			_draw_step_dots()
	elif _p.shows_dash:
		_draw_dash_bar()


## The outline and ring that mark a tackle or catch: on a person's player under a high ball
## they could catch now, on the carrier when a person can tackle them, and on an
## AI about to make one on a person. Transparent when there is none.
func _glow_color() -> Color:
	if _p.replay:
		return Color.TRANSPARENT
	if _p.tackle_windup > 0.0:
		return C_GLOW_WARN
	if _p.catch_on:
		return C_DASH_READY if absf(_p.catch_left) <= HighBall.PERFECT else C_GLOW_WHITE
	match _p.ring_phase:
		TackleRules.Phase.WHITE:  return C_GLOW_WHITE
		TackleRules.Phase.FADING, TackleRules.Phase.LOOSE: return C_GLOW_LATE
	return Color.TRANSPARENT


## The ring closing on somebody under a high ball. When it meets the still one is the perfect moment
## for them, from where they stand. It is white while a press would catch the ball, and green while it would be
## perfect. Once they have pressed it stays put, coloured by how good that was. Faint = they aren't near enough yet.
func _draw_catch_ring() -> void:
	var near := _p.global_position.distance_to(_p.high_ball_spot) <= HighBall.REACH
	var alpha := 1.0 if near else CATCH_FAR
	var colour := C_RING_FILL
	if _p.leap_left > 0.0:
		match HighBall.grade_of(-_p.catch_left, _p.is_leap_punch):
			HighBall.Grade.PERFECT: colour = C_DASH_READY
			HighBall.Grade.GOOD:  colour = C_GLOW_WHITE
			HighBall.Grade.TOUCH: colour = C_GLOW_LATE
			_:                    colour = C_GLOW_WARN
	elif _p.catch_on:
		colour = C_DASH_READY if absf(_p.catch_left) <= HighBall.PERFECT else C_GLOW_WHITE
	var radius := maxf(CATCH_RING + _p.catch_left * CATCH_CLOSES, CATCH_THIN)
	var width := 6.0 if _p.catch_on else 4.0
	draw_arc(Vector2.ZERO, CATCH_RING, 0.0, TAU, 32, Color(MatchSprites.OUTLINE, 0.8 * alpha), 7.0)
	draw_arc(Vector2.ZERO, CATCH_RING, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.75 * alpha), 3.0)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(MatchSprites.OUTLINE, alpha), width + 3.0)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(colour, alpha), width)


## The ring closing on somebody placed to block a kick. It meets the still one as the ball is struck,
## and is white while going for it now would be in time.
func _draw_block_ring() -> void:
	var is_on := _p.block_left <= BlockRules.ACTIVE
	var colour := C_GLOW_WHITE if is_on else C_RING_FILL
	var radius := maxf(CATCH_RING + _p.block_left * CATCH_CLOSES, CATCH_THIN)
	var width := 6.0 if is_on else 4.0
	draw_arc(Vector2.ZERO, CATCH_RING, 0.0, TAU, 32, Color(MatchSprites.OUTLINE, 0.8), 7.0)
	draw_arc(Vector2.ZERO, CATCH_RING, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.75), 3.0)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, MatchSprites.OUTLINE, width + 3.0)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, colour, width)


## A small ground-plane arrow at the feet pointing where the player faces. The figure
## only turns in eight steps (and may be watching the ball), so this is the exact read.
func _draw_facing_chevron() -> void:
	if _p.facing.length() < 0.01:
		return
	var f    := _p.facing.normalized()
	var perp := Vector2(-f.y, f.x)
	var tip  := f * (AIPlayer.PLAYER_RADIUS + 7.0)
	var bl   := f * (AIPlayer.PLAYER_RADIUS - 1.0) + perp * 5.0
	var br   := f * (AIPlayer.PLAYER_RADIUS - 1.0) - perp * 5.0
	draw_colored_polygon(PackedVector2Array([bl, br, tip]), C_CHEVRON)


## The stamina bar at the feet of a controlled player, or an AI on the ball against a person, in one block per full dash. A block is green
## once it holds a dash, and amber while it refills. The edge flashes red when a dash was asked for without one.
func _draw_dash_bar() -> void:
	var bar := Rect2(Vector2(-DASH_BAR.x * 0.5, DASH_BAR_Y), DASH_BAR)
	var was_refused := Engine.get_physics_frames() - _p.dash_refused_at < DashRules.REFUSED_TIME * Engine.physics_ticks_per_second
	draw_rect(bar.grow(3.0 if was_refused else 1.5), C_DASH_NONE if was_refused else MatchSprites.OUTLINE)
	var width := (DASH_BAR.x - (DashRules.DASHES - 1.0) * 1.5) / DashRules.DASHES
	for i in int(DashRules.DASHES):
		var block := Rect2(bar.position + Vector2(i * (width + 1.5), 0.0), Vector2(width, DASH_BAR.y))
		var full := clampf(_p.stamina * DashRules.DASHES - i, 0.0, 1.0)
		draw_rect(block, C_DASH_EMPTY)
		block.size.x *= full
		draw_rect(block, C_DASH_READY if full >= 1.0 else C_DASH_PART)


## Stun "stars" above the head (the matching ground ring is drawn in _draw).
func _draw_stun_stars() -> void:
	for i in 3:
		draw_circle(Vector2((i - 1) * 8.0, DOTS_Y), 2.5, C_STUN)


## An exclamation mark above an AI about to tackle a person. The red outline alone is easy
## to miss on a red jersey.
func _draw_warning() -> void:
	for pass_color: Color in [MatchSprites.OUTLINE, C_GLOW_WARN]:
		var edge := 2.0 if pass_color == MatchSprites.OUTLINE else 0.0
		draw_rect(Rect2(-2.5, SEL_Y - 24.0, 5.0, 13.0).grow(edge), pass_color)
		draw_rect(Rect2(-2.5, SEL_Y - 8.0, 5.0, 5.0).grow(edge), pass_color)


## A white badge with a red cross above somebody who is hurt.
func _draw_hurt() -> void:
	var at := Vector2(0.0, SEL_Y - (26.0 if _p.is_selected or _p.is_carrying else 12.0))
	draw_rect(Rect2(at - Vector2(8.0, 8.0), Vector2(16.0, 16.0)).grow(2.0), MatchSprites.OUTLINE)
	draw_rect(Rect2(at - Vector2(8.0, 8.0), Vector2(16.0, 16.0)), Color.WHITE)
	draw_rect(Rect2(at - Vector2(2.0, 6.0), Vector2(4.0, 12.0)), C_GLOW_WARN)
	draw_rect(Rect2(at - Vector2(6.0, 2.0), Vector2(12.0, 4.0)), C_GLOW_WARN)


## A white frame around the arrow of a person's own player, while a call would bring the ball.
func _draw_open(left: Vector2, right: Vector2, tip: Vector2) -> void:
	var frame := PackedVector2Array([left + Vector2(-5.0, -4.0), right + Vector2(5.0, -4.0),
			tip + Vector2(0.0, 5.0), left + Vector2(-5.0, -4.0)])
	draw_polyline(frame, MatchSprites.OUTLINE, 6.0)
	draw_polyline(frame, Color.WHITE, 3.0)


## Two arrowheads over a team-mate on a run for the ball, pointing the way they are going.
func _draw_run() -> void:
	var way := (_p.velocity if _p.velocity.length() > 20.0 else _p.facing) * Vector2(1.0, 0.5)
	way = way.normalized()
	var across := way.orthogonal()
	var centre := Vector2(0.0, SEL_Y - 26.0)   # clear of the kick preview's arrow
	for pass_color: Color in [MatchSprites.OUTLINE, C_RUN]:
		for along: float in [-5.0, 4.0]:
			var tip := centre + way * (along + 4.0)
			draw_polyline(PackedVector2Array([tip - way * 7.0 + across * 7.0, tip, tip - way * 7.0 - across * 7.0]),
					pass_color, 7.0 if pass_color == MatchSprites.OUTLINE else 3.5)


## Lines like a shout above somebody calling for the ball.
func _draw_call() -> void:
	for pass_color: Color in [MatchSprites.OUTLINE, Color.WHITE]:
		var width := 6.0 if pass_color == MatchSprites.OUTLINE else 3.0
		for angle: float in [-0.7, 0.0, 0.7]:
			var out := Vector2.UP.rotated(angle)
			draw_line(Vector2(0.0, SEL_Y - 14.0) + out * 6.0, Vector2(0.0, SEL_Y - 14.0) + out * 15.0,
					pass_color, width)


## A short arc in the facing direction while containing — a read on who you're
## jockeying and which way you're shepherding them.
func _draw_jockey() -> void:
	var a := _p.facing.angle()
	draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 6.0, a - 0.7, a + 0.7, 16, C_JOCKEY, 2.5, true)


## A thick arc behind somebody shielding the ball, all the way round that no tackle can come from.
func _draw_shield() -> void:
	var back := _p.facing.angle() + PI
	var half := PI - deg_to_rad(TackleRules.LOOSE_ONLY_DEGREES)
	draw_arc(Vector2.ZERO, SHIELD_RING, back - half, back + half, 24, MatchSprites.OUTLINE, 9.0)
	draw_arc(Vector2.ZERO, SHIELD_RING, back - half, back + half, 24, Color(C_JOCKEY, 1.0), 5.0)


## One dot for each step allowed. They grow once all four are used, when the next is a foul.
func _draw_step_dots() -> void:
	var spacing    := 11.0
	var total_w    := (AIPlayer.MAX_STEPS - 1.0) * spacing
	var y_off      := DOTS_Y
	var steps_used := int(_p.steps_taken)
	var size       := 6.0 if steps_used >= int(AIPlayer.MAX_STEPS) else 4.5
	for i in int(AIPlayer.MAX_STEPS):
		var cx  := -total_w * 0.5 + i * spacing
		var col := Color.RED if i < steps_used else Color(1.0, 1.0, 1.0, 0.45)
		draw_circle(Vector2(cx, y_off), size, col)
