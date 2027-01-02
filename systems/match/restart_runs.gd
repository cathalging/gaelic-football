class_name RestartRuns
extends RefCounted
## RestartRuns — the runs made for one kickout or free, from the moment it is given until
## somebody gathers the ball. Shared by the played match and MatchRunner.
##
## The runs themselves are data (RestartRun). A team with none of its own in TacticsData makes
## the standard ones below, which for a free depend on where it is (Where). The other team's
## markers follow the runners, a step behind.
##
## For the computer the runs repeat until it kicks. For a person they are held: everybody takes up
## their place and waits for call_runs(), or call_run() for one of them, and only the short options show for the ball by themselves.

## Where a free is, which decides what is worth running for.
enum Where {
	DEEP,      # near their own goal: a way out
	MIDDLE,    # too far out to shoot: options short, wide and in behind
	IN_RANGE,  # in front of the posts: runs in for a ball dropped short
	CORNER,    # too tight an angle to shoot: across to the far side, or back out for a shot
}

const REST        := 1.4     # seconds between one player's runs
const RUN_ON      := 2.0     # seconds the runs go on after the kick, if nobody has gathered it
const GOAL_DEPTH  := 280.0   # no run goes nearer the end line than this: leave the goal clear
const CLOSE_DEPTH := 130.0   # …but for the standard runs at a free, this: clear of the small square, or it is a square ball
const PITCH_INSET := 45.0    # …or nearer the sideline than this
const SHOT_RANGE  := 200.0   # this near the goal it is a shot, so nobody runs
const BURST_MIN_DISTANCE := 60.0   # dash only with this far left to run
const SHORT_RANGE := 150.0   # a run that ends this near the ball is a short option, which needs no call
const CALLED_STAGGER := 0.35   # called runs start closer together than ones that repeat, by this much
const SET_OFF := 0.05          # seconds into a run that make sure of it
const PICK_NEAR := 110.0         # px from the crosshair to a player, or to where they will run, that picks them
const PICK_WITHIN := 0.3       # radians off the aim that still point at somebody
const DEEP_FROM  := 1.15     # a free is DEEP this far from the end line being attacked, in halves of the pitch
const RANGE_PAST_ARC := 80.0   # and IN_RANGE up to this far outside the arc
const TIGHT_ANGLE := 0.95    # and in a CORNER when it is this much farther out to the side than from the end line
const _SQUAD := 15

## The team taking the kick, and where the ball is.
var team := -1
var spot := Vector2.ZERO

var _is_kickout := false
var _runs: Array[RestartRun] = []   # by jersey - 1; null for a player with no run
var _attack_x := 1.0                # which way the team attacks along x
var _open_y := 1.0                  # which way along y has more room
var _clock := 0.0
var _kicked_for := 0.0
var _depth := GOAL_DEPTH
var _is_held := false        # waiting for somebody to call the runs
var _called_for: Array[float] = []   # by jersey - 1: seconds since they set off, or INF if nobody has sent them


## Out to either corner, a half back checking back, and midfield moving for the long one. Every run
## ends outside the arc, where the ball can be played.
static func standard_kickout() -> Array[RestartRun]:
	return [
		RestartRun.make(2,  Vector2(230, -330), Vector2(90, -490),  0.2),
		RestartRun.make(3,  Vector2(400, 0),    Vector2(310, 130),  1.9),
		RestartRun.make(4,  Vector2(230, 330),  Vector2(90, 490),   1.3),
		RestartRun.make(5,  Vector2(430, -240), Vector2(280, -380), 0.8),
		RestartRun.make(6,  Vector2(480, 0),    Vector2(320, -60),  1.6),
		RestartRun.make(7,  Vector2(430, 240),  Vector2(290, 390),  0.4),
		RestartRun.make(8,  Vector2(600, -120), Vector2(450, -220), 0.6),
		RestartRun.make(9,  Vector2(560, 140),  Vector2(700, 260),  1.0),
		RestartRun.make(11, Vector2(820, 0),    Vector2(600, 30),   0.5),
	]


