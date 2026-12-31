class_name Ball
extends CharacterBody2D
## Ball — physics, states, and rendering for the match ball.
##
## Height is a separate scalar that simulates the ball rising and falling on a
## kick. It does not affect the 2D world position — it only shifts the draw
## offset and scales the ground shadow, giving a top-down arc illusion.

enum State { FREE, CARRIED, FLYING }

## Emitted when a player strikes the ball, so their figure can play the strike. `kind` is
## KICK or HAND_PASS. Presentation only: nothing in the match logic may depend on it.
## A player got the ball in open play, not placed in their hands for a restart.
signal gathered(by: Node2D)
signal released(by: Node2D, kind: StringName, direction: Vector2)

## Something happened to the ball that can be heard: `sound` is one of MatchAudio's sounds and
## `strength` (0..1) how hard it was. Presentation only, like `released`.
signal heard(sound: StringName, strength: float)

const KICK      := &"kick"
const HAND_PASS := &"hand_pass"

var ball_state: State = State.FREE
var carrier: Node2D = null

## Team (0 = home, 1 = away) that last had possession. Used by the referee to
## decide 45s vs kickouts and which side a sideline ball goes to. -1 = untouched.
var last_touch_team: int = -1

## Set by match_scene before the first pass/shot so scoring logic can branch.
var is_goal_attempt := false
## Seconds the current carrier has held the ball. Defenders hold off a fresh carrier (see
## AIBrain.press_target).
var carried_for := 0.0

## Seconds until anyone can gather a ball that was just knocked loose (see TackleRules).
var skid_time := 0.0

## Where the ball was last struck from, and how long it has been in the air since (see PassCut).
var struck_from := Vector2.ZERO
var air_time := 0.0
var is_kicked := false    # by foot, not by hand
var _flight_peak := 0.0   # how high this flight goes

## Play is stopped and nobody may gather or strike the ball. Set by match_scene when the
## whistle goes; cleared when the ball is next given to a player.
var dead := false

## Set by match_scene once a goal is scored: the net holds the ball. Cleared on pick-up.
var in_net := false
## The ball was last struck straight from a set piece (see Referee, square ball).
var from_set_piece := false

## The player who took the current shot — set on release, used to credit scorers.
## Cleared on pick-up so a score is only credited to whoever actually shot it.
var shooter: Node2D = null
## The current shot is worth two over the bar, for where it was kicked from. Set by match_scene.
var is_two := false
## Placed for a 45, which is only ever worth one. Set by match_scene, and cleared on pick-up.
var is_45 := false
## Placed on the grass for a kick that has to be off the ground: a kickout, a 45 or a penalty. Set by match_scene,
## and cleared once it is kicked or picked up.
var on_ground := false
## The team whose kickout this is until it has gone outside the arc, or -1. They can't gather it
## before then (see KickoutRules). Set by match_scene, and cleared on pick-up.
var kickout_team := -1
## The AI teammate a pass is intended for. Transient scene state only: the
## receiving player uses the projected landing point to run onto the ball instead
## of everyone reacting to the ball's old position. Cleared as soon as it is gathered.
var intended_receiver: Node2D = null

## Set by match_scene during the goal replay — the ball suspends its own physics
## and is positioned frame-by-frame from the recorded buffer.
var replay_frozen := false
## During the replay, whether the recorded frame has the ball in a player's hands.
var replay_held := false

## Only shown here: the match is run at another computer (see AIPlayer.is_puppet).
var is_puppet := false

# Horizontal & vertical physics now live in BallPhysics (systems/match/) as pure,
# node-free maths the headless sim shares — see release_* and _physics_process. GRAVITY
# is re-exported here so the long-standing Ball.GRAVITY call sites keep working.

# Vertical (arc) simulation — does not affect world position
var height          := 0.0
var vertical_speed  := 0.0
const GRAVITY       := BallPhysics.GRAVITY  # px / s² (gentler = longer hang time so shots carry over the line)

## Arc height (px) of the crossbar. A shot crossing the goal line ABOVE this is a
## point (over the bar); AT or BELOW it is a goal (driven in under the bar).
## match_scene reads this to score, and _draw rings the ball once it clears this
## height so "over the bar" reads at a glance. Single source of truth in PitchGeometry.
const CROSSBAR_HEIGHT := PitchGeometry.CROSSBAR_HEIGHT

