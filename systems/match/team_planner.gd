class_name TeamPlanner
extends RefCounted
## TeamPlanner — pure, shared phase and movement targets for a side. Individual
## players still steer and avoid bodies themselves; this class supplies the reason
## for several of them to move together after a turnover instead of orbiting their
## formation homes independently. It is used by both the played match and MatchRunner.

enum Phase { SETTLED_ATTACK, COUNTER_ATTACK, SETTLED_DEFENCE, RECOVERY }

# Attacking shape. Forwards wait outside these distances from the goal line and only
# cross them on a timed run. Their markers stand goalside of them, so this is what
# keeps the space in front of goal open.
const INSIDE_HOLD_DEPTH := 280.0   # px from the goal line the full-forward line waits at
const HALF_HOLD_DEPTH   := 440.0   # …and the half-forward line
const FORWARD_SPREAD    := 1.4     # how much wider than the formation the wide forwards hold
const CENTRE_CLEAR      := 90.0    # px a centre forward stands off the ball-to-goal channel
const CENTRE_FORWARD    := 45.0    # a forward placed this near the middle of the pitch is a centre forward
const PITCH_INSET       := 70.0    # keep forwards' targets this far inside the lines

# Run timing. Forwards take turns (PlayerBrief.run_slot).
const RUN_TIME   := 1.7    # seconds a forward commits to a run before coming back out
const RUN_WINDOW := 4.8    # `runner_count` runs start in each window this long
const BURST_MIN_DISTANCE := 90.0   # only burst with at least this far left to run
const MAX_RUN_PASS := 540.0   # no run in behind that the ball could not realistically reach
const SHOW_DISTANCE := 150.0  # px a forward comes toward the ball when showing for it
const SHOW_MIN_GAP  := 130.0  # …but never closer to it than this


## A team attacks quickly for a short window after it wins a live ball. The side
## which lost it uses the same window to recover centrally before settling into marks.
static func phase_for(team: int, possession_team: int, possession_age: float,
		counter_window: float) -> Phase:
	if possession_team == team:
		return Phase.COUNTER_ATTACK if possession_age < counter_window else Phase.SETTLED_ATTACK
	if possession_team != -1:
		return Phase.RECOVERY if possession_age < counter_window else Phase.SETTLED_DEFENCE
	return Phase.SETTLED_DEFENCE


## Counterattack destination. High outlets stretch the last line; line-breakers
## (the remaining mids/forwards) run beyond or diagonally off the ball carrier.
static func counter_target(pos: Vector2, carrier_pos: Vector2,
		goal_centre: Vector2, attack_dir: Vector2, brief: PlayerBrief, width: float) -> Vector2:
	if brief.is_rest_defender():
		return brief.home
	if brief.is_inside_forward():
		return hold_position(carrier_pos, goal_centre, attack_dir, brief, width, 110.0)
	# Each runner breaks down their own lane, with the lines staggered: half-forwards
	# lead, midfield follows, half-backs arrive level with the ball as a safe option.
	var ahead := 0.0
	if brief.is_forward():
		ahead = 210.0
	elif brief.line == Formation.Line.MIDFIELD:
		ahead = 110.0
	var run := Vector2(carrier_pos.x + attack_dir.x * ahead,
			brief.home.y * width + carrier_pos.y * 0.25)
	# Stop at the half-forward line; going beyond it is a job for a timed run.
	run.x = attack_dir.x * minf(run.x * attack_dir.x, goal_centre.x * attack_dir.x - HALF_HOLD_DEPTH)
	# Do not ask a runner already near goal to run through the end line.
	if run.distance_to(goal_centre) < 150.0:
		run = run.lerp(pos, 0.35)
	return _inside_pitch(run)


## Where a forward waits in a settled attack: spread wide, on two separate
## lines, and outside the scoring area. `push` is how far beyond the formation slot the
## line advances (TacticsData.support_distance) before the hold depth stops it.
static func hold_position(ball_pos: Vector2, goal_centre: Vector2,
		attack_dir: Vector2, brief: PlayerBrief, width: float, push: float) -> Vector2:
	var inside := brief.is_inside_forward()
	var slide := 0.25 if inside else 0.40
	var depth := INSIDE_HOLD_DEPTH if inside else HALF_HOLD_DEPTH
	# Work in "progress toward the goal we attack" so both teams share the same maths.
	var home := brief.attack_home
	var progress := home.x * attack_dir.x + ball_pos.x * attack_dir.x * slide + push
	progress = minf(progress, goal_centre.x * attack_dir.x - depth)
	var y := home.y * FORWARD_SPREAD * width + ball_pos.y * 0.15
	if absf(home.y) < CENTRE_FORWARD:
		# The two centre forwards clear the channel between ball and goal, to opposite
		# sides, sliding across smoothly as the ball moves so they never flip-flop.
		var side := 1.0 if inside else -1.0
		y = side * clampf(CENTRE_CLEAR - side * ball_pos.y, -CENTRE_CLEAR, CENTRE_CLEAR)
	return _inside_forward_area(Vector2(progress * attack_dir.x, y))