## A short option on each side, one out wide, one coming to the ball and one going long.
## This is for a free in the middle of the pitch.
static func standard_free() -> Array[RestartRun]:
	return [
		RestartRun.make(0, Vector2(70, 230),   Vector2(30, 115),   0.2),
		RestartRun.make(0, Vector2(-40, -210), Vector2(-30, -120), 0.9),
		RestartRun.make(0, Vector2(170, 180),  Vector2(230, 330),  0.5),
		RestartRun.make(0, Vector2(430, 20),   Vector2(290, 50),   0.3),
		RestartRun.make(0, Vector2(320, 200),  Vector2(480, 220),  1.2),
	]


## Out of defence: short to either side, one up the line, one coming to the ball and one gone long.
static func _deep_free() -> Array[RestartRun]:
	return [
		RestartRun.make(0, Vector2(50, 220),   Vector2(20, 115),   0.2),
		RestartRun.make(0, Vector2(-30, -210), Vector2(-20, -120), 0.9),
		RestartRun.make(0, Vector2(170, 260),  Vector2(330, 420),  0.4),
		RestartRun.make(0, Vector2(460, 0),    Vector2(270, 70),   0.2),
		RestartRun.make(0, Vector2(480, 220),  Vector2(690, 300),  1.0),
	]


## In front of the posts: one short, one round the back for a shot from the arc, and three in at goal.
static func _free_in_range(at: Vector2) -> Array[RestartRun]:
	return [
		RestartRun.make(0, Vector2(-60, 200), Vector2(-20, 85), 0.2),
		RestartRun.make(0, Vector2(-60, -190), _from_goal(at, 560, -absf(at.y) * 0.5), 0.6),
		RestartRun.make(0, _from_goal(at, 330, 230),  _from_goal(at, 150, 110), 0.2),
		RestartRun.make(0, _from_goal(at, 350, -190), _from_goal(at, 160, -100), 0.8),
		RestartRun.make(0, _from_goal(at, 430, 60),   _from_goal(at, 240, 10),  1.3),
	]


## Out near a corner: one short, one coming out to the arc for a shot, and three across the goal.
static func _free_in_corner(at: Vector2) -> Array[RestartRun]:
	return [
		RestartRun.make(0, Vector2(-180, 80), Vector2(-75, 40), 0.2),
		RestartRun.make(0, _from_goal(at, 390, -110), _from_goal(at, 540, -150), 0.5),
		RestartRun.make(0, _from_goal(at, 340, 260), _from_goal(at, 150, 130), 0.2),
		RestartRun.make(0, _from_goal(at, 360, -30), _from_goal(at, 160, -60), 0.8),
		RestartRun.make(0, _from_goal(at, 460, 150), _from_goal(at, 260, 40),  1.3),
	]


## A place `out` from the end line being attacked and `across` from the middle, towards the side with more
## room, in a RestartRun's terms. `at` is the ball, as (how far up the pitch it is, y).
static func _from_goal(at: Vector2, out: float, across: float) -> Vector2:
	return Vector2(PitchGeometry.HALF_LENGTH - out - at.x, across + absf(at.y))


static func where_is(taking_team: int, ball_spot: Vector2) -> Where:
	var goal := Vector2(Referee.attack_goal_x(taking_team), 0.0)
	var out := absf(goal.x - ball_spot.x)
	if out > PitchGeometry.HALF_LENGTH * DEEP_FROM:
		return Where.DEEP
	if ball_spot.distance_to(goal) > Referee.ARC_RADIUS + RANGE_PAST_ARC:
		return Where.MIDDLE
	return Where.CORNER if absf(ball_spot.y) > out * TIGHT_ANGLE else Where.IN_RANGE