## Steady lateral push (px/s²) applied to a ball in flight, set once per match by
## match_scene. Long kicks drift with it; short hand passes barely feel it.
var wind := Vector2.ZERO

## The push that bends a curled shot while it is in the air (see ShotRules).
var curl := Vector2.ZERO

# Visuals
const RADIUS  := 8.0
const C_OVER_BAR := Color(1.0, 0.85, 0.25, 0.9)  # halo when the ball is over crossbar height

## Generated ball billboard (see MatchSprites). Swappable for real art — assign a
## Texture2D before the first draw and nothing else changes.
var sprite: Texture2D = null

# A ball that comes down waits this long to be heard, so that one caught as it lands sounds
# like a catch and not like a bounce as well.
const LANDING_WAIT := 0.05
const HARD_LANDING := 170.0   # falling speed (px/s) of the loudest bounce
var _landing_speed := 0.0     # of a landing not heard yet; 0 = none
var _landing_age   := 0.0
var _net_shaken    := false
var _motion := StepMotion.new()


func _ready() -> void:
	if sprite == null:
		sprite = MatchSprites.ball()
	material = MatchSprites.pixel_art_material()
	_motion.put_at(global_position, height)


func _physics_process(delta: float) -> void:
	if replay_frozen or is_puppet:
		# Goal replay — match_scene positions us from the recorded buffer.
		_motion.put_at(global_position, height)
		queue_redraw()
		return
	# Collision is only active for a loose ball on the ground (FREE). While CARRIED
	# the shape would depenetrate the carrier and launch them; while FLYING the
	# ball is in the air and must pass *over* players — otherwise shots and passes
	# get stopped by bodies they should be sailing past (see BlockRules).
	$CollisionShape2D.disabled = ball_state != State.FREE
	skid_time = maxf(0.0, skid_time - delta)
	match ball_state:
		State.FREE:
			_hear_landing(delta)
			velocity = BallPhysics.ground_friction_step(velocity, delta)
			move_and_slide()
		State.CARRIED:
			if carrier:
				global_position = carrier.global_position
			velocity = Vector2.ZERO
			carried_for += delta
		State.FLYING:
			air_time += delta
			_flight_peak = maxf(_flight_peak, HighBall.peak(height, vertical_speed))
			velocity += drift() * delta   # the ball drifts on the breeze while airborne
			move_and_slide()
			vertical_speed -= GRAVITY * delta
			height += vertical_speed * delta
			if height <= 0.0:
				_landing_speed = -vertical_speed
				_landing_age   = 0.0
				height = 0.0
				vertical_speed = 0.0
				ball_state = State.FREE
	if in_net:
		_stop_in_net()
	_motion.step_to(global_position, height)


func _process(_delta: float) -> void:
	queue_redraw()   # it is on the way from one step to the next, or now in somebody's hands


## Where it is seen to be: x and y on the flat pitch, and its height (see StepMotion). No rule may ask.
func drawn_at() -> Vector3:
	if replay_frozen:
		return Vector3(global_position.x, global_position.y, height)
	if carrier is AIPlayer:
		var held := (carrier as AIPlayer).drawn_spot()
		return Vector3(held.x, held.y, height)
	return Vector3(global_position.x, global_position.y, height) if is_puppet else _motion.now()


## The same on the flat pitch alone.
func drawn_spot() -> Vector2:
	var at := drawn_at()
	return Vector2(at.x, at.y)


## Everything that pushes the ball sideways in the air.
func drift() -> Vector2:
	return wind + curl


func _hear_landing(delta: float) -> void:
	if _landing_speed <= 0.0:
		return
	_landing_age += delta
	if _landing_age >= LANDING_WAIT:
		heard.emit(&"bounce", clampf(_landing_speed / HARD_LANDING, 0.0, 1.0))
		_landing_speed = 0.0


## Keep the ball inside the net, which takes the pace off it.
func _stop_in_net() -> void:
	var end_sign := signf(global_position.x)
	var deepest := PitchGeometry.HALF_LENGTH + PitchGeometry.GOAL_DEPTH - RADIUS
	var widest := PitchGeometry.GOAL_HW - RADIUS
	if not _net_shaken and (global_position.x * end_sign > deepest or absf(global_position.y) > widest):
		_net_shaken = true
		heard.emit(&"net", clampf(velocity.length() / 500.0, 0.0, 1.0))
	if global_position.x * end_sign > deepest:
		global_position.x = end_sign * deepest
		velocity = Vector2.ZERO
	if absf(global_position.y) > widest:
		global_position.y = signf(global_position.y) * widest
		velocity.y = 0.0


