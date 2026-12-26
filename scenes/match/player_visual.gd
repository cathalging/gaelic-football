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
const SPRITE_HEIGHT := 56.0
const SEL_Y   := -SPRITE_HEIGHT - 2.0     # selection-triangle tip, just above the head
const DOTS_Y  := -SPRITE_HEIGHT - 18.0    # step dots / stun stars, above the head
const CHEST_Y := -SPRITE_HEIGHT * 0.5     # aim-arrow origin, mid-figure

const GLOW_WIDTH := 2.0                   # outline thickness, in art pixels

const C_CHEVRON    := Color(1.0, 1.0, 1.0, 0.5)      # ground facing chevron
const C_AIM        := Color(1.0, 0.88, 0.1, 0.90)
const C_DASH_RDY   := Color(0.30, 1.00, 0.55, 0.95)  # dash ready ring
const C_DASH_CD    := Color(0.45, 0.45, 0.50, 0.55)  # dash cooling ring (track)
const C_DASH_FILL  := Color(0.30, 0.80, 1.00, 0.90)  # dash cooldown progress arc
const C_STUN       := Color(1.0, 0.85, 0.2, 0.95)    # stun indicator
const C_TACKLE_CD  := Color(0.55, 0.30, 0.28, 0.55)  # post-tackle recovery (can't yet)
const C_GLOW_CLEAN := Color(1.00, 1.00, 1.00)        # carrier: tackle now to win the ball
const C_GLOW_LOOSE := Color(1.00, 0.72, 0.10)        # carrier: tackle now to knock it loose
const C_GLOW_WARN  := Color(1.00, 0.15, 0.15)        # AI about to tackle a person
const C_JOCKEY     := Color(0.30, 0.80, 1.00, 0.85)  # contain arc

## The player this renders. Set by AIPlayer right after add_child; also resolved from
## the parent as a fallback so the node still works if added without explicit wiring.
var _p: AIPlayer = null

## Chooses the animation frame. Reads the player, never changes it.
var animator := PlayerAnimator.new()

var _glow := PlayerGlow.new()


func _ready() -> void:
	if _p == null:
		_p = get_parent() as AIPlayer
	material = MatchSprites.pixel_art_material()
	add_child(_glow)
	if _p.ball != null:
		_p.ball.released.connect(_on_ball_released)


func _physics_process(delta: float) -> void:
	if _p.replay:
		return   # match_scene shows the recorded poses
	animator.update(_p, delta)
	queue_redraw()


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
	#   • the UPRIGHT figure — the depth-scaled animation frame standing feet-on-ground;
	#   • the UPRIGHT labels — selection marker, step dots, stun, aim arrow, anchored
	#     above the head / at the chest.
	var gp   := _p.global_position
	var s    := PitchProjection.scale_at(gp.y)
	var base := PitchProjection.ground(gp) - gp   # node origin → projected ground

	# ── Ground plane ────────────────────────────────────────────────────────────
	draw_set_transform(base, 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, AIPlayer.PLAYER_RADIUS * 1.05, Color(0.0, 0.0, 0.0, 0.28))
	_draw_facing_chevron()
	if _p._stun_timer > 0.0:
		draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 6.0, 0.0, TAU, 28, C_STUN, 2.0, true)
	if _p.is_human_controlled:
		_draw_dash_ring()   # dash is available to any controlled player (trial)
		if not _p.is_carrying:
			if _p._jockeying:
				_draw_jockey()
			if _p._tackle_cd > 0.0:
				draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 10.0, 0.0, TAU, 32, C_TACKLE_CD, 2.0, true)
	var glow := _glow_color()
	if glow.a > 0.0:
		draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 8.0, 0.0, TAU, 32, glow, 4.0, true)

	# ── Upright billboard ───────────────────────────────────────────────────────
	draw_set_transform(base, 0.0, Vector2(s, s))
	_glow.transform = Transform2D(0.0, Vector2(s, s), 0.0, base)
	_glow.show_frame(glow, GLOW_WIDTH, animator.anim, animator.direction, animator.frame)
	_draw_figure()

	# ── Upright labels (above the head / at the chest) ──────────────────────────
	if _p.is_selected:
		var tip   := Vector2(0.0, SEL_Y)
		var left  := tip + Vector2(-7.0, -13.0)
		var right := tip + Vector2( 7.0, -13.0)
		draw_colored_polygon(PackedVector2Array([left, right, tip]), _p.marker_color)
	if _p._stun_timer > 0.0:
		_draw_stun_stars()
	if _p.tackle_windup > 0.0 and not _p.replay:
		_draw_warning()
	if _p.is_human_controlled:
		if _p.is_set_piece_taker or _p._pass_phase != 0 or _p._shoot_phase != 0:
			_draw_aim_arrow()
		if _p.is_carrying:
			_draw_step_dots()