## The standard runs for a free at `ball_spot`.
static func _free_at(taking_team: int, ball_spot: Vector2) -> Array[RestartRun]:
	var at := Vector2(ball_spot.x * signf(Referee.attack_goal_x(taking_team)), ball_spot.y)
	match where_is(taking_team, ball_spot):
		Where.DEEP: return _deep_free()
		Where.IN_RANGE: return _free_in_range(at)
		Where.CORNER: return _free_in_corner(at)
	return standard_free()


## Set up the runs for a restart at `ball_spot`. `positions` holds the team's players in jersey
## order; `busy` lists the jerseys that can't run (the taker, anyone a person controls).
## With `is_held` they wait for call_runs().
static func begin(is_kickout: bool, tactics: TacticsData, taking_team: int, ball_spot: Vector2,
		positions: Array[Vector2], busy: Array[int], is_held := false) -> RestartRuns:
	var out := RestartRuns.new()
	out.team = taking_team
	out.spot = ball_spot
	out._is_kickout = is_kickout
	out._is_held = is_held
	out._attack_x = signf(Referee.attack_goal_x(taking_team))
	out._open_y = -1.0 if ball_spot.y > 0.0 else 1.0
	out._runs.resize(_SQUAD)
	out._called_for.resize(_SQUAD)
	out._called_for.fill(INF)
	if ball_spot.distance_to(Vector2(Referee.attack_goal_x(taking_team), 0.0)) < SHOT_RANGE:
		return out
	var plan := tactics.kickout_runs if is_kickout else tactics.free_runs
	if plan.is_empty():
		plan = standard_kickout() if is_kickout else _free_at(taking_team, ball_spot)
		if not is_kickout:
			out._depth = CLOSE_DEPTH
	# Named players first, so that nobody else's run takes them.
	for run in plan:
		if run.jersey > 1 and run.jersey <= _SQUAD and run.jersey not in busy:
			out._runs[run.jersey - 1] = run
	for run in plan:
		if run.jersey == 0:
			var nearest := out._nearest_free(out._place(run.wait_at), positions, busy)
			if nearest != -1:
				out._runs[nearest] = run
	return out


## Move on by `delta`. `in_hand` is true until the kick is taken. Returns false once the runs
## are over.
func advance(delta: float, in_hand: bool) -> bool:
	_clock += delta
	for i in _SQUAD:
		if in_hand or _called_for[i] < SET_OFF:   # nobody turns back once it is kicked
			_called_for[i] += delta
	if not in_hand:
		_kicked_for += delta
	return _kicked_for < RUN_ON


## Send everybody who is waiting, all but together. Returns false if there is nobody to send.
func call_runs() -> bool:
	var is_on := false
	for jersey in range(1, _SQUAD + 1):
		if is_waiting(jersey):
			_called_for[jersey - 1] = -_runs[jersey - 1].start * CALLED_STAGGER
			is_on = true
	return is_on


## Send only the player in `jersey`, at once. Returns false if they aren't waiting.
func call_run(jersey: int) -> bool:
	if not is_waiting(jersey):
		return false
	_called_for[jersey - 1] = 0.0
	return true


func can_call() -> bool:
	return range(1, _SQUAD + 1).any(is_waiting)


## True for a player who is waiting to be sent, or on their way back to wait again.
func is_waiting(jersey: int) -> bool:
	var run := _runs[jersey - 1]
	return _is_held and _kicked_for == 0.0 and run != null and not _is_short(run) \
			and (_called_for[jersey - 1] == INF or _called_for[jersey - 1] >= run.stay)


