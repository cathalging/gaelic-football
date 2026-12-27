class_name BroadcastCamera
extends Camera2D
## BroadcastCamera — the TV-style match camera, split out of match_scene.
##
## A free camera (not parented to the ball) that drives itself each frame: a loose,
## smoothed follow that mostly *turns* (rotates) to track play left↔right while
## staying near the pitch's vertical centre rather than locking onto the ball, plus a
## decaying screen-shake. match_scene wires the ball in on spawn and requests jolts
## via add_shake(); keeping all camera motion here keeps presentation out of the match
## script (see CLAUDE.md).

# Loose, smoothed follow that mostly turns to track play (see _follow).
const CAM_FOLLOW_X  := 5.0    # horizontal follow responsiveness (loose, smoothed)
const CAM_FOLLOW_Y  := 2.0    # vertical follow responsiveness (gentler)
const CAM_HURRY_Y   := 6.0    # … with a high ball in the air, to show where it lands in time
const CAM_VERT_BIAS := 0.55   # only drift this fraction toward the ball's screen y
const CAM_MAX_ROT   := 0.06   # rad of pan/turn at the extremes of the pitch
const CAM_ROT_LERP  := 2.5    # how quickly the pan eases toward its target angle
const LOOK_AHEAD_LIMIT := 0.7  # share of the half-screen the view may shift for a long kick
const REST_LERP   := 1.8    # how quickly it settles on a spot during a break
const SHAKE_DECAY   := 34.0   # px/sec the shake magnitude bleeds off

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

## The ball the camera tracks. Set by match_scene right after the scene spawns; the
## camera does nothing until it is wired (guards on null).
var ball: Node2D = null

## A spot on the flat pitch to keep in view as well as the ball, such as where a charged
## kick will land. Vector2.INF for none. match_scene sets it every frame.
var look_at_spot := Vector2.INF

## Get to look_at_spot sooner than usual. match_scene sets it every frame.
var is_hurried := false

## A spot that has to be in view with the ball, however far the camera must pull back: the goal, while a
## shot is lined up. Vector2.INF for none. match_scene sets it every frame.
var also_show := Vector2.INF
const WIDEST     := 0.6   # times the usual zoom
const PULL_BACK  := 0.87  # … and at least this much, to see what is around the goal
const WIDEN_EDGE := 0.8   # share of the screen the ball and that spot may take up
const WIDEN_LERP := 5.0
var _widened := 1.0

# While there is no play: a spot on the flat pitch to rest on, and the zoom for it.
var _rest_spot := Vector2.INF
var _rest_zoom := 1.0
var _play_zoom := Vector2.ONE

## Set by move_in(): shown in place of look_at_spot until pull_back().
var _close_up := Vector2.INF

# Presentation-only RNG for the shake jitter — always randomised, never the seeded
# simulation RNG, so a jolt can never perturb a deterministic match.
var _fx_rng := RandomNumberGenerator.new()
var _shake_mag := 0.0


func _ready() -> void:
	_fx_rng.randomize()


## Request a shake of at least `mag` pixels (the strongest pending request wins).
func add_shake(mag: float) -> void:
	cued.emit(&"add_shake", [mag])
	_shake_mag = maxf(_shake_mag, mag)


## Leave the ball and settle on a spot of the flat pitch, until follow_play().
func rest_on(spot: Vector2, zoomed: float) -> void:
	if not _rest_spot.is_finite():
		_play_zoom = zoom / _widened
		_widened = 1.0
	_rest_spot = spot
	_rest_zoom = zoomed


## Go straight back to the ball, as close as before.
func follow_play() -> void:
	if not _rest_spot.is_finite():
		return
	_rest_spot = Vector2.INF
	show_play_at(_play_zoom.x)
	rotation = 0.0
	global_position = PitchProjection.ground(ball.global_position) * Vector2(1.0, CAM_VERT_BIAS)


## Show play from this close.
func show_play_at(how_close: float) -> void:
	_widened = 1.0
	zoom = Vector2.ONE * how_close