## Which run a player is on at this moment of the possession: -1 for none, otherwise
## the run's sequence number. A pure function of the possession clock, so every player
## and every peer agrees on whose turn it is without any stored state.
static func run_number(brief: PlayerBrief, possession_age: float, runner_count: int) -> int:
	var slot := brief.run_slot
	if slot == -1 or runner_count <= 0:
		return -1
	var interval := RUN_WINDOW / float(runner_count)
	var since_first := possession_age - float(slot) * interval
	if since_first < 0.0:
		return -1   # their first turn has not come round yet
	var cycle := interval * float(brief.runners)
	var lap := int(since_first / cycle)
	if since_first - float(lap) * cycle >= RUN_TIME:
		return -1   # turn over — come back out and hold width
	# One extra step per lap, so a forward's runs vary instead of repeating.
	return lap * (brief.runners + 1) + slot


## Where a player usually is when their team has the ball at `ball_pos`, or the other team has if
## not `is_attacking`: runs, marking and team-mates in the way aside. To show, not to play by.
static func usual_spot(brief: PlayerBrief, tactics: TacticsData, ball_pos: Vector2,
		attack_dir: Vector2, is_attacking: bool) -> Vector2:
	if not is_attacking:
		return AIBrain.tactical_position(brief.defend_home, ball_pos, 1.0)
	if not brief.is_forward():
		return AIBrain.tactical_position(brief.attack_home, ball_pos, tactics.attacking_width)
	return hold_position(ball_pos, attack_dir * PitchGeometry.HALF_LENGTH, attack_dir, brief,
			tactics.attacking_width, tactics.support_distance)


## Destination for a forward in a settled attack: their timed run when it is their
## turn, otherwise their holding position. `directness` is the share of runs that go in
## behind; the rest come short to show for the ball.
static func attack_target(ball_pos: Vector2, goal_centre: Vector2,
		attack_dir: Vector2, brief: PlayerBrief, possession_age: float,
		tactics: TacticsData) -> Vector2:
	var hold := hold_position(ball_pos, goal_centre, attack_dir, brief,
			tactics.attacking_width, tactics.support_distance)
	var run := run_number(brief, possession_age, tactics.runner_count)
	if run == -1:
		return hold
	var d := brief.run_directness(tactics.directness)
	if floorf(float(run + 1) * d) > floorf(float(run) * d):
		var behind := _run_in_behind(hold, goal_centre, attack_dir, brief)
		if behind.distance_to(ball_pos) <= MAX_RUN_PASS:
			return behind
	return _show_for_ball(hold, ball_pos)


## True when a forward at `pos` should burst: on a run with real ground still to cover.
## The change of pace is what loses a marker who otherwise matches them stride for stride.
static func should_burst(brief: PlayerBrief, possession_age: float, runner_count: int,
		pos: Vector2, target: Vector2) -> bool:
	return run_number(brief, possession_age, runner_count) != -1 \
			and pos.distance_to(target) > BURST_MIN_DISTANCE


## A diagonal in behind the marker. Inside forwards attack the channel beside the
## posts, half-forwards the space the inside line has left in front of them.
static func _run_in_behind(hold: Vector2, goal_centre: Vector2, attack_dir: Vector2,
		brief: PlayerBrief) -> Vector2:
	var inside := brief.is_inside_forward()
	var depth := 150.0 if inside else 250.0
	return Vector2(goal_centre.x - attack_dir.x * depth, hold.y * 0.55)


## Come off the marker toward the ball to offer a short pass.
static func _show_for_ball(hold: Vector2, ball_pos: Vector2) -> Vector2:
	var gap := hold.distance_to(ball_pos)
	return hold.move_toward(ball_pos, clampf(gap - SHOW_MIN_GAP, 0.0, SHOW_DISTANCE))


## Initial recovery targets favour the central corridor and own-goal side of the
## ball. This buys time against a counter without ordering every defender to pile in.
static func recovery_target(home: Vector2, ball_pos: Vector2, own_goal: Vector2) -> Vector2:
	var screen_x := lerpf(home.x, ball_pos.x, 0.28)
	var goal_side := signf(own_goal.x - ball_pos.x)
	screen_x = ball_pos.x + goal_side * absf(screen_x - ball_pos.x)
	return _inside_pitch(Vector2(screen_x, home.y * 0.62 + ball_pos.y * 0.18))


static func _inside_forward_area(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, -PitchGeometry.HALF_LENGTH + PITCH_INSET, PitchGeometry.HALF_LENGTH - PITCH_INSET),
		clampf(pos.y, -PitchGeometry.HALF_WIDTH + PITCH_INSET, PitchGeometry.HALF_WIDTH - PITCH_INSET))


static func _inside_pitch(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, -PitchGeometry.HALF_LENGTH + 45.0, PitchGeometry.HALF_LENGTH - 45.0),
		clampf(pos.y, -PitchGeometry.HALF_WIDTH + 45.0, PitchGeometry.HALF_WIDTH - 45.0))
