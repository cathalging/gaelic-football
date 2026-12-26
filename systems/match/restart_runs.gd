class_name RestartRuns
extends RefCounted
## RestartRuns — the runs made for one kickout or free, from the moment it is given until
## somebody gathers the ball. Shared by the played match and MatchRunner.
##
## The runs themselves are data (RestartRun). A team with none of its own in TacticsData makes
## the standard ones below. Runs repeat, so a person can take their time over the kick. The
## other team's markers follow the runners, a step behind.

const REST        := 1.4     # seconds between one player's runs
const RUN_ON      := 2.0     # seconds the runs go on after the kick, if nobody has gathered it
const GOAL_DEPTH  := 280.0   # no run goes nearer the end line than this: leave the goal clear
const PITCH_INSET := 45.0    # …or nearer the sideline than this
const SHOT_RANGE  := 200.0   # this near the goal it is a shot, so nobody runs
const BURST_MIN_DISTANCE := 60.0   # dash only with this far left to run
const _SQUAD := 15

## The team taking the kick, and where the ball is.
var team := -1
var spot := Vector2.ZERO

var _runs: Array[RestartRun] = []   # by jersey - 1; null for a player with no run
var _attack_x := 1.0                # which way the team attacks along x
var _open_y := 1.0                  # which way along y has more room
var _clock := 0.0
var _kicked_for := 0.0


## Short to either corner, a half back checking back, and midfield moving for the long one.
static func standard_kickout() -> Array[RestartRun]:
	return [
		RestartRun.make(2,  Vector2(200, -200), Vector2(130, -330), 0.2),
		RestartRun.make(3,  Vector2(220, 0),    Vector2(150, 110),  1.9),
		RestartRun.make(4,  Vector2(200, 200),  Vector2(130, 330),  1.3),
		RestartRun.make(5,  Vector2(450, -260), Vector2(300, -390), 0.8),
		RestartRun.make(6,  Vector2(460, 0),    Vector2(320, 60),   1.6),
		RestartRun.make(7,  Vector2(450, 260),  Vector2(340, 400),  0.4),
		RestartRun.make(8,  Vector2(700, -120), Vector2(530, -220), 0.6),
		RestartRun.make(9,  Vector2(700, 140),  Vector2(860, 260),  1.0),
		RestartRun.make(11, Vector2(1000, 0),   Vector2(780, 30),   0.5),
	]


## A short option on each side, one out wide, one coming to the ball and one going long.
static func standard_free() -> Array[RestartRun]:
	return [
		RestartRun.make(0, Vector2(70, 230),   Vector2(30, 115),   0.2),
		RestartRun.make(0, Vector2(-40, -210), Vector2(-30, -120), 0.9),
		RestartRun.make(0, Vector2(170, 180),  Vector2(230, 330),  0.5),
		RestartRun.make(0, Vector2(430, 20),   Vector2(290, 50),   0.3),
		RestartRun.make(0, Vector2(320, 200),  Vector2(480, 220),  1.2),
	]


## Set up the runs for a restart at `ball_spot`. `positions` holds the team's players in jersey
## order; `busy` lists the jerseys that can't run (the taker, anyone a person controls).
static func begin(is_kickout: bool, tactics: TacticsData, taking_team: int, ball_spot: Vector2,
		positions: Array[Vector2], busy: Array[int]) -> RestartRuns:
	var out := RestartRuns.new()
	out.team = taking_team
	out.spot = ball_spot
	out._attack_x = signf(Referee.attack_goal_x(taking_team))
	out._open_y = -1.0 if ball_spot.y > 0.0 else 1.0
	out._runs.resize(_SQUAD)
	if ball_spot.distance_to(Vector2(Referee.attack_goal_x(taking_team), 0.0)) < SHOT_RANGE:
		return out
	var plan := tactics.kickout_runs if is_kickout else tactics.free_runs
	if plan.is_empty():
		plan = standard_kickout() if is_kickout else standard_free()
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
	if not in_hand:
		_kicked_for += delta
	return _kicked_for < RUN_ON


func has_run(player_team: int, jersey: int) -> bool:
	return player_team == team and _runs[jersey - 1] != null


## The jersey of the runner that `jersey` of the other team should follow, or 0 for none.
func man_to_follow(player_team: int, jersey: int) -> int:
	var man := opposite(jersey)
	return man if player_team != team and man > 1 and _runs[man - 1] != null else 0


## Where the runner should be heading now.
func target(jersey: int) -> Vector2:
	var run := _runs[jersey - 1]
	return _place(run.run_to if is_running(jersey) else run.wait_at)


## True while the player is showing for the ball rather than waiting to go.
func is_running(jersey: int) -> bool:
	var run := _runs[jersey - 1]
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


## The opponent who lines out against `jersey`: the same pairs as the man-marking, both ways.
static func opposite(jersey: int) -> int:
	if jersey >= 13:
		return jersey - 11
	if jersey >= 10:
		return jersey - 5
	if jersey >= 8 or jersey <= 1:
		return jersey
	return jersey + 5 if jersey >= 5 else jersey + 11


## A place in a RestartRun's terms as a spot on the pitch, kept in play and out of the goalmouth.
func _place(offset: Vector2) -> Vector2:
	var progress := spot.x * _attack_x + offset.x
	return Vector2(
		clampf(progress, PITCH_INSET - PitchGeometry.HALF_LENGTH,
				PitchGeometry.HALF_LENGTH - GOAL_DEPTH) * _attack_x,
		clampf(spot.y + offset.y * _open_y, PITCH_INSET - PitchGeometry.HALF_WIDTH,
				PitchGeometry.HALF_WIDTH - PITCH_INSET))


## Index of the nearest outfielder with no run yet, or -1.
func _nearest_free(place: Vector2, positions: Array[Vector2], busy: Array[int]) -> int:
	var best := -1
	for i in range(1, positions.size()):
		if _runs[i] != null or i + 1 in busy:
			continue
		if best == -1 or positions[i].distance_squared_to(place) < positions[best].distance_squared_to(place):
			best = i
	return best