## Go close, for a penalty, and lean towards (x, y) on the flat pitch. Numbers, because a cue can
## only carry those.
func move_in(how_close: float, x: float, y: float) -> void:
	cued.emit(&"move_in", [how_close, x, y])
	show_play_at(how_close)
	_close_up = Vector2(x, y)


## Back to how play is shown.
func pull_back(how_close: float) -> void:
	cued.emit(&"pull_back", [how_close])
	show_play_at(how_close)
	_close_up = Vector2.INF


func is_close_up() -> bool:
	return _close_up.is_finite()


func _process(delta: float) -> void:
	if _rest_spot.is_finite():
		_settle(delta)
	else:
		_follow(delta)
	_update_shake(delta)


func _settle(delta: float) -> void:
	var step := clampf(REST_LERP * delta, 0.0, 1.0)
	global_position = global_position.lerp(PitchProjection.ground(_rest_spot), step)
	zoom = zoom.lerp(Vector2.ONE * _rest_zoom, step)
	rotation = lerpf(rotation, 0.0, step)


## Drive the camera over the projected scene like a TV broadcast: a loose, smoothed
## follow that mostly turns (rotates) to track play left↔right while staying close to
## the pitch's vertical centre, rather than locking onto the ball.
func _follow(delta: float) -> void:
	if ball == null:
		return
	var target := PitchProjection.ground(ball.global_position)
	_widen(target, delta)
	var look_ahead := Vector2.ZERO
	var spot := _close_up if is_close_up() else look_at_spot
	if spot.is_finite():
		look_ahead = _look_ahead(target, PitchProjection.ground(spot))
	var cam := global_position
	var fx := lerpf(cam.x, target.x + look_ahead.x, clampf(CAM_FOLLOW_X * delta, 0.0, 1.0))
	var fy := lerpf(cam.y, target.y * CAM_VERT_BIAS + look_ahead.y, clampf((CAM_HURRY_Y if is_hurried else CAM_FOLLOW_Y) * delta, 0.0, 1.0))
	global_position = Vector2(fx, fy)
	# Pan/turn slightly toward whichever end the play is at — the broadcast "the
	# camera swings to follow the ball downfield" feel.
	var pan := clampf(ball.global_position.x / PitchGeometry.HALF_LENGTH, -1.0, 1.0)
	rotation = lerpf(rotation, pan * CAM_MAX_ROT, clampf(CAM_ROT_LERP * delta, 0.0, 1.0))


## Pull back until `also_show` is in view as well as the ball at `from`, or return to the usual zoom.
func _widen(from: Vector2, delta: float) -> void:
	var wanted := 1.0
	if also_show.is_finite() and not is_close_up():
		var gap := (PitchProjection.ground(also_show) - from).abs()
		var usual := get_viewport_rect().size / (zoom / _widened) * WIDEN_EDGE
		wanted = clampf(minf(usual.x / maxf(gap.x, 1.0), usual.y / maxf(gap.y, 1.0)), WIDEST, PULL_BACK)
	var now := lerpf(_widened, wanted, clampf(WIDEN_LERP * delta, 0.0, 1.0))
	if absf(now - wanted) < 0.001:
		now = wanted
	zoom *= now / _widened
	_widened = now


## How far to shift the view so `spot` shows too: halfway there, but never so far that the
## ball nears the edge of the screen. The shift is along the kick, so the mouse cursor keeps
## pointing the same way as the view moves under it.
func _look_ahead(from: Vector2, spot: Vector2) -> Vector2:
	var most := get_viewport_rect().size / zoom * 0.5 * LOOK_AHEAD_LIMIT
	var shift := (spot - from) * 0.5
	var over := maxf(absf(shift.x) / most.x, absf(shift.y) / most.y)
	return shift / maxf(over, 1.0)


## Bleed the shake off each frame, jittering the camera offset while it lasts.
func _update_shake(delta: float) -> void:
	if _shake_mag <= 0.0:
		offset = Vector2.ZERO
		return
	_shake_mag = maxf(0.0, _shake_mag - SHAKE_DECAY * delta)
	offset = Vector2(
		_fx_rng.randf_range(-_shake_mag, _shake_mag),
		_fx_rng.randf_range(-_shake_mag, _shake_mag)
	)
