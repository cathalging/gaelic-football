class_name LinkPlay
extends RefCounted
## LinkPlay — two players working together: a one-two, where whoever gave a hand pass runs on and
## gets it straight back, and a called run, where whoever has the ball sends a team-mate into space
## for a long one. Used by people, the AI and MatchRunner alike.
##
## Each player has one of these for the run they are on. The rest is pure geometry: where to run,
## and whether the ball is on. How often a team does either is TacticsData.link_play.

enum Kind { NONE, ONE_TWO, CALLED }

# One-twos.
const RETURN_TIME  := 1.7    # seconds a passer runs on for the return
const ASKED_TIME   := 2.4    # …and when a person asked for it, before they get the receiver instead
const RETURN_DELAY := 0.12   # seconds the receiver has it before giving it back
const RETURN_GAIN  := 40.0   # px nearer goal than the receiver the passer has to be
const RETURN_ROOM  := 64.0   # px clear of opponents an AI passer has to be
const ASKED_ROOM   := 24.0   # …and a person, who asked for it and can look after themselves
const LEAVE_BEHIND := 95.0   # an AI only runs on with an opponent this near to leave behind
const HOLD_UP      := 0.4    # share of their speed a receiver goes at while a person runs on
const RUN_PAST     := 115.0  # px beyond the receiver the passer runs to …
const RUN_WIDE     := 55.0   # … and to one side
const NO_ROOM      := 170.0  # nobody runs on past a receiver this near the goal

# Called runs.
const CALLED_TIME := 3.4     # seconds a runner sent by a person keeps going, or waits where they got to
const AI_CALLED_TIME := 1.8  # …and by an AI. Any longer and they bring their marker into the goalmouth to stay
const CALL_WAIT   := 45.0    # seconds between an AI team's calls: they cost it points in simulated matches
const CALL_AFTER  := 0.5     # seconds an AI has the ball before looking up
const CALL_SPACE  := 75.0    # …with nobody this near …
const CALL_BEFORE := 220.0   # … but somebody this near and on their way
const RUN_LENGTH  := 230.0   # px of a called run
const WAYS: Array[float] = [0.0, -0.45, 0.45, -0.9, 0.9]   # radians off the way to goal it can go
const STRAIGHTEST := 45.0    # px of space that running straight at goal is worth, at most
const SPACE_COUNTS := 200.0  # space beyond this makes no difference
const STOP_SHORT  := 150.0   # px from the end line that a run ends
const MARGIN      := 60.0    # …and from a sideline
const LEAST_RUN   := 110.0   # px; anyone with less room than this ahead isn't sent
const BALL_ROOM   := 130.0   # px clear of opponents the ball has to come down for an AI to kick it
const WORTH_IT    := 460.0   # px from goal: an AI only sends somebody who would end up nearer than this
const CLOSING_IN  := 140.0   # an AI runs on with it until an opponent is this near, then kicks
const CALL_FROM   := 480.0   # px from goal; any nearer and an AI on the ball does better to run on
const HEAD_START  := 0.25    # seconds of the run before an AI kicks
const DROPS_FROM  := 0.7     # share of a kick after which it is low enough to cut out
const AIM_WITHIN  := 0.35    # cosine of the widest angle between a person's aim and who they send

const _INSIDE := Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH) - Vector2(30.0, 30.0)

var kind := Kind.NONE
## Seconds left of the run.
var left := 0.0
## Jersey of the team-mate it is with: the receiver who may give it back, or who called for the run.
var mate := 0
## A person asked for the one-two, so the receiver does nothing else but give it back.
var is_asked := false
## Where a called run goes.
var spot := Vector2.ZERO
var _age := 0.0


## Run on for the return from the team-mate wearing `receiver`.
func start_one_two(receiver: int, asked: bool) -> void:
	kind = Kind.ONE_TWO
	left = ASKED_TIME if asked else RETURN_TIME
	mate = receiver
	is_asked = asked
	_age = 0.0


## Run to `where` for up to `seconds`, for the ball from the team-mate wearing `caller`.
func start_called(caller: int, where: Vector2, seconds: float) -> void:
	kind = Kind.CALLED
	left = seconds
	mate = caller
	is_asked = false
	spot = where
	_age = 0.0


func stop() -> void:
	kind = Kind.NONE
	left = 0.0
	is_asked = false


func tick(delta: float) -> void:
	if kind == Kind.NONE:
		return
	_age += delta
	left -= delta
	if left <= 0.0:
		stop()


func is_on() -> bool:
	return kind != Kind.NONE


func is_one_two_with(jersey: int) -> bool:
	return kind == Kind.ONE_TWO and mate == jersey


## Sent on a run by the team-mate wearing `jersey`, and by now on their way.
func is_called_by(jersey: int) -> bool:
	return kind == Kind.CALLED and mate == jersey and _age >= HEAD_START


# ── One-twos ──────────────────────────────────────────────────────────────────

## Whether an AI at `pos` runs on after a hand pass to somebody at `receiver`: only to leave an
## opponent behind, and with room to run into.
static func runs_on(pos: Vector2, receiver: Vector2, goal: Vector2, attack_dir: Vector2,
		enemy_positions: Array) -> bool:
	return receiver.distance_to(goal) > NO_ROOM and (receiver - pos).dot(attack_dir) > -RETURN_GAIN \
			and AIBrain.nearest_distance(pos, enemy_positions) < LEAVE_BEHIND


