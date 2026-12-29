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
const PAST_GOAL   := 60.0   # flat px the view follows a ball over the end line
const HOLD_LERP   := 2.5    # how quickly it turns to what frame() asks for
const REST_LERP   := 1.8    # how quickly it settles on a spot during a break
const SHAKE_DECAY   := 34.0   # px/sec the shake magnitude bleeds off

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

## The ball the camera tracks, or the player walking to a free. Either has drawn_spot(). Set by match_scene right after the scene spawns; the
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
const PULL_BACK  := 0.95  # … and at least this much, to see what is around the goal
const WIDEN_EDGE := 0.8   # share of the screen the ball and that spot may take up
const WIDEN_LERP := 5.0
const CLOSER_LERP := 1.6  # … and going closer, which is only for looks, so it is gentle
var _usual := 1.0
var _widened := 1.0       # times the usual zoom; over 1 is closer

# Set every frame with frame().
var _points: Array[Vector2] = []
var _widest := 1.0
var _closest := 1.0
var _hold := 0.0          # how much the middle of the points counts, against the usual view
var _held := 0.0          # … eased

# While there is no play: a spot on the flat pitch to rest on, and the zoom for it.
var _rest_spot := Vector2.INF
var _rest_zoom := 1.0
var _rest_pace := REST_LERP
var _cuts := false

## Set by move_in(): shown in place of look_at_spot until pull_back().
var _close_up := Vector2.INF

# Presentation-only RNG for the shake jitter — always randomised, never the seeded
# simulation RNG, so a jolt can never perturb a deterministic match.
var _fx_rng := RandomNumberGenerator.new()
var _shake_mag := 0.0


func _ready() -> void:
	_fx_rng.randomize()
	_usual = zoom.x


## Request a shake of at least `mag` pixels (the strongest pending request wins).
func add_shake(mag: float) -> void:
	cued.emit(&"add_shake", [mag])
	_shake_mag = maxf(_shake_mag, mag)


## Leave the ball and settle on a spot of the flat pitch, until follow_play().
func rest_on(spot: Vector2, zoomed: float, pace := REST_LERP) -> void:
	_rest_pace = pace
	_rest_spot = spot
	_rest_zoom = zoomed


## Go straight back to the ball, as close as before.
func follow_play() -> void:
	if not _rest_spot.is_finite():
		return
	_rest_spot = Vector2.INF
	_stop_framing()
	rotation = 0.0
	global_position = PitchProjection.ground(ball.global_position) * Vector2(1.0, CAM_VERT_BIAS)


## Show play from this close.
func show_play_at(how_close: float) -> void:
	_usual = how_close
	if not _rest_spot.is_finite():
		zoom = Vector2.ONE * _usual * _widened


## How close play is shown, leaving out what frame() makes of it.
func usual_zoom() -> float:
	return _usual


## Go as close as `closest` times the usual zoom while every one of `points` stays on screen, but no
## farther out than `widest`. They are canvas points. `hold` (0 to 1) is how far to turn from the usual
## view to the middle of them. Call it every frame; also_show comes before it.
func frame(points: Array[Vector2], widest: float, closest: float, hold: float) -> void:
	_points = points
	_widest = widest
	_closest = closest
	_hold = hold


func _stop_framing() -> void:
	_widened = 1.0
	zoom = Vector2.ONE * _usual
	_held = 0.0


## Go close, for a penalty, and lean towards (x, y) on the flat pitch. Numbers, because a cue can
## only carry those.
func move_in(how_close: float, x: float, y: float) -> void:
	cued.emit(&"move_in", [how_close, x, y])
	_stop_framing()
	show_play_at(how_close)
	_close_up = Vector2(x, y)


## Back to how play is shown.
func pull_back(how_close: float) -> void:
	cued.emit(&"pull_back", [how_close])
	_stop_framing()
	show_play_at(how_close)
	_close_up = Vector2.INF


## Go straight to what there is to see on the next frame, as a cut and not a move.
func cut() -> void:
	_cuts = true


func is_close_up() -> bool:
	return _close_up.is_finite()


func _process(delta: float) -> void:
	if _rest_spot.is_finite():
		_settle(delta)
	else:
		_follow(delta if not _cuts else 1000.0)
		_cuts = false
	_update_shake(delta)