## The outline and ring that mark a tackle: on the carrier when a person can make one, on an
## AI about to make one on a person. Transparent when there is none.
func _glow_color() -> Color:
	if _p.replay:
		return Color.TRANSPARENT
	if _p.tackle_windup > 0.0:
		return C_GLOW_WARN
	match _p.tackle_glow:
		TackleRules.Chance.CLEAN: return C_GLOW_CLEAN
		TackleRules.Chance.LOOSE: return C_GLOW_LOOSE
	return Color.TRANSPARENT


## The animated figure, with the ball in front of or behind it while it is held.
func _draw_figure() -> void:
	var a := animator
	var held := Vector3.ZERO
	if a.shows_ball:
		held = PlayerFrames.ball_anchor(a.anim, a.direction, a.frame)
		if held.z < 0.5:
			_draw_held_ball(held)
	PlayerFrames.draw(self, a.anim, a.direction, a.frame, _p._c_body)
	if a.shows_ball and held.z >= 0.5:
		_draw_held_ball(held)


func _draw_held_ball(at: Vector3) -> void:
	var held := MatchSprites.held_ball()
	var size := held.get_size() * PlayerFrames.DRAW_SCALE   # same pixel size as the figure
	draw_texture_rect(held, Rect2(Vector2(at.x, at.y) - size * 0.5, size), false)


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


## Ring around the human carrier showing dash availability: solid green when
## ready, otherwise a dim track with a blue arc filling as the cooldown recovers.
func _draw_dash_ring() -> void:
	var r := AIPlayer.PLAYER_RADIUS + 6.0
	if _p._dash_cd > 0.0:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, C_DASH_CD, 2.0, true)
		var frac  := clampf(1.0 - _p._dash_cd / AIPlayer.DASH_COOLDOWN, 0.0, 1.0)
		var start := -PI * 0.5
		draw_arc(Vector2.ZERO, r, start, start + TAU * frac, 32, C_DASH_FILL, 2.5, true)
	else:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, C_DASH_RDY, 2.5, true)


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


## A short arc in the facing direction while containing — a read on who you're
## jockeying and which way you're shepherding them.
func _draw_jockey() -> void:
	var a := _p.facing.angle()
	draw_arc(Vector2.ZERO, AIPlayer.PLAYER_RADIUS + 6.0, a - 0.7, a + 0.7, 16, C_JOCKEY, 2.5, true)


func _draw_aim_arrow() -> void:
	var o    := Vector2(0.0, CHEST_Y)   # springs from the chest, not the feet
	var tip  := o + _p.aim_dir * 52.0
	var perp := Vector2(-_p.aim_dir.y, _p.aim_dir.x)
	draw_line(o, tip,                                            C_AIM, 2.0)
	draw_line(tip, tip - _p.aim_dir * 11.0 + perp * 7.0,        C_AIM, 2.0)
	draw_line(tip, tip - _p.aim_dir * 11.0 - perp * 7.0,        C_AIM, 2.0)


func _draw_step_dots() -> void:
	var spacing    := 11.0
	var total_w    := (AIPlayer.MAX_STEPS - 1.0) * spacing
	var y_off      := DOTS_Y
	var steps_used := int(_p.steps_taken)
	for i in int(AIPlayer.MAX_STEPS):
		var cx  := -total_w * 0.5 + i * spacing
		var col := Color.RED if i < steps_used else Color(1.0, 1.0, 1.0, 0.45)
		draw_circle(Vector2(cx, y_off), 4.5, col)