## Where a passer at `pos` runs for the return: past the receiver, on the side they are on.
static func return_run(pos: Vector2, receiver: Vector2, goal: Vector2) -> Vector2:
	var on := receiver.direction_to(goal)
	var across := on.orthogonal()
	var side := 1.0 if (pos - receiver).dot(across) >= 0.0 else -1.0
	return (receiver + on * RUN_PAST + across * side * RUN_WIDE).clamp(-_INSIDE, _INSIDE)


## Whether a receiver at `from` can give it back to be met at `to`: by hand, or for a person who
## has gone on out of reach, with a kick over whoever is in the way.
static func is_return_on(from: Vector2, to: Vector2, goal: Vector2, enemy_positions: Array, asked: bool) -> bool:
	var is_kick := from.distance_to(to) > AIPlayer.HAND_PASS_RANGE
	var room := AIBrain.nearest_distance(to, enemy_positions)
	if not asked and room < AIBrain.nearest_distance(from, enemy_positions):
		return false   # the receiver is better off keeping it
	return not (is_kick and not asked) and from.distance_to(to) <= BallPhysics.kick_pass_distance(KickPower.RISKY_FROM) \
			and from.distance_to(goal) - to.distance_to(goal) >= RETURN_GAIN \
			and room >= (ASKED_ROOM if asked else RETURN_ROOM) \
			and not AIBrain.pass_lane_blocked(from.lerp(to, DROPS_FROM) if is_kick else from, to, enemy_positions) \
			and not PassCut.is_risky(from, to, enemy_positions, PassCut.EXPECTED_READ)


# ── Called runs ───────────────────────────────────────────────────────────────

## Where somebody at `pos` would run if they were sent: the way forward with the most space at the
## end of it. Vector2.INF if they have no room to run.
static func run_into_space(pos: Vector2, goal: Vector2, attack_dir: Vector2, enemy_positions: Array) -> Vector2:
	var best := Vector2.INF
	var best_score := -INF
	for turn in WAYS:
		var to := pos + pos.direction_to(goal).rotated(turn) * RUN_LENGTH
		to.x = attack_dir.x * minf(to.x * attack_dir.x, goal.x * attack_dir.x - STOP_SHORT)
		to.y = clampf(to.y, -PitchGeometry.HALF_WIDTH + MARGIN, PitchGeometry.HALF_WIDTH - MARGIN)
		if pos.distance_to(to) < LEAST_RUN or (to - pos).dot(attack_dir) < LEAST_RUN * 0.5:
			continue
		var score := minf(AIBrain.nearest_distance(to, enemy_positions), SPACE_COUNTS) \
				+ cos(turn) * STRAIGHTEST
		if score > best_score:
			best_score = score
			best = to
	return best


## How good it is for somebody at `from` to send a team-mate at `pos` to `to`. -INF if the ball
## couldn't reach them. `aim` is the way a person is aiming, or zero for an AI, which takes whoever
## has the most space.
static func call_score(from: Vector2, pos: Vector2, to: Vector2, goal: Vector2, enemy_positions: Array,
		aim: Vector2) -> float:
	if not to.is_finite() or from.distance_to(to) > BallPhysics.kick_pass_distance(KickPower.WILD_FROM):
		return -INF
	if aim != Vector2.ZERO:
		var along := aim.normalized().dot(from.direction_to(pos))
		return -INF if along < AIM_WITHIN else along * 1000.0 - from.distance_to(pos) * 0.3
	var gain := from.distance_to(goal) - to.distance_to(goal)
	if from.distance_to(to) <= AIPlayer.HAND_PASS_RANGE or gain < LEAST_RUN or to.distance_to(goal) > WORTH_IT:
		return -INF
	return minf(AIBrain.nearest_distance(to, enemy_positions), SPACE_COUNTS) + gain * 0.25


## Where a runner at `pos`, on their way to `to` at `speed`, meets a ball kicked from `from`
## after `charging` more seconds.
static func meeting_point(from: Vector2, pos: Vector2, to: Vector2, speed: float, charging := 0.0) -> Vector2:
	return pos.move_toward(to, speed * (charging + BallPhysics.pass_time(from.distance_to(pos.lerp(to, 0.5)))))


## Seconds an AI takes to charge a kick from `from` to `to`.
static func charge_time(from: Vector2, to: Vector2) -> float:
	return KickPower.charge_time(BallPhysics.kick_pass_power_for_distance(from.distance_to(to)))


## Whether an AI at `from` kicks to a runner it would come down to at `to`. It goes over heads
## until it drops.
static func is_ball_on(from: Vector2, to: Vector2, enemy_positions: Array) -> bool:
	return from.distance_to(to) <= BallPhysics.kick_pass_distance(KickPower.WILD_FROM) \
			and AIBrain.nearest_distance(to, enemy_positions) >= BALL_ROOM \
			and not AIBrain.pass_lane_blocked(from.lerp(to, DROPS_FROM), to, enemy_positions)


## Whether an AI with opponents `room` away looks up for somebody to send.
static func is_time_to_call(room: float) -> bool:
	return room > CALL_SPACE and room < CALL_BEFORE


## Seconds until a team playing `tactics` may call for another run.
static func wait_after_call(tactics: TacticsData) -> float:
	return CALL_WAIT * (1.5 - tactics.directness) / maxf(tactics.link_play, 0.01)
