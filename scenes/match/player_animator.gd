class_name PlayerAnimator
extends RefCounted
## PlayerAnimator — picks which frame a player shows. PRESENTATION ONLY.
##
## Watches an AIPlayer from the outside: it reads the player's state and notices changes
## (a solo starting, a tackle landing), and never writes back, so nothing here can affect
## the match. PlayerVisual owns one, calls update() every physics frame and draws the
## result with PlayerFrames.
##
## Two layers. A one-shot (kick, catch, tackle …) plays through once. Otherwise a looping
## animation is chosen from what the player is doing right now.

## Frame a kick or hand pass is struck on. A wind-up shows the frames before it, and the
## release, when the ball has already gone, plays from here.
const STRIKE_FRAME := 3
## Frame of the catch where the ball reaches the hands. Earlier frames are the reach.
const CATCH_FRAME  := 3

const RUN_START  := 32.0    # speed (px/s) at which a standing player breaks into a run …
const RUN_STOP   := 16.0    # … and the lower one at which they stop, so it can't flicker
const STRIDE     := 84.0   # px covered by one full run cycle (two steps)
const MAX_CYCLES := 3.0     # run cycles per second at most, so a dash isn't a blur
const JOCKEY_FPS := 12.0
const IDLE_FPS   := 6.0
const REACH_TIME := 0.25    # seconds before a dropping ball lands that the arms go up
const CATCH_MEMORY := 0.12  # a ball gathered this soon after flying was caught, not picked up
const FALL_FPS := 11.0      # going down and getting up after a foul
const DIVE_FPS := 9.0       # a keeper's dive, which starts on its second frame and lands on its fifth
const LYING_FRAME := 4
const ANIM_BITS := 8        # how far up the animation is in a packed pose
const TURN_SLACK := 0.12    # rad past a direction's edge before the sprite turns to the next

# One-shot playback speeds, frames per second.
const ONE_SHOT_FPS: Dictionary = {
	&"solo": 16.0, &"bounce": 16.0, &"kick": 14.0, &"hand_pass": 16.0,
	&"catch": 14.0, &"pickup": 16.0, &"tackle": 16.0,
	&"stagger_forward": 14.0, &"stagger_back": 14.0,
}

## The frame to draw now.
var anim: StringName = &"idle"
var direction := 0
var frame := 0
## True while the player holds the ball, when PlayerVisual draws it and the Ball node doesn't.
var shows_ball := false
## … and it is on the grass in front of them, not in their hands (Ball.on_ground).
var ball_is_down := false

var _one_shot: StringName = &""
var _time := 0.0            # position in the one-shot, in frames
var _phase := 0.0           # position in the looping animation, 0..1
var _moving := false
var _own_direction := 0     # for run_on()
var _locked_facing := Vector2.ZERO   # a strike keeps facing the way the ball went
var _since_flying := INF

# Last frame's player state, for noticing changes.
var _was_carrying := false
var _was_bounced := false
var _last_solo := 0.0
var _last_tackle_cd := 0.0


## The ball left this player's hands or boot. `kind` is Ball.KICK or Ball.HAND_PASS.
func strike(kind: StringName, ball_direction: Vector2) -> void:
	_play(&"hand_pass" if kind == Ball.HAND_PASS else &"kick", STRIKE_FRAME)
	_locked_facing = ball_direction


## They have been hit hard, from behind if `forward`, and nearly go over.
func stagger(forward: bool) -> void:
	_play(&"stagger_forward" if forward else &"stagger_back")


## Advance by `delta` and choose the frame for the player's current state.
func update(p: AIPlayer, delta: float) -> void:
	_notice_changes(p, delta)
	ball_is_down = p.is_carrying and p.ball != null and p.ball.on_ground
	var speed := p.velocity.length() if not p.frozen else 0.0
	_moving = speed > (RUN_STOP if _moving else RUN_START)

	if p.is_down():
		_one_shot = &""
		_show_fall(p)
		direction  = turned(direction, p.facing)
		shows_ball = p.is_carrying
		return

	if p.block_time > 0.0:
		_one_shot = &""
		_show(&"block", int(1.0 + (1.0 - p.block_time / BlockRules.ACTIVE) * 4.0))
		direction  = turned(direction, p.facing)
		shows_ball = false
		return

	if _one_shot != &"":
		_time += ONE_SHOT_FPS[_one_shot] * delta
		if _time >= PlayerFrames.FRAME_COUNT or _is_cut_short(p):
			_one_shot = &""
	if _one_shot != &"":
		_show(_one_shot, int(_time))
	else:
		_choose_loop(p, speed, delta)

	direction = turned(direction, _visual_facing(p))
	shows_ball = p.is_carrying


