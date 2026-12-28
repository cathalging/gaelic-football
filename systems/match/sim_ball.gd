class_name SimBall
extends RefCounted
## SimBall — the match ball as pure, node-free data: the headless mirror of the Ball node
## (see scenes/match/ball.gd). Same fields (position, the separate arc-height scalar,
## velocity, possession, the shooter that lets a score be credited), but on a plain object
## so the sim needs no scene. The flight integration that moves it lives in MatchRunner and
## shares BallPhysics with the live Ball, so a simulated and a played ball fly identically.

## Mirrors Ball.State: a loose ball on the ground, a held ball, or one in flight.
enum State { FREE, CARRIED, FLYING }

var state: State = State.FREE
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var height := 0.0            # arc height (px); never moves the 2D position, only scores/landing
var vertical_speed := 0.0
var carrier: SimPlayer = null
var carried_for := 0.0       # seconds the carrier has held it; mirrors Ball.carried_for
var skid_time := 0.0         # seconds until it can be gathered; mirrors Ball.skid_time
var struck_from := Vector2.ZERO   # these three mirror Ball, for PassCut
var air_time := 0.0
var is_flat_pass := false
var is_kicked := false
var kicker: SimPlayer = null    # who struck it, while it could still be blocked
var shooter: SimPlayer = null   # who struck the current shot — cleared on pick-up/pass
var intended_receiver: SimPlayer = null  # transient pass target; mirrors Ball.intended_receiver
var is_two := false             # mirrors Ball.is_two
var kickout_team := -1          # mirrors Ball.kickout_team
var last_touch_team := -1
var is_goal_attempt := false
var from_set_piece := false  # mirrors Ball.from_set_piece
var wind := Vector2.ZERO
var curl := Vector2.ZERO     # mirrors Ball.curl


func drift() -> Vector2:
	return wind + curl
