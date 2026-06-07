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
const CAM_VERT_BIAS := 0.30   # only drift this fraction toward the ball's screen y
const CAM_MAX_ROT   := 0.06   # rad of pan/turn at the extremes of the pitch
const CAM_ROT_LERP  := 2.5    # how quickly the pan eases toward its target angle
const SHAKE_DECAY   := 34.0   # px/sec the shake magnitude bleeds off

## The ball the camera tracks. Set by match_scene right after the scene spawns; the
## camera does nothing until it is wired (guards on null).
var ball: Node2D = null

# Presentation-only RNG for the shake jitter — always randomised, never the seeded
# simulation RNG, so a jolt can never perturb a deterministic match.
var _fx_rng := RandomNumberGenerator.new()
var _shake_mag := 0.0


func _ready() -> void:
	_fx_rng.randomize()


## Request a shake of at least `mag` pixels (the strongest pending request wins).
func add_shake(mag: float) -> void:
	_shake_mag = maxf(_shake_mag, mag)


func _process(delta: float) -> void:
	_follow(delta)
	_update_shake(delta)


## Drive the camera over the projected scene like a TV broadcast: a loose, smoothed
## follow that mostly turns (rotates) to track play left↔right while staying close to
## the pitch's vertical centre, rather than locking onto the ball.
func _follow(delta: float) -> void:
	if ball == null:
		return
	var target := PitchProjection.ground(ball.global_position)
	var cam := global_position
	var fx := lerpf(cam.x, target.x,                 clampf(CAM_FOLLOW_X * delta, 0.0, 1.0))
	var fy := lerpf(cam.y, target.y * CAM_VERT_BIAS, clampf(CAM_FOLLOW_Y * delta, 0.0, 1.0))
	global_position = Vector2(fx, fy)
	# Pan/turn slightly toward whichever end the play is at — the broadcast "the
	# camera swings to follow the ball downfield" feel.
	var pan := clampf(ball.global_position.x / PitchGeometry.HALF_LENGTH, -1.0, 1.0)
	rotation = lerpf(rotation, pan * CAM_MAX_ROT, clampf(CAM_ROT_LERP * delta, 0.0, 1.0))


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