## The current frame packed into one int, for the goal replay buffer.
func pack() -> int:
	var index := PlayerFrames.ANIMATIONS.find(anim)
	return ((((index << 3 | direction) << 3) | frame) << 1 | int(ball_is_down)) << 1 | int(shows_ball)


## Show a frame recorded with pack().
func unpack(pose: int) -> void:
	shows_ball   = (pose & 1) == 1
	ball_is_down = (pose >> 1 & 1) == 1
	frame        = (pose >> 2) & 7
	direction    = (pose >> 5) & 7
	anim         = PlayerFrames.ANIMATIONS[mini(pose >> ANIM_BITS, PlayerFrames.ANIMATIONS.size() - 1)]


## After unpack(): if they are only running or standing, do so the way `p` is moving now.
func run_on(p: AIPlayer, delta: float) -> void:
	if anim not in [&"idle", &"run", &"carry", &"carry_run", &"jockey"] or _is_winding_up(p):
		return
	var speed := p.velocity.length()
	_moving = speed > (RUN_STOP if _moving else RUN_START)
	_choose_loop(p, speed, delta)
	_own_direction = turned(_own_direction, _visual_facing(p))
	direction = _own_direction


# ── One-shots ─────────────────────────────────────────────────────────────────

func _notice_changes(p: AIPlayer, delta: float) -> void:
	var flying := p.ball != null and p.ball.ball_state == Ball.State.FLYING
	_since_flying = 0.0 if flying else _since_flying + delta

	if p.is_carrying and not _was_carrying and not p.frozen:
		if _since_flying < CATCH_MEMORY:
			_play(&"catch", CATCH_FRAME)
		else:
			_play(&"pickup", 1)
	if p.is_carrying and p._solo_slow > _last_solo:
		_play(&"solo")
	if p.is_carrying and p.has_bounced and not _was_bounced:
		_play(&"bounce")
	# Every tackle outcome, won or missed, starts the tackler's cooldown. Checked last
	# so that a clean steal shows the tackle and not the ball being gathered.
	if p._tackle_cd > _last_tackle_cd and p._tackle_cd != BlockRules.COOLDOWN:
		_play(&"tackle", 1)

	_was_carrying   = p.is_carrying
	_was_bounced    = p.has_bounced
	_last_solo      = p._solo_slow
	_last_tackle_cd = p._tackle_cd


func _play(one_shot: StringName, from_frame: int = 0) -> void:
	_one_shot = one_shot
	_time = from_frame
	_locked_facing = Vector2.ZERO


## True once the one-shot no longer fits: the ball it handles is gone, the player has the
## ball back after striking it, or they have been knocked off their stride.
func _is_cut_short(p: AIPlayer) -> bool:
	match _one_shot:
		&"solo", &"bounce", &"catch", &"pickup":
			return not p.is_carrying
		&"kick", &"hand_pass":
			return p.is_carrying or p._stun_timer > 0.0
		&"stagger_forward", &"stagger_back":
			return p.is_carrying or (p._stun_timer <= 0.0 and _moving)
	return false


# ── Looping animations ────────────────────────────────────────────────────────

func _choose_loop(p: AIPlayer, speed: float, delta: float) -> void:
	if p._stun_timer > 0.0:
		_loop(&"stunned", IDLE_FPS / PlayerFrames.FRAME_COUNT, delta)
	elif p.is_carrying and not _moving and _is_winding_up(p):
		_show_wind_up(p)
	elif not p.is_carrying and p.leap_left > 0.0:
		_show(&"hand_pass" if p.is_leap_punch else &"catch", STRIKE_FRAME - 1)
	elif not p.is_carrying and _is_ball_dropping_in(p):
		_show(&"catch", int(lerpf(CATCH_FRAME, 0.0, _time_to_land(p.ball) / REACH_TIME)))
	elif _is_containing(p):
		_loop(&"jockey", (JOCKEY_FPS if _moving else IDLE_FPS) / PlayerFrames.FRAME_COUNT, delta)
	elif _moving:
		_loop(&"carry_run" if p.is_carrying else &"run", minf(speed / STRIDE, MAX_CYCLES), delta)
	else:
		_loop(&"carry" if p.is_carrying and not ball_is_down else &"idle", IDLE_FPS / PlayerFrames.FRAME_COUNT, delta)