## Called by a player node when it picks the ball up. `placed` is for a ball put in their
## hands for a restart, which makes no sound.
func pick_up(new_carrier: Node2D, placed: bool = false) -> void:
	if not placed and ball_state != State.CARRIED:
		var from_air := ball_state == State.FLYING or _landing_speed > 0.0
		heard.emit(&"catch" if from_air else &"pickup", 1.0)
	if not placed:
		gathered.emit(new_carrier)
	_landing_speed = 0.0
	_net_shaken    = false
	ball_state   = State.CARRIED
	carrier      = new_carrier
	carried_for  = 0.0
	dead         = false
	in_net       = false
	skid_time    = 0.0
	shooter      = null   # a fresh carry — clear any stale shooter credit
	is_two       = false
	is_45        = false
	on_ground    = false
	kickout_team = -1
	intended_receiver = null
	height       = 0.0
	vertical_speed = 0.0
	velocity     = Vector2.ZERO
	curl         = Vector2.ZERO
	var t: Variant = new_carrier.get("team")
	if t != null:
		last_touch_team = t


# Hand pass — short, flat punch. Distance scales with the hold (power 0..1): a quick
# tap is a short pass to a nearby player; a full hold reaches the old fixed range. The
# launch profile (speed/loft) lives in BallPhysics so the sim shares it.

## Hand pass — punched along `direction`; distance scaled by `power` (0..1).
func release_hand_pass(direction: Vector2, power: float = 1.0, receiver: Node2D = null) -> void:
	released.emit(carrier, HAND_PASS, direction)
	heard.emit(HAND_PASS, power)
	carrier      = null
	_begin_flight()
	var launch := BallPhysics.hand_pass(direction, power)
	velocity       = launch["velocity"]
	height         = launch["height"]
	vertical_speed = launch["vertical_speed"]
	is_kicked       = false
	is_goal_attempt = false
	curl         = Vector2.ZERO
	shooter      = null     # a pass is not a shot — it can't register a score
	intended_receiver = receiver


## Kicked pass — flatter than a shot, but with far more range than a hand pass: a
## full-power kick pass is a long, raking ball downfield. power 0..1 from the hold.
func release_kick_pass(direction: Vector2, power: float, receiver: Node2D = null) -> void:
	released.emit(carrier, KICK, direction)
	heard.emit(KICK, power)
	carrier        = null
	_begin_flight()
	is_goal_attempt = false
	curl           = Vector2.ZERO
	shooter        = null   # a pass is not a shot — it can't register a score
	intended_receiver = receiver
	var launch := BallPhysics.kick_pass(direction, power)
	velocity       = launch["velocity"]
	vertical_speed = launch["vertical_speed"]
	height         = launch["height"]


## Charged kick. power 0..1. is_goal drives the scoring branch in match_scene.
## A point attempt is lofted so it clears the bar; a goal attempt is driven in
## low and hard, so it is the easiest kick to block (see BlockRules).
## `bend` curls it (see ShotRules.curl).
func release_kick(direction: Vector2, power: float, is_goal: bool, bend := 0.0) -> void:
	# A first-time strike has no carrier, only a shooter.
	released.emit(carrier if carrier != null else shooter, KICK, direction)
	heard.emit(KICK, power)
	from_set_piece = carrier != null and carrier.get("is_set_piece_taker") == true
	carrier      = null
	_begin_flight()
	is_goal_attempt = is_goal
	intended_receiver = null
	# A goal attempt stays low; a point is lofted to clear the bar. Both
	# launch profiles live in BallPhysics so the sim resolves shots the same way.
	var launch := ShotRules.launch(global_position, direction, power, is_goal, bend)
	curl           = launch["curl"]
	velocity       = launch["velocity"]
	vertical_speed = launch["vertical_speed"]
	height         = launch["height"]


## Outcome: an opponent got a hand to the pass but didn't hold it.
func deflect(by_team: int) -> void:
	ball_state      = State.FREE
	velocity        *= PassCut.DEFLECT_PACE
	height          = 0.0
	vertical_speed  = 0.0
	skid_time       = PassCut.DEFLECT_SKID
	last_touch_team = by_team
	intended_receiver = null