## Jersey of the player waiting whom somebody at the ball is pointing at with `aim`, or 0. `positions` are
## the team's, in jersey order. Somebody near `crosshair`, or who would run to near it, comes first.
func aimed_at(aim: Vector2, positions: Array[Vector2], crosshair := Vector2.INF) -> int:
	var best := 0
	var closest := PICK_NEAR
	for jersey in range(1, _SQUAD + 1) if crosshair.is_finite() else []:
		if is_waiting(jersey):
			var gap := minf(positions[jersey - 1].distance_to(crosshair), end_of(jersey).distance_to(crosshair))
			if gap < closest:
				closest = gap
				best = jersey
	if best != 0:
		return best
	var nearest := PICK_WITHIN
	for jersey in range(1, _SQUAD + 1):
		var off := absf(aim.angle_to(positions[jersey - 1] - spot))
		if off < nearest and is_waiting(jersey):
			nearest = off
			best = jersey
	return best


## Where a player who is waiting will run to.
func end_of(jersey: int) -> Vector2:
	return _place(_runs[jersey - 1].run_to)


## True for somebody running because a person called for it.
func is_called(player_team: int, jersey: int) -> bool:
	return _is_held and player_team == team and _runs[jersey - 1] != null \
			and not _is_short(_runs[jersey - 1]) and is_running(jersey)


## Nobody calls them any more, so they come and go by themselves.
func stop_holding() -> void:
	_is_held = false


func _is_short(run: RestartRun) -> bool:
	return not _is_kickout and run.run_to.length() <= SHORT_RANGE


## True for a player with a run to make. Once a ball that was held is kicked, whoever wasn't running plays on as usual.
func has_run(player_team: int, jersey: int) -> bool:
	return player_team == team and _runs[jersey - 1] != null \
			and (not _is_held or _kicked_for == 0.0 or is_running(jersey))


## True if a player of the other team should follow `opponent`, whom they line out against.
func should_follow(player_team: int, opponent: int) -> bool:
	return opponent > 1 and player_team != team and has_run(team, opponent)


## Where the runner should be heading now.
func target(jersey: int) -> Vector2:
	var run := _runs[jersey - 1]
	return _place(run.run_to if is_running(jersey) else run.wait_at)


## True while the player is showing for the ball rather than waiting to go.
func is_running(jersey: int) -> bool:
	var run := _runs[jersey - 1]
	if _is_held and not _is_short(run):
		return _called_for[jersey - 1] >= 0.0 and _called_for[jersey - 1] < run.stay
	var since := _clock - run.start
	return since >= 0.0 and fmod(since, run.stay + REST) < run.stay


## True if a runner at `pos` should dash, to lose their marker.
func should_burst(jersey: int, pos: Vector2) -> bool:
	return is_running(jersey) and pos.distance_to(target(jersey)) > BURST_MIN_DISTANCE


## Where a pass from the ball should meet a runner who is at `pos` and runs at `speed`.
func meeting_point(jersey: int, pos: Vector2, speed: float) -> Vector2:
	var heading_for := target(jersey)
	var meet := pos
	for i in 3:   # the flight time depends on the distance and the other way round
		meet = pos.move_toward(heading_for, speed * BallPhysics.pass_time(spot.distance_to(meet)))
	return meet


## A place in a RestartRun's terms as a spot on the pitch, kept in play and out of the goalmouth,
## and for a kickout, where the ball can be played.
func _place(offset: Vector2) -> Vector2:
	var progress := spot.x * _attack_x + offset.x
	var place := Vector2(
		clampf(progress, PITCH_INSET - PitchGeometry.HALF_LENGTH,
				PitchGeometry.HALF_LENGTH - _depth) * _attack_x,
		clampf(spot.y + offset.y * _open_y, PITCH_INSET - PitchGeometry.HALF_WIDTH,
				PitchGeometry.HALF_WIDTH - PITCH_INSET))
	return KickoutRules.outside(team, place) if _is_kickout else place


## Index of the nearest outfielder with no run yet, or -1.
func _nearest_free(place: Vector2, positions: Array[Vector2], busy: Array[int]) -> int:
	var best := -1
	for i in range(1, positions.size()):
		if _runs[i] != null or i + 1 in busy:
			continue
		if best == -1 or positions[i].distance_squared_to(place) < positions[best].distance_squared_to(place):
			best = i
	return best