func _show(which: StringName, at_frame: int) -> void:
	anim  = which
	frame = clampi(at_frame, 0, PlayerFrames.FRAME_COUNT - 1)


func _loop(which: StringName, cycles_per_second: float, delta: float) -> void:
	_phase = fposmod(_phase + cycles_per_second * delta, 1.0)
	_show(which, int(_phase * PlayerFrames.FRAME_COUNT))


func _is_winding_up(p: AIPlayer) -> bool:
	return p.is_winding_up() or p.is_charging_kick()


## Draw the leg back as the power bar fills; a hand pass has no bar and just cocks the fist.
func _show_wind_up(p: AIPlayer) -> void:
	if not p.is_charging_kick() and not ball_is_down:
		_show(&"hand_pass", 1)
		return
	_show(&"kick", int(clampf(p.windup_power() * 4.0, 0.0, STRIKE_FRAME - 1.0)))


## Down in the first frames, up in the last, and lying still in between.
func _show_fall(p: AIPlayer) -> void:
	var falling := int(1.0 + p.down_time_spent() * DIVE_FPS) if p.is_diving() else int(p.down_time_spent() * FALL_FPS)
	if p.is_carrying:
		falling = LYING_FRAME
	var rising := PlayerFrames.FRAME_COUNT - 1 - int(p.down_time_left() * FALL_FPS)
	_show(p.dive_animation() if p.is_diving() else &"knocked_forward" if p.fell_forward else &"knocked_back",
			maxi(mini(falling, LYING_FRAME), rising))


## Shadowing the carrier, or a goalkeeper set on their line.
func _is_containing(p: AIPlayer) -> bool:
	if p.is_carrying or p.frozen:
		return false
	return p._jockeying or (p.is_keeper and not p.is_human_controlled and not _is_ball_loose(p))


func _is_ball_loose(p: AIPlayer) -> bool:
	return p.ball != null and p.ball.ball_state == Ball.State.FREE


func _is_ball_dropping_in(p: AIPlayer) -> bool:
	return p.ball != null and p.ball.ball_state == Ball.State.FLYING \
			and _time_to_land(p.ball) < REACH_TIME \
			and p.global_position.distance_to(p.ball.predicted_landing_point()) < AIPlayer.PICK_RADIUS


## Seconds until an airborne ball reaches the ground.
func _time_to_land(ball: Ball) -> float:
	var v := ball.vertical_speed
	return (v + sqrt(v * v + 2.0 * Ball.GRAVITY * maxf(ball.height, 0.0))) / Ball.GRAVITY


# ── Direction ─────────────────────────────────────────────────────────────────

## Which way the figure faces. Usually the player's own facing, but someone lining up a
## kick looks along it and someone with nothing to do watches the ball.
func _visual_facing(p: AIPlayer) -> Vector2:
	if _one_shot != &"" and _locked_facing != Vector2.ZERO:
		return _locked_facing
	if p.is_carrying and p.is_human_controlled and not _moving \
			and (p.is_set_piece_taker or _is_winding_up(p)):
		return p.aim_dir
	var watching := anim == &"idle" or anim == &"catch" or (anim == &"jockey" and p.is_keeper)
	if watching and not p.is_carrying and not p.is_human_controlled and p.ball != null:
		return p.ball.global_position - p.global_position
	return p.facing


## The drawn direction nearest `facing`, holding on to `current` slightly past the edge
## between two of them so a heading that sits on it doesn't flicker.
static func turned(current: int, toward: Vector2) -> int:
	if toward.length() < 0.01:
		return current
	var sector := TAU / PlayerFrames.DIRECTIONS
	if absf(angle_difference(current * sector, toward.angle())) > sector * 0.5 + TURN_SLACK:
		return posmod(roundi(toward.angle() / sector), PlayerFrames.DIRECTIONS)
	return current