func _settle(delta: float) -> void:
	var step := clampf(_rest_pace * delta, 0.0, 1.0)
	global_position = global_position.lerp(PitchProjection.ground(_rest_spot), step)
	zoom = zoom.lerp(Vector2.ONE * _rest_zoom, step)
	rotation = lerpf(rotation, 0.0, step)


## Drive the camera over the projected scene like a TV broadcast: a loose, smoothed
## follow that mostly turns (rotates) to track play left↔right while staying close to
## the pitch's vertical centre, rather than locking onto the ball.
func _follow(delta: float) -> void:
	if ball == null:
		return
	# A ball that has gone over the bar is left to fly on, with the goal still on screen.
	var most := PitchGeometry.HALF_LENGTH + PAST_GOAL
	var at: Vector2 = ball.drawn_spot()
	var target := PitchProjection.ground(Vector2(clampf(at.x, -most, most), at.y))
	var fit := _fit()
	_widen(target, fit, delta)
	var look_ahead := Vector2.ZERO
	var spot := _close_up if is_close_up() else look_at_spot
	if spot.is_finite():
		look_ahead = _look_ahead(target, PitchProjection.ground(spot))
	var wanted := Vector2(target.x, target.y * CAM_VERT_BIAS) + look_ahead
	# Points that don't fit can't be held in view, so then it is as if there were none.
	var hold := _hold * smoothstep(0.85, 1.1, fit) if not _points.is_empty() and not is_close_up() else 0.0
	_held = lerpf(_held, hold, clampf(HOLD_LERP * delta, 0.0, 1.0))
	if not _points.is_empty():
		wanted = _on_screen(wanted.lerp(_box().get_center(), _held), target, _held)
	var cam := global_position
	var follow_y := maxf(CAM_HURRY_Y if is_hurried else CAM_FOLLOW_Y, CAM_FOLLOW_X * _held)
	global_position = Vector2(lerpf(cam.x, wanted.x, clampf(CAM_FOLLOW_X * delta, 0.0, 1.0)),
			lerpf(cam.y, wanted.y, clampf(follow_y * delta, 0.0, 1.0)))
	# Pan/turn slightly toward whichever end the play is at — the broadcast "the
	# camera swings to follow the ball downfield" feel.
	var pan := clampf(at.x / PitchGeometry.HALF_LENGTH, -1.0, 1.0)
	rotation = lerpf(rotation, pan * CAM_MAX_ROT, clampf(CAM_ROT_LERP * delta, 0.0, 1.0))


## Pull back until `also_show` is in view as well as the ball at `from`, or go as close as frame() allows
## when its points could take `fit` times the usual zoom.
func _widen(from: Vector2, fit: float, delta: float) -> void:
	var wanted := 1.0
	if is_close_up():
		pass
	elif also_show.is_finite():
		var gap := (PitchProjection.ground(also_show) - from).abs()
		wanted = clampf(_room_for(gap), WIDEST, PULL_BACK)
	else:
		wanted = clampf(fit, _widest, _closest)
	var pace := WIDEN_LERP if wanted < _widened else CLOSER_LERP
	_widened = lerpf(_widened, wanted, clampf(pace * delta, 0.0, 1.0))
	if absf(_widened - wanted) < 0.001:
		_widened = wanted
	zoom = Vector2.ONE * _usual * _widened


## The most times the usual zoom at which something this size is on screen.
func _room_for(area: Vector2) -> float:
	var usual := get_viewport_rect().size / _usual * WIDEN_EDGE
	return minf(usual.x / maxf(area.x, 1.0), usual.y / maxf(area.y, 1.0))


func _fit() -> float:
	return _room_for(_box().size) if not _points.is_empty() else _closest


func _box() -> Rect2:
	var out := Rect2(_points[0], Vector2.ZERO)
	for point in _points:
		out = out.expand(point)
	return out


## `view` moved, by as much as `part` says, so that `spot` isn't near the edge of the screen.
func _on_screen(view: Vector2, spot: Vector2, part: float) -> Vector2:
	var most := get_viewport_rect().size / zoom * 0.5 * WIDEN_EDGE
	return view.lerp(view.clamp(spot - most, spot + most), part)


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