## Outcome: an opponent charged down the kick.
func charge_down(by_team: int, spill: Vector2) -> void:
	velocity        = spill
	curl            = Vector2.ZERO
	is_goal_attempt = false
	shooter         = null
	is_two          = false
	is_45           = false
	intended_receiver = null
	last_touch_team = by_team
	ball_state      = State.FREE
	height          = 0.0
	vertical_speed  = 0.0
	skid_time       = BlockRules.SKID_TIME


## True while a pass that can be cut out is in the air: one too low to be a HighBall.
func is_flat_pass() -> bool:
	return ball_state == State.FLYING and shooter == null and not is_goal_attempt and not dead and kickout_team == -1 \
			and maxf(_flight_peak, HighBall.peak(height, vertical_speed)) < HighBall.MIN_PEAK


## Forget how the ball was last struck, before a throw-in.
func clear_kick() -> void:
	shooter           = null
	intended_receiver = null
	is_goal_attempt   = false
	is_two            = false
	is_45             = false
	is_kicked         = false
	kickout_team      = -1
	curl              = Vector2.ZERO
	skid_time         = 0.0
	dead              = false
	in_net            = false


func _begin_flight() -> void:
	ball_state  = State.FLYING
	on_ground   = false
	struck_from = global_position
	is_kicked   = true
	air_time    = 0.0
	_flight_peak = 0.0


## Where the current airborne ball will land if no player gets there first. Used by
## AI receivers and loose-ball chasers so they anticipate a pass rather than trail it.
func predicted_landing_point() -> Vector2:
	if ball_state != State.FLYING:
		return global_position
	return BallPhysics.landing_point(global_position, velocity, drift(), height, vertical_speed)


func _draw() -> void:
	# 2.5D height illusion in the broadcast view (see PitchProjection). The SHADOW
	# sits on the projected ground at the ball's true world position — the honest
	# read of where it is relative to the posts (what scoring uses) — and shrinks as
	# the ball climbs. The ball SPRITE lifts along the same height→screen mapping the
	# goalposts use, so a lofted point visibly clears the crossbar, while its size is
	# led by depth (near = big, far = small) so it sits properly in the tilted space.
	if (replay_held if replay_frozen else ball_state == State.CARRIED):
		return   # the carrier's PlayerVisual draws it in their hands
	var seen := drawn_at()
	var gp   := Vector2(seen.x, seen.y)
	var up   := seen.z
	var s    := PitchProjection.scale_at(gp.y)
	var base := PitchProjection.ground(gp) - global_position   # node origin → projected ground

	# Ground shadow — a flattened ellipse that shrinks as the ball climbs.
	var shrink := clampf(1.0 - up / 240.0, 0.35, 1.0)
	draw_set_transform(base, 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, RADIUS * shrink, Color(0.0, 0.0, 0.0, 0.30))

	# Ball sprite. Size is led by the DEPTH scale `s` (nearer touchline = bigger,
	# far = smaller) so the ball sits in the 2.5D space; height is read from the lift
	# and the over-bar ring, not by ballooning the ball — in a side-on view a lofted
	# ball rises and recedes, it doesn't grow. So `grow` is only a subtle "coming at
	# you" pop, capped low, and never fights the depth cue.
	var lift_px := PitchProjection.lift(gp.y, up)
	var grow    := clampf(1.0 + up / 320.0, 1.0, 1.2)
	draw_set_transform(base + Vector2(0.0, -lift_px), 0.0, Vector2(s * grow, s * grow))
	if sprite != null:
		var d := RADIUS * 2.0
		draw_texture_rect(sprite, Rect2(-d * 0.5, -d * 0.5, d, d), false)
	else:
		draw_circle(Vector2.ZERO, RADIUS, Color(0.97, 0.93, 0.80))

	# Over the crossbar — ring the ball so "this is a point, sailing over the bar"
	# reads instantly (and a driven goal attempt staying under the bar does not). Not
	# while carried — the carry lift isn't a shot clearing the bar.
	if up > CROSSBAR_HEIGHT:
		draw_arc(Vector2.ZERO, RADIUS + 4.0, 0.0, TAU, 24, C_OVER_BAR, 2.0)
