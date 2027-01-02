class_name MatchRunner
extends RefCounted
## MatchRunner — the headless tick-loop that lets MatchEngine.simulate() resolve a
## fixture by running the SAME brain the played match uses. It steps a node-free
## MatchState at a fixed dt, each tick: assigning ball-chasers, running every player's
## AI through AIBrain decisions + the ported movement model, integrating the ball with
## BallPhysics, resolving pickups/passes/shots/tackles, judging plays with Referee
## (scoring / keeper saves / out-of-bounds / fouls) and handling simple restarts, while
## a clock ticks and scoring events are recorded. The result is MatchEngine's canonical
## shape — identical to a played match — so leagues, stats and multiplayer can't tell a
## simulated fixture from a played one.
##
## This is the "one brain for play & sim" goal from CLAUDE.md realised for the sim side:
## the on-ball geometry (AIBrain), the rules (Referee) and the ball flight (BallPhysics)
## are shared verbatim with scenes/match/; only the node plumbing (input, rendering, the
## scene tree) is re-implemented here against plain data. Movement/carry/tackle *tuning*
## is read straight from AIPlayer's constants, so there is one source of truth for it too.
##
## Determinism: every random draw is from the MatchState RNG, seeded from the fixture
## seed — same (home, away, seed) ⇒ identical result, no wall-clock, no global randf().

# ── Loop timing ───────────────────────────────────────────────────────────────────
## Fixed gameplay step. Coarser than the live 60 fps so a full match sims quickly while
## the accel/speed model still settles; the swept scoring/keeper tests cover fast frames.
const FIXED_DT := 1.0 / 30.0
## Game-seconds per real second of ticks — mirrors match_scene.CLOCK_SPEED so the simulated
## clock matches the played one.
const CLOCK_SPEED   := 8.0
## Safety cap so the loop always terminates even if play somehow stalls.
const MAX_TICKS := 400000
## Off-ball players re-pick their target every this many ticks (staggered by jersey), not
## every tick. ~0.13 s of reaction time, and it removes most of the sim's cost.
const THINK_INTERVAL := 4

# ── Mirrored match_scene constants (that file has no class_name to reference) ──────--
const TACKLE_REACH        := 45.0    # px from carrier needed to start a tackle
const AI_SET_PIECE_DELAY  := 1.5     # seconds an AI taker waits before kicking
const AI_SET_PIECE_VARIES := 1.2     # …plus up to this much, at random
const AI_SET_PIECE_LIMIT  := 4.0     # …and the longest it waits for somebody to get free
## px further that keepers reach here. Steps are twice as long as in the played match and nobody is solid, so shooters get
## clearer looks at goal: without it a team scored 2.8 goals a match here and 1.8 there.
const KEEPER_MARGIN       := 6.0
const WIND_MAX            := 36.0    # px/s² lateral push at full strength

enum Play { LIVE, SET_PIECE }

var _st: MatchState
var _recorder: MatchRecorder = null
var _play := Play.LIVE
var _sp_timer := 0.0
var _sp_goes_long := false     # a kickout that will be driven to midfield
var _advanced_mark := AdvancedMark.new()
var _throwing_in := false       # mirrors match_scene._throwing_in
var _sp_is_mark := false        # mirrors match_scene._sp_is_mark
var _sp_goes := false           # a free that will be taken as a solo and go
var _sp_is_45 := false          # mirrors Ball.is_45
var _sp_is_penalty := false
var _is_penalty_shot := false  # the last shot was a penalty …
var _penalty_guess := 0.0      # … and the way the keeper went for it
var _sp_time := 0.0            # seconds since the set piece was given
var _sp_taker: SimPlayer = null

# Swept-score tracking (the ball path between ticks) and the once-per-shot save guard.
var _save_rolled := false
var _high_ball: HighBall = null   # the contest for the ball in the air, or null
var _flight_judged := false       # whether this flight has been looked at for one
var _match_over := false
var _ending := MatchEnding.Rule.DRAW
var _penalties: Array[int] = []
var _restart_runs: RestartRuns = null   # the runs for the current kickout or free
var _kickout_team := -1        # team whose kickout is still uncaught, or -1 (see _check_mark)

var _ticks := 0
## Players within AIPlayer.AVOID_RADIUS of each player, indexed like MatchState.players.
## Built by the collision pass and read by the next tick's steering.
var _neighbours: Array = []
## Players in the order they act this tick. Alternated every tick so that neither side
## always moves, or reaches a 50/50 ball, first.
var _acting: Array[SimPlayer] = []
var _acting_forward: Array[SimPlayer] = []
var _acting_reverse: Array[SimPlayer] = []


## Man-markers reference each other, and reference counting cannot free a cycle, so break
## it when the runner goes away — finished or abandoned.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _st != null:
		for p: SimPlayer in _st.everyone[0] + _st.everyone[1]:
			p.mark_target = null

# Which side last held the ball and for how long — times the forwards' runs.
var _possession_team := -1
var _possession_age := 0.0


## Entry point: simulate `home` v `away` with `seed` and return the canonical result.
static func simulate(home: ClubData, away: ClubData, seed: int = 0,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW) -> Dictionary:
	return MatchRunner.new().run(home, away, seed, ending)


## Run a full match to its end and return {home_score, away_score, report}.
func run(home: ClubData, away: ClubData, seed: int = 0,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW) -> Dictionary:
	begin(home, away, seed, ending)
	while not step(MAX_TICKS):
		pass
	return result()


## Set up a match to be advanced with step(). Lets a caller spread a match over several
## frames; the result is identical to run() however the ticks are sliced. `reacting` says which teams
## (home, away) change with the score near the end: the ones the computer runs (see LateGame). Without
## `has_absences` nobody is hurt or shown a card.
func begin(home: ClubData, away: ClubData, seed: int = 0,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW, reacting: Array[bool] = [false, false], has_absences := true) -> void:
	_ending = ending
	_st = MatchState.create(home, away, seed)
	_recorder = MatchRecorder.new()
	for squad in _st.squads:
		squad.reacts = reacting[squad.team]
		squad.draw_luck(seed)
		squad.can_be_hurt = has_absences
		squad.can_be_booked = has_absences
		squad.line_out(_recorder)
		for p in _st.roster(squad.team):
			p.stats = squad.stats[p.jersey - 1]
		if squad.reacts:
			_use_tactics(squad.team)
	_tire()
	_line_up()
	_setup_wind()
	_throw_in()


## Take in who is on the pitch now.
func _line_up() -> void:
	_st.line_up()
	_neighbours.clear()
	for i in _st.players.size():
		_neighbours.append([])
	_acting_forward.assign(_st.players)
	_acting_reverse.assign(_st.players)
	_acting_reverse.reverse()
	_acting = _acting_forward if _ticks % 2 == 0 else _acting_reverse


## Advance up to `max_ticks` ticks. Returns true once the match is over.
func step(max_ticks: int) -> bool:
	for _i in max_ticks:
		if is_finished():
			break
		_tick(FIXED_DT)
		_ticks += 1
	return is_finished()


## The match as it stands, to look at and not to change.
func state() -> MatchState:
	return _st


## The scores and changes so far.
func events() -> Array[MatchEvent]:
	return _recorder.report.events


## The report so far.
func report_so_far() -> MatchReport:
	return _recorder.up_to_date(_st.home_goals * 3 + _st.home_points, _st.away_goals * 3 + _st.away_points,
			_st.squads)


## The run a forward is on in open play, or -1.
func run_of(p: SimPlayer) -> int:
	if p.is_carrying or not p.brief.is_forward() or _play != Play.LIVE or not _is_team_attacking(p):
		return -1
	return TeamPlanner.run_number(p.brief, _possession_age, _tactics(p).runner_count)


## Change how a team plays from here on.
func change_tactics(team: int, tactics: TacticsData) -> void:
	_st.squads[team].tactics = tactics
	_use_tactics(team)


func _use_tactics(team: int) -> void:
	if team == 0:
		_st.tactics_a = _st.squads[0].tactics_now()
	else:
		_st.tactics_b = _st.squads[1].tactics_now()
	_st.take_up_tactics()


func is_finished() -> bool:
	return _match_over or _ticks >= MAX_TICKS


## Fraction of the match played so far (0..1), for progress displays.
func progress() -> float:
	if is_finished():
		return 1.0
	var last := MatchEnding.FULL_TIME if _st.half <= MatchEnding.FULL_TIME else MatchEnding.LAST_PERIOD
	return (MatchEnding.minutes_before(_st.half) + _st.match_time / 60.0) / MatchEnding.minutes_before(last + 1)


## The canonical result. Complete only once is_finished().
func result() -> Dictionary:
	return _build_result()


## Pick a steady match wind from the seeded RNG (mirrors match_scene._setup_wind).
func _setup_wind() -> void:
	var angle := _st.rng.randf_range(0.0, TAU)
	var strength := _st.rng.randf_range(0.4, 1.0) * WIND_MAX
	_st.ball.wind = Vector2.RIGHT.rotated(angle) * strength


# ── Top-level tick ────────────────────────────────────────────────────────────────

func _tick(dt: float) -> void:
	var before := _recorder.minute
	_recorder.set_clock(_st.half, _st.match_time)
	if _recorder.minute != before:
		_see_injuries()
		_tire()
	_recorder.hold(_team_in_possession(), dt)
	_acting = _acting_forward if _ticks % 2 == 0 else _acting_reverse
	_st.refresh_perception()   # snapshot opponent/teammate positions once for the whole tick
	if _play == Play.SET_PIECE:
		_tick_set_piece(dt)
	else:
		_tick_live(dt)
	_tick_clock(dt)


func _tick_live(dt: float) -> void:
	if _restart_runs != null and (_st.ball.carrier != null or not _restart_runs.advance(dt, false)):
		_restart_runs = null
	_update_possession_age(dt)
	_keep_halves()
	_update_ball_chasers()
	_ai_tackles()
	if _play != Play.LIVE:
		return   # a foul during the tackle pass awarded a set piece — don't also run a live frame
	_update_blocks(dt)
	for p in _acting:
		if not _throwing_in:
			_player_tick(p, dt)
	_resolve_player_collisions()
	var prev := _st.ball.pos
	var prev_h := _st.ball.height
	_integrate_ball(dt)
	if _st.ball.kickout_team != -1 and KickoutRules.is_out(_st.ball.kickout_team, _st.ball.pos):
		_st.ball.kickout_team = -1
	_update_high_ball()
	_throwing_in = _throwing_in and _high_ball != null
	_check_pass_cut(prev)
	_resolve_pickups()
	_check_shot_block(prev)
	_check_keeper_save(prev)
	if _check_scoring(prev, prev_h) or _check_mark():
		return
	_check_out_of_bounds()


# ── Clock ───────────────────────────────────────────────────────────────────────--

func _tick_clock(dt: float) -> void:
	if _play == Play.SET_PIECE:
		return   # the game clock pauses for set pieces, as in the played match
	_st.match_time += dt * CLOCK_SPEED
	if _st.match_time >= MatchEnding.seconds(_st.half):
		_on_half_over()


func _on_half_over() -> void:
	var is_level := _st.home_goals * 3 + _st.home_points == _st.away_goals * 3 + _st.away_points
	var next := MatchEnding.next_period(_st.half, is_level, _ending)
	if next == 0:
		_match_over = true
		if MatchEnding.needs_penalties(is_level, _ending):
			var teams: Array[Array] = [_st.squads[0].players, _st.squads[1].players]
			_penalties = Shootout.between(teams, _st.rng,
					[_st.squads[0].empty_places(), _st.squads[1].empty_places()]).play_out(teams, _st.rng)
		return
	if _st.half == MatchEnding.FULL_TIME:
		for squad in _st.squads:
			squad.start_extra_time()
	_make_changes()
	_reset_to_centre()
	_st.half = next
	_st.match_time = 0.0


# ── Substitutions and tiredness (mirrors match_scene) ─────────────────────────────

## The ball is dead: each team makes its changes.
func _make_changes() -> void:
	var lead := _st.home_goals * 3 + _st.home_points - _st.away_goals * 3 - _st.away_points
	for squad in _st.squads:
		if squad.read_score(lead if squad.team == 0 else -lead, _recorder.minute):
			_use_tactics(squad.team)
	for squad in _st.squads:
		var on := squad.count_on()
		var changed := squad.make_changes(_recorder)
		for move in squad.moves:
			var a: SimPlayer = _st.everyone[squad.team][move.x]
			var b: SimPlayer = _st.everyone[squad.team][move.y]
			var there := a.pos
			a.pos = b.pos
			b.pos = there
		for place in changed:
			var p: SimPlayer = _st.everyone[squad.team][place]
			p.data    = squad.players[place]
			p.stats   = squad.stats[place]
			p.stamina = 1.0
			p.is_hurt = p.data in squad.hurt
			p.ability = squad.ability_in_play(place, _recorder.minute)
		if squad.has_style() and not changed.is_empty():
			_use_tactics(squad.team)
		if squad.count_on() != on or not squad.moves.is_empty():
			_line_up()
			_st.take_up_tactics()


## Whoever gets hurt plays on until the ball is dead.
func _see_injuries() -> void:
	for squad in _st.squads:
		var hurt := squad.injury_at(_recorder.minute, _recorder)
		if hurt != null:
			(_st.everyone[squad.team][squad.players.find(hurt)] as SimPlayer).is_hurt = true


func _tire() -> void:
	for p in _st.players:
		p.ability = _st.squads[p.team].ability_in_play(p.jersey - 1, _recorder.minute)


# ── Ball-chaser assignment (mirrors match_scene._assign_chaser) ───────────────────--

func _update_ball_chasers() -> void:
	_assign_chaser(_st.team_a)
	_assign_chaser(_st.team_b)


func _assign_chaser(team: Array) -> void:
	for t in team:
		var p := t as SimPlayer
		p.is_ball_chaser = false
		p.is_press_support = false
	for t in team:
		if (t as SimPlayer).is_carrying:
			return   # a team-mate has it — everyone else supports, no chaser
	var enemy_carrier := _st.team_carrier(1 - (team[0] as SimPlayer).team)
	if enemy_carrier != null:
		_assign_press_pair(team, enemy_carrier)
		return
	var chaser: SimPlayer = null
	var recovery_point := _ball_recovery_target()
	if _st.ball.intended_receiver != null and _st.ball.intended_receiver in team:
		_st.ball.intended_receiver.is_ball_chaser = true
		return
	var best := INF
	for t in team:
		var p := t as SimPlayer
		if p.is_keeper:
			continue
		var d := p.pos.distance_to(recovery_point)
		if d < best:
			best = d
			chaser = p
	if chaser != null:
		chaser.is_ball_chaser = true


## The nearest defender presses; the next nearest protects the goalside escape.
## This mirrors the playable match's compact two-player defensive response.
func _assign_press_pair(team: Array, carrier: SimPlayer) -> void:
	var ranked: Array[SimPlayer] = []
	for t in team:
		var p := t as SimPlayer
		if not p.is_keeper:
			ranked.append(p)
	ranked.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return a.pos.distance_to(carrier.pos) < b.pos.distance_to(carrier.pos))
	if not ranked.is_empty():
		ranked[0].is_ball_chaser = true
	if ranked.size() > 1:
		ranked[1].is_press_support = true


# ── Per-player tick (the AI branch of AIPlayer._physics_process) ──────────────────--

func _player_tick(p: SimPlayer, dt: float) -> void:
	_update_stamina(p, dt)
	p.tackle_immunity = maxf(0.0, p.tackle_immunity - dt)
	p.tackle_cd       = maxf(0.0, p.tackle_cd - dt)
	p.stun_timer      = maxf(0.0, p.stun_timer - dt)
	p.fumble_time     = maxf(0.0, p.fumble_time - dt)
	p.dash_cd         = maxf(0.0, p.dash_cd - dt)
	p.dash_time       = maxf(0.0, p.dash_time - dt)
	p.pass_cd         = maxf(0.0, p.pass_cd - dt)
	p.solo_slow       = maxf(0.0, p.solo_slow - dt)
	p.call_wait       = maxf(0.0, p.call_wait - dt)
	_tick_link(p, dt)

	if p.down_time > 0.0:   # a keeper who has dived
		p.down_time -= dt
		p.vel = p.vel.lerp(Vector2.ZERO, Goalkeeping.DIVE_DRAG * dt)
		p.pos += p.vel * dt
		return

	if p.block_time > 0.0:
		p.block_time -= dt
		p.vel = p.vel.lerp(Vector2.ZERO, AIPlayer.DOWN_DRAG * dt)
		p.pos += p.vel * dt
		if p.block_time <= 0.0:   # AIPlayer.end_block()
			p.stun_timer = maxf(p.stun_timer, BlockRules.RECOVERY)
			p.tackle_cd  = BlockRules.COOLDOWN
		return

	if p.stun_timer > 0.0:
		p.vel = p.vel.lerp(Vector2.ZERO, AIPlayer.DECEL * dt)
		p.pos += p.vel * dt
		return

	if p.is_keeper and not p.is_carrying:
		_run_keeper(p, dt)
	else:
		_run_state(p, dt)
	if p.is_carrying:
		_process_carry(p, dt)
	_update_tackle_engagement(p, dt)
	p.pos += p.vel * dt


func _run_state(p: SimPlayer, dt: float) -> void:
	var cut := _cut_out_spot(p)
	if p.is_carrying:
		_run_with_ball(p, dt)
	elif cut.is_finite():
		_maybe_dash(p, cut - p.pos)
		_move_toward(p, cut, AIPlayer.CHASE_SPEED * _pace_mult(p), dt)
	elif p.is_ball_chaser:
		_maybe_ai_dash(p)
		_move_toward(p, _chase_target(p), _chase_speed(p), dt)
	else:
		if not p.has_target or (_ticks + p.jersey) % THINK_INTERVAL == 0:
			p.target = _off_ball_target(p)
			p.has_target = true
		_move_toward(p, p.target, _run_speed(p), dt)


## The point an airborne ball will land if no player reaches it first. This gives
## receivers and loose-ball chasers the same anticipation as the playable match.
func _ball_recovery_target() -> Vector2:
	var b := _st.ball
	if b.state != SimBall.State.FLYING:
		return b.pos
	return BallPhysics.landing_point(b.pos, b.vel, b.drift(), b.height, b.vertical_speed)


## Where a ball-chaser heads: the ball, or a holding spot goalside of it when an opponent
## has only just gathered it or will clearly reach it first.
func _chase_target(p: SimPlayer) -> Vector2:
	var b := _st.ball
	var own_goal := Vector2(-p.goal_centre.x, 0.0)
	if b.carrier != null and b.carrier.team != p.team:
		return AIBrain.press_target(b.carrier.pos, own_goal, b.carried_for,
				_tactics(p).press_patience, _tactics(p).contain_distance)
	var target := _ball_recovery_target()
	if _is_beaten_to_pass(p, target):
		return AIBrain.marking_position(target, own_goal, _tactics(p).contain_distance)
	return target


## Where this player can get to an opponent's pass before it comes down, or Vector2.INF.
func _cut_out_spot(p: SimPlayer) -> Vector2:
	var b := _st.ball
	if b.state != SimBall.State.FLYING or not b.is_flat_pass or b.last_touch_team == p.team \
			or not _can_pick_up(p):
		return Vector2.INF
	return PassCut.meeting_point(p.pos, AIPlayer.CHASE_SPEED * _pace_mult(p), b.pos, b.vel,
			BallPhysics.time_of_flight(b.height, b.vertical_speed), PassCut.READ_TIME - b.air_time)


## True when the ball is on its way to an opponent who will get there first, and it isn't one to fight for in the air.
func _is_beaten_to_pass(p: SimPlayer, landing: Vector2) -> bool:
	if _high_ball != null and p.goes_up:
		return false
	var receiver := _st.ball.intended_receiver
	return _st.ball.state == SimBall.State.FLYING and receiver != null and receiver.team != p.team \
			and receiver.pos.distance_to(landing) < p.pos.distance_to(landing)


func _process_carry(p: SimPlayer, dt: float) -> void:
	var kick_power := p.kick_time / KickPower.FULL_CHARGE_TIME if p.kick != &"" else -1.0
	p.steps_taken += AIPlayer.steps_covered(p.vel.length(), dt, _st.ball.carried_for, kick_power)
	if not AIPlayer.is_over_carrying(p.steps_taken):
		return
	_force_drop(p)   # AI overran the carry (no foul; humans give away a steps free)


func _force_drop(p: SimPlayer) -> void:
	p.cancel_kick()
	p.is_carrying  = false
	p.carry_timer  = 0.0
	p.steps_taken  = 0.0
	p.has_bounced  = false
	var b := _st.ball
	b.carrier = null
	b.state   = SimBall.State.FREE
	b.vel     = Vector2.ZERO


func _update_tackle_engagement(p: SimPlayer, dt: float) -> void:
	if p.is_carrying:
		p.engage_time = 0.0
		return
	var carrier := _enemy_carrier_of(p)
	if carrier != null and p.pos.distance_to(carrier.pos) <= AIPlayer.TACKLE_ENGAGE_RADIUS:
		p.engage_time += dt * TackleRules.charging_rate(carrier.kick) * AIBrain.swarm_rate(_tactics(p).double_up)
	else:
		p.engage_time = 0.0


func _update_stamina(p: SimPlayer, dt: float) -> void:
	p.stamina = DashRules.refill(p.stamina, dt,
			_attr_mult(p.data.stamina * p.ability if p.data != null else 50.0, AIPlayer.STAMINA_SPREAD) \
			* Trademarks.refill(p.data))


# ── Goalkeeper movement (mirrors AIPlayer._run_keeper) ────────────────────────────--

func _run_keeper(p: SimPlayer, dt: float) -> void:
	if _go_for_shot(p, dt):
		return
	if _st.ball.state == SimBall.State.FREE \
			and p.pos.distance_to(_st.ball.pos) < AIPlayer.KEEPER_CLAIM_DIST:
		_move_toward(p, _st.ball.pos, AIPlayer.CHASE_SPEED, dt)
		return
	if _play == Play.SET_PIECE and _sp_is_penalty and p.team != _sp_taker.team:   # on the line
		_move_toward(p, Vector2(-p.goal_centre.x + signf(p.goal_centre.x) * Goalkeeping.GUARD_MIN_X, 0.0),
				Goalkeeping.GUARD_SPEED, dt)
		return
	var spot := Goalkeeping.guard_spot(_st.ball.pos, -p.goal_centre.x)
	_move_toward(p, spot, Goalkeeping.guard_speed(p.pos.distance_to(spot)), dt)


## React to a shot, run for its line, then dive (mirrors AIPlayer._go_for_shot).
func _go_for_shot(p: SimPlayer, dt: float) -> bool:
	var b := _st.ball
	if b.shooter == null or b.shooter.team == p.team or b.state != SimBall.State.FLYING \
			or not Goalkeeping.is_on_target(b.pos, b.vel, b.height, b.vertical_speed, b.drift(),
					-p.goal_centre.x, true, Goalkeeping.DIVE_WIDE):
		p.shot_seen = 0.0
		return false
	if p.shot_seen == 0.0:
		_penalty_guess = Goalkeeping.guess(_st.rng) if _is_penalty_shot else 0.0
	p.shot_seen += dt
	if _penalty_guess != 0.0:
		if p.shot_seen >= Goalkeeping.GUESS_TIME:
			_dive(p, Vector2(0.0, _penalty_guess * Goalkeeping.DIVE_SPEED))
		return true
	if p.shot_seen + FIXED_DT * 0.5 < Goalkeeping.REACTION:   # halfway through a step, which are twice as long here
		_move_dir(p, Vector2.ZERO, 0.0, dt)
		return true
	var meeting := Goalkeeping.meeting_point(p.pos, b.pos, b.vel, b.height, b.vertical_speed, b.drift(),
			-p.goal_centre.x)
	var dive_velocity := Goalkeeping.dive(p.pos, meeting)
	if dive_velocity != Vector2.ZERO:
		_dive(p, dive_velocity)
	elif meeting.z > 0.0:
		_move_toward(p, Vector2(meeting.x, meeting.y), Goalkeeping.SPEED, dt)
	return true


func _dive(p: SimPlayer, dive_velocity: Vector2) -> void:
	p.vel = dive_velocity
	p.facing = dive_velocity.normalized()
	p.down_time = Goalkeeping.DIVE_DOWN


# ── Carrier decision-making (mirrors AIPlayer._run_with_ball) ─────────────────────--

func _run_with_ball(p: SimPlayer, dt: float) -> void:
	p.carry_timer += dt
	if p.kick != &"":
		if p.kick == KickForecast.KICK_PASS and _give_it_back(p):
			p.cancel_kick()   # the return is better than the kick they had in mind
			return
		_charge_kick(p, dt)
		return
	if _give_it_back(p):
		return
	var dist_goal := p.pos.distance_to(p.goal_centre)
	if p.carry_timer >= AIPlayer.DECISION_DELAY:
		if AIBrain.is_through(p.pos, p.goal_centre, _st.outfield_enemy_positions(p)):
			_go_through(p, dt)
			return
		if p.pass_cd <= 0.0 and not p.is_keeper and _set_somebody_up(p):
			return
	if p.carry_timer < AIBrain.settle_time(dist_goal):
		p.in_close = false
		_move_dir(p, _carry_steer_dir(p), _carry_speed(p), dt)
		return

	if dist_goal < AIPlayer.SHOOT_RANGE:
		if not p.in_close:
			p.shoots_through = AIBrain.shoots_through(_st.rng.randf(), _tactics(p).goal_appetite)
		p.in_close = true
		var choice := _finish(p)
		if choice != AIBrain.Choice.RUN_ON:
			_begin_shot(p, choice == AIBrain.Choice.GOAL)
			return
	if dist_goal < AIBrain.easy_point_range(_tactics(p)) and not _goal_lane_clear(p):
		_begin_shot(p, false)
		return

	if LateGame.is_keeping(_tactics(p), _possession_age, dist_goal):
		_keep_ball(p, dt)
		return

	if _goes_for_two(p):
		_begin_shot(p, false)
		return

	var pressured := _nearest_enemy_distance(p) < AIBrain.pressure_range(dist_goal, AIPlayer.POINT_RANGE,
			_tactics(p).press_trigger_distance)
	p.pressured_for = p.pressured_for + dt if pressured else 0.0
	var stuck := _carry_is_stuck(p, dt)
	if _play_long_to_runner(p) or _play_long_ball(p):
		return
	if (p.pressured_for >= AIBrain.composure_at(dist_goal, _tactics(p).composure) or stuck) and p.pass_cd <= 0.0:
		var target := _best_pass_target(p)
		if target != null and not AIBrain.should_wait_to_pass(p.pos, _pass_spot(p, target), _st.enemy_positions(p),
				_tactics(p).kick_bias) \
				and AIBrain.is_worth_passing(p.pos, _pass_spot(p, target), p.goal_centre, _nearest_enemy_distance(p)):
			_begin_pass(p, target)
			return
		if dist_goal < AIBrain.hurried_point_range(_tactics(p)):
			_begin_shot(p, false)
			return
		var hurried := _hurried_pass_target(p)
		if hurried != null:
			_begin_pass(p, hurried)
			return

	if _solo(p):
		return

	var steer := _carry_steer_dir(p)
	if pressured or AIBrain.drives_on(_tactics(p), _possession_age, p.stamina, p.pos, steer, _st.enemy_positions(p)):
		_maybe_dash(p, steer)
	_move_dir(p, steer, _carry_speed(p), dt)


## Mirrors AIPlayer._go_through.
func _go_through(p: SimPlayer, dt: float) -> void:
	p.in_close = false
	p.pressured_for = 0.0
	if p.bold < 0.0:
		p.bold = _st.rng.randf()
	var dist := p.pos.distance_to(p.goal_centre)
	if not AIBrain.goes_for_goal(p.bold, _tactics(p)) and dist < AIBrain.sure_point_from(_carry_speed(p)):
		_begin_shot(p, false)
		return
	var way := AIBrain.way_through(p.pos, p.goal_centre)
	var strike_at := p.pos + way * _carry_speed(p) * KickPower.charge_time(AIPlayer.AI_GOAL_POWER)
	if p.dash_time <= 0.0 and AIBrain.is_time_to_strike(strike_at, p.goal_centre):
		var is_on := AIBrain.look_from(strike_at, p.goal_centre) >= AIBrain.LAST_LOOK
		if is_on or _nearest_enemy_distance(p) < AIBrain.LAST_MOMENT or dist < AIBrain.CLOSE_IN:
			_begin_shot(p, is_on)
			p.is_through = true
			return
	if _solo(p):
		return
	if _nearest_enemy_distance(p) < AIBrain.CHASED and dist > AIBrain.BEST_LOOK * 2.0:
		_maybe_dash(p, way)
	_move_dir(p, way, _carry_speed(p), dt)


## Mirrors AIPlayer._set_somebody_up.
func _set_somebody_up(p: SimPlayer) -> bool:
	if p.pos.distance_to(p.goal_centre) > AIBrain.THROUGH_RANGE + AIBrain.SET_UP_LONGEST:
		return false
	var opponents := _st.outfield_enemy_positions(p)
	for t in _st.teammates_of(p):
		if t != p and not t.is_keeper and t.down_time <= 0.0 \
				and AIBrain.sets_up(p.pos, _pass_spot(p, t), p.goal_centre, opponents):
			_begin_pass(p, t)
			return true
	return false


## Mirrors AIPlayer._keep_ball.
func _keep_ball(p: SimPlayer, dt: float) -> void:
	if _nearest_enemy_distance(p) < _tactics(p).press_trigger_distance * LateGame.KEEP_WARY and p.pass_cd <= 0.0:
		var best: SimPlayer = null
		var best_score := -INF
		for t in _st.teammates_of(p):
			if t == p or t.is_keeper:
				continue
			var score := LateGame.keep_pass_score(_pass_spot(p, t), p.pos, p.attack_dir, _st.enemy_positions(p))
			if score > best_score:
				best_score = score
				best = t
		if best == null:
			best = _hurried_pass_target(p)
		if best != null:
			_begin_pass(p, best)
			return
	if not _solo(p):
		_move_dir(p, _carry_steer_dir(p), _carry_speed(p) * LateGame.KEEP_PACE, dt)


## Mirrors AIPlayer._goes_for_two.
func _goes_for_two(p: SimPlayer) -> bool:
	if p.weighed_two or not ShotRules.is_two_on(p.pos, p.goal_centre, _nearest_enemy_distance(p)):
		return false
	p.weighed_two = true
	return _st.rng.randf() < ShotRules.two_chance(p.pos, p.goal_centre, _nearest_enemy_distance(p),
			_shot_accuracy(p), _tactics(p))


## A hop and a solo in turn (mirrors AIPlayer._hop_or_solo).
func _solo(p: SimPlayer) -> bool:
	if p.steps_taken <= AIPlayer.AI_SOLO_STEPS:
		return false
	p.steps_taken = 0.0
	p.has_bounced = not p.has_bounced
	if not p.has_bounced:
		p.solo_slow = AIPlayer.SOLO_SLOW_DURATION
	return true


# ── Charging a kick (mirrors AIPlayer._begin_ai_pass and friends) ─────────────────--

func _begin_pass(p: SimPlayer, target: SimPlayer) -> void:
	var dist := p.pos.distance_to(_pass_spot(p, target))
	if dist <= AIPlayer.HAND_PASS_RANGE:
		_ai_pass_to(p, target)
		_run_on_after_pass(p, target)
		return
	p.kick_target = target
	_begin_kick(p, KickForecast.KICK_PASS, BallPhysics.kick_pass_power_for_distance(dist))


func _begin_shot(p: SimPlayer, go_for_goal: bool) -> void:
	_begin_kick(p, KickForecast.GOAL if go_for_goal else KickForecast.POINT, _shot_power(p, go_for_goal))


func _begin_kick(p: SimPlayer, kind: StringName, power: float) -> void:
	p.kick       = kind
	p.kick_power = power
	p.kick_time  = 0.0
	p.is_through = false


func _charge_kick(p: SimPlayer, dt: float) -> void:
	p.kick_time += dt
	if p.kick_time < KickPower.charge_time(p.kick_power):
		_solo(p)
		_move_dir(p, _way_to_strike(p), _carry_speed(p), dt)
		return
	var kind := p.kick
	var target := p.kick_target
	p.cancel_kick()
	if kind == KickForecast.KICK_PASS:
		target = _look_again(p, target)
		if target == null:
			p.pass_cd = AIBrain.LOOK_AGAIN
			return
		_ai_pass_to(p, target)
	else:
		_ai_shoot(p, kind == KickForecast.GOAL and _still_on(p))


## Mirrors AIPlayer._way_to_strike.
func _way_to_strike(p: SimPlayer) -> Vector2:
	if p.kick == KickForecast.POINT and Referee.is_outside_arc(p.pos, p.goal_centre):
		return AIBrain.way_across(p.pos, p.goal_centre, Trademarks.foot(p.data))
	return AIBrain.way_through(p.pos, p.goal_centre) if p.is_through else _carry_steer_dir(p)


## Mirrors AIPlayer._still_on.
func _still_on(p: SimPlayer) -> bool:
	if p.is_through:
		return AIBrain.goal_chance(p.pos, _goal_aim_point(p), _enemy_keeper_spot(p)) >= AIBrain.LAST_LOOK and _goal_lane_clear(p)
	return _finish(p) == AIBrain.Choice.GOAL


## Who a charged kick goes to in the end (mirrors AIPlayer._look_again).
func _look_again(p: SimPlayer, planned: SimPlayer) -> SimPlayer:
	var enemies := _st.enemy_positions(p)
	var spot := _pass_spot(p, planned)
	if planned.link.is_on() or (planned.jersey == _tactics(p).target_man and p.pos.distance_to(spot) > LongBall.SHORTEST) \
			or AIBrain.is_lane_safe(p.pos, spot, enemies):
		return planned
	var other := _best_pass_target(p)
	if other != null and AIBrain.can_change_to(p.pos, _pass_spot(p, other), spot, p.attack_dir, enemies):
		return other
	return null if _nearest_enemy_distance(p) > AIBrain.LAST_RESORT_RANGE else planned


func _carry_is_stuck(p: SimPlayer, dt: float) -> bool:
	p.stuck_timer += dt
	if p.stuck_timer < AIPlayer.STUCK_WINDOW:
		return false
	var moved := p.pos.distance_to(p.stuck_anchor)
	p.stuck_anchor = p.pos
	p.stuck_timer  = 0.0
	return moved < AIPlayer.STUCK_DISTANCE


# ── AI actions: shooting & passing ────────────────────────────────────────────────

func _ai_shoot(p: SimPlayer, go_for_goal: bool) -> void:
	var aim := _goal_aim_point(p) if go_for_goal else p.goal_centre
	if go_for_goal and _play != Play.SET_PIECE:
		aim = AIBrain.placed(aim, AIBrain.goal_chance(p.pos, aim, _enemy_keeper_spot(p)), _st.rng)
	var dir := (aim - p.pos).normalized()
	p.is_carrying = false
	p.carry_timer = 0.0
	_shoot_ball(p, dir, _shot_power(p, go_for_goal), go_for_goal)


func _shot_power(p: SimPlayer, go_for_goal: bool) -> float:
	return AIPlayer.AI_GOAL_POWER if go_for_goal else ShotRules.point_power(p.pos, p.goal_centre)


## Release a shot in `dir`, applying the accuracy spread (range + pressure + power),
## crediting `p` as the shooter so a score can be attributed (mirrors AIPlayer._shoot_ball).
func _shoot_ball(p: SimPlayer, dir: Vector2, power: float, is_goal: bool) -> void:
	_recorder.shot(p.stats, p.pos.distance_to(p.goal_centre))
	_st.ball.shooter = p
	_st.ball.is_two = Referee.is_outside_arc(p.pos, p.goal_centre) \
			and not (_play == Play.SET_PIECE and _sp_is_45)
	_st.ball.last_touch_team = p.team
	_is_penalty_shot = _play == Play.SET_PIECE and _sp_is_penalty
	var bend := ShotRules.curl(p.vel, dir)
	var spread := _shot_spread(p, dir, power, bend, is_goal)
	var aimed := dir.rotated(_st.rng.randf_range(-spread, spread))
	_launch_shot(aimed.normalized(), power, is_goal, bend)


func _shot_spread(p: SimPlayer, dir: Vector2, power: float, bend: float, is_goal: bool) -> float:
	var error := ShotRules.error(p.goal_centre - p.pos, dir, _nearest_enemy_distance(p), bend,
			Trademarks.foot(p.data), power, _play == Play.SET_PIECE, Trademarks.far(p.data))
	return (error + KickPower.spread(power, Trademarks.kicking(p.data, true) * p.ability if p.data != null else 50.0)) * _shot_accuracy(p) \
			* (ShotRules.LOW_SHOT if is_goal else 1.0)


func _shot_accuracy(p: SimPlayer) -> float:
	return _attr_mult(Trademarks.kicking(p.data, true) * p.ability if p.data != null else 50.0, -AIPlayer.SHOOT_ACCURACY_SPREAD)


func _ai_pass_to(p: SimPlayer, target: SimPlayer) -> void:
	var spot := _pass_spot(p, target)
	var dist := p.pos.distance_to(spot)
	var is_kick := dist > AIPlayer.HAND_PASS_RANGE or (_play == Play.SET_PIECE and _sp_is_45)   # off the ground
	_recorder.passed(p.stats, is_kick)
	var dir := (spot - p.pos).normalized()
	p.is_carrying = false
	p.carry_timer = 0.0
	p.pass_cd     = AIPlayer.PASS_COOLDOWN
	if is_kick:
		var power := BallPhysics.kick_pass_power_for_distance(dist)
		var spread := KickPower.spread(power, Trademarks.kicking(p.data, false) * p.ability if p.data != null else 50.0) \
				* _attr_mult(Trademarks.kicking(p.data, false) * p.ability if p.data != null else 50.0, -AIPlayer.PASS_ACCURACY_SPREAD)
		if spread > 0.0:
			dir = dir.rotated(_st.rng.randf_range(-spread, spread))
		_launch_kick_pass(dir, power, target)
	else:
		_launch_hand_pass(dir, BallPhysics.hand_pass_power_for_distance(dist), target)


## The actual destination of an AI pass, including the lead for an attacking run.
## Candidate scoring uses this exact position rather than the receiver's old feet.
func _pass_spot(p: SimPlayer, target: SimPlayer) -> Vector2:
	if _restart_runs != null and _restart_runs.has_run(target.team, target.jersey):
		return _restart_runs.meeting_point(target.jersey, target.pos, _run_speed(target))
	if target.link.kind == LinkPlay.Kind.CALLED:
		return LinkPlay.meeting_point(p.pos, target.pos, target.link.spot, _run_speed(target))
	var spot := target.pos
	if target.link.is_one_two_with(p.jersey):
		spot += target.vel.limit_length(_run_speed(target)) * BallPhysics.pass_time(p.pos.distance_to(spot))
		return spot.clamp(-AIPlayer._INSIDE, AIPlayer._INSIDE)
	if target.jersey == _tactics(p).target_man and p.pos.distance_to(spot) > LongBall.SHORTEST:
		return spot + spot.direction_to(p.goal_centre) * LongBall.LEAD
	if _is_attacker(target):
		var to_goal := p.goal_centre - target.pos
		if to_goal.length() > AIBrain.GOAL_MOUTH_RANGE:
			spot += to_goal.normalized() * _tactics(p).pass_lead
	return spot


# ── Working with a team-mate (mirrors AIPlayer; see LinkPlay) ─────────────────────--

func _tick_link(p: SimPlayer, dt: float) -> void:
	if not p.link.is_on():
		return
	p.link.tick(dt)
	var carrier := _st.ball.carrier
	if p.is_carrying or p.down_time > 0.0 or p.stun_timer > 0.0 \
			or (carrier != null and (carrier.team != p.team or carrier.jersey != p.link.mate)):
		p.link.stop()


func _run_on_after_pass(p: SimPlayer, receiver: SimPlayer) -> void:
	if _tactics(p).link_play > 0.0 and not p.is_keeper and not receiver.is_keeper \
			and not p.link.is_on() and LinkPlay.runs_on(p.pos, receiver.pos, p.goal_centre, p.attack_dir,
			_st.enemy_positions(p)):
		p.link.start_one_two(receiver.jersey, false)


func _give_it_back(p: SimPlayer) -> bool:
	if p.carry_timer < LinkPlay.RETURN_DELAY:
		return false
	for passer in _st.teammates_of(p):
		if passer != p and passer.link.is_one_two_with(p.jersey):
			if LinkPlay.is_return_on(p.pos, _pass_spot(p, passer), p.goal_centre, _st.enemy_positions(p), false):
				_ai_pass_to(p, passer)
				return true
			return false
	return false


func _play_long_to_runner(p: SimPlayer) -> bool:
	if _tactics(p).link_play <= 0.0 or p.is_keeper or p.pass_cd > 0.0:
		return false
	for runner in _st.teammates_of(p):
		if not runner.link.is_called_by(p.jersey):
			continue
		var charging := LinkPlay.charge_time(p.pos, _pass_spot(p, runner))
		var spot := LinkPlay.meeting_point(p.pos, runner.pos, runner.link.spot, _run_speed(runner), charging)
		if _nearest_enemy_distance(p) > LinkPlay.CLOSING_IN or not LinkPlay.is_ball_on(p.pos, spot, _st.enemy_positions(p)):
			return false
		_begin_pass(p, runner)
		return true
	if p.call_wait <= 0.0 and p.carry_timer >= LinkPlay.CALL_AFTER \
			and p.pos.distance_to(p.goal_centre) > LinkPlay.CALL_FROM and \
			LinkPlay.is_time_to_call(_nearest_enemy_distance(p)):
		_send_runner(p)
	return false


## Mirrors AIPlayer._play_long_ball.
func _play_long_ball(p: SimPlayer) -> bool:
	var tactics := _tactics(p)
	if tactics.long_ball <= 0.0 or p.weighed_long or p.is_keeper or p.pass_cd > 0.0 \
			or tactics.target_man in [0, p.jersey]:
		return false
	var target: SimPlayer = _st.everyone[p.team][tactics.target_man - 1]
	if target not in _st.roster(p.team) or target.down_time > 0.0 or not LongBall.is_on(p.pos, _pass_spot(p, target), p.attack_dir,
			_nearest_enemy_distance(p), _st.enemy_positions(p)):
		return false
	p.weighed_long = true
	if _st.rng.randf() >= tactics.long_ball:
		return false
	_begin_pass(p, target)
	return true


func _send_runner(p: SimPlayer) -> void:
	var best: SimPlayer = null
	var best_score := -INF
	var best_spot := Vector2.INF
	var enemy_pos := _st.enemy_positions(p)
	for t in _st.teammates_of(p):
		t.call_wait = LinkPlay.wait_after_call(_tactics(p))
		if t == p or t.is_keeper or t.down_time > 0.0 or t.link.is_on() or not _is_attacker(t):
			continue
		var spot := LinkPlay.run_into_space(t.pos, p.goal_centre, p.attack_dir, enemy_pos)
		var score := LinkPlay.call_score(p.pos, t.pos, spot, p.goal_centre, enemy_pos, Vector2.ZERO)
		if score > best_score:
			best_score = score
			best = t
			best_spot = spot
	if best != null:
		best.link.start_called(p.jersey, best_spot, LinkPlay.AI_CALLED_TIME)


func _link_target(p: SimPlayer) -> Vector2:
	var target := p.link.spot
	if p.link.kind == LinkPlay.Kind.ONE_TWO:
		for t in _st.teammates_of(p):
			if p.link.is_one_two_with(t.jersey):
				target = LinkPlay.return_run(p.pos, t.pos, p.goal_centre)
	if p.pos.distance_to(target) > TeamPlanner.BURST_MIN_DISTANCE:
		_maybe_dash(p, target - p.pos)
	return target


# ── Set-piece kicks (mirrors AIPlayer.take_set_piece / _take_kickout) ─────────────--

func _take_set_piece(p: SimPlayer, must_kick: bool) -> void:
	if p.is_keeper:
		_take_kickout(p, must_kick)
		return
	if p.pos.distance_to(p.goal_centre) < AIPlayer.SHOOT_RANGE:
		p.shoots_through = false
		_ai_shoot(p, _sp_is_penalty or _finish(p) == AIBrain.Choice.GOAL)   # mirrors AIPlayer._ai_shoot_free
		return
	if not _sp_is_45 and ShotRules.is_placed_two_on(p.pos, p.goal_centre, _shot_accuracy(p)):
		_ai_shoot(p, false)
		return
	var target := _best_pass_target(p)
	if target != null:
		_ai_pass_to(p, target)
		return
	if not must_kick:
		return
	p.is_carrying = false
	p.carry_timer = 0.0
	_recorder.passed(p.stats, true)
	_launch_shot(p.attack_dir, 0.7, false)   # a clearance downfield (shooter stays null)


func _take_kickout(p: SimPlayer, must_kick: bool) -> void:
	var target: SimPlayer = null if _sp_goes_long else _free_kickout_target(p)
	if target != null:
		_ai_pass_to(p, target)
		return
	if not (must_kick or _sp_goes_long):
		return
	p.is_carrying = false
	p.carry_timer = 0.0
	_recorder.passed(p.stats, true)
	# Long and contestable. Placement varies, or identical restarts replay the same passage.
	var dir := p.attack_dir.rotated(_st.rng.randf_range(-AIPlayer.KICKOUT_SPREAD, AIPlayer.KICKOUT_SPREAD))
	_launch_shot(dir, _st.rng.randf_range(AIPlayer.KICKOUT_POWER_MIN, AIPlayer.KICKOUT_POWER_MAX), false)


## A team-mate to kick out to, chosen at random from those clearly free, or null if there are
## none (mirrors AIPlayer._free_kickout_target).
func _free_kickout_target(p: SimPlayer) -> SimPlayer:
	var free: Array[SimPlayer] = []
	var enemy_pos := _st.enemy_positions(p)
	for t in _st.teammates_of(p):
		if t == p:
			continue
		var to := _pass_spot(p, t)
		if (_st.ball.kickout_team == -1 or KickoutRules.is_out(p.team, to)) \
				and AIBrain.is_kickout_option(to, p.pos, enemy_pos):
			free.append(t)
	return null if free.is_empty() else free[_st.rng.randi_range(0, free.size() - 1)]


# ── Ball launches (mirror Ball.release_*; the only place the sim mutates ball flight) --

func _launch_hand_pass(dir: Vector2, power: float, receiver: SimPlayer = null) -> void:
	var b := _st.ball
	_advanced_mark.cancel()
	b.is_kicked = false
	b.carrier = null
	b.state   = SimBall.State.FLYING
	b.is_goal_attempt = false
	b.shooter = null   # a pass is not a shot — it can't score
	b.intended_receiver = receiver
	b.curl = Vector2.ZERO
	var launch := BallPhysics.hand_pass(dir, power)
	b.vel = launch["velocity"]
	b.height = launch["height"]
	b.vertical_speed = launch["vertical_speed"]
	_begin_pass_flight()


func _begin_pass_flight() -> void:
	var b := _st.ball
	b.struck_from = b.pos
	b.air_time = 0.0
	b.is_flat_pass = HighBall.peak(b.height, b.vertical_speed) < HighBall.MIN_PEAK


func _launch_kick_pass(dir: Vector2, power: float, receiver: SimPlayer = null) -> void:
	var b := _st.ball
	if _play == Play.LIVE:
		_advanced_mark.kicked(b.last_touch_team, b.pos)
	b.is_kicked = true
	b.kicker = b.carrier
	b.carrier = null
	b.state   = SimBall.State.FLYING
	b.is_goal_attempt = false
	b.shooter = null
	b.intended_receiver = receiver
	b.curl = Vector2.ZERO
	var launch := BallPhysics.kick_pass(dir, power)
	b.vel = launch["velocity"]
	b.vertical_speed = launch["vertical_speed"]
	b.height = launch["height"]
	_begin_pass_flight()


## Charged kick. Mirrors Ball.release_kick — note it does NOT clear `shooter`, so a shot
## (which set the shooter in _shoot_ball) can score, while a clearance (shooter already
## null from the last pick-up) cannot.
func _launch_shot(dir: Vector2, power: float, is_goal: bool, bend := 0.0) -> void:
	var b := _st.ball
	_advanced_mark.cancel()
	b.kicker = b.carrier
	b.carrier = null
	b.state   = SimBall.State.FLYING
	b.is_goal_attempt = is_goal
	b.is_flat_pass = false
	b.is_kicked = true
	b.struck_from = b.pos
	b.air_time = 0.0
	b.from_set_piece = _play == Play.SET_PIECE
	b.intended_receiver = null
	var launch := ShotRules.launch(b.pos, dir, power, is_goal, bend)
	b.curl = launch["curl"]
	b.vel = launch["velocity"]
	b.vertical_speed = launch["vertical_speed"]
	b.height = launch["height"]


# ── Off-the-ball movement (mirrors AIPlayer._off_ball_target & friends) ───────────--

func _off_ball_target(p: SimPlayer) -> Vector2:
	return HalfwayRule.keep(_free_off_ball_target(p), p.half_order, p.attack_dir.x)


## Have both teams keep enough players in each half (mirrors match_scene._keep_halves).
func _keep_halves() -> void:
	for team in 2:
		var roster := _st.roster(team)
		var progress := PackedFloat32Array()
		var is_busy := PackedByteArray()
		for p: SimPlayer in roster:
			progress.append(p.pos.x * p.attack_dir.x)
			is_busy.append(int(p.is_carrying or p.is_ball_chaser))
		var orders := HalfwayRule.orders(progress, is_busy)
		for i in roster.size():
			(roster[i] as SimPlayer).half_order = orders[i]


func _free_off_ball_target(p: SimPlayer) -> Vector2:
	if p.is_press_support:
		return _pressure_cover_target(p)
	if p.link.is_on() and _is_team_attacking(p):
		return _link_target(p)
	if _restart_runs != null and not p.is_keeper:
		if _restart_runs.has_run(p.team, p.jersey):
			return _restart_run_target(p)
		if _restart_runs.should_follow(p.team, p.brief.opponent):
			var runner := _st.opponent_of(p)
			if runner != null:
				return AIBrain.marking_position(runner.pos,
						Vector2(-p.goal_centre.x, 0.0), _tactics(p).mark_goalside) + _separation(p)
	if _should_mark(p):
		return _marking_position(p)
	if _is_team_attacking(p) and not p.is_keeper and not p.is_carrying:
		return _attack_off_ball_target(p)
	return _tactical_position(p, 1.0, p.brief.defend_home)


## The second defender protects the direct goalside escape while the nearest one
## presses. It is a cover position, not another player running into the same tackle.
func _pressure_cover_target(p: SimPlayer) -> Vector2:
	var carrier := _enemy_carrier_of(p)
	if carrier == null:
		return _tactical_position(p, 1.0, p.brief.defend_home)
	var own_goal := Vector2(-p.goal_centre.x, 0.0)
	var side := signf(p.pos.y - carrier.pos.y)
	if side == 0.0:
		side = 1.0 if p.jersey % 2 == 0 else -1.0
	return AIBrain.cover_position(carrier.pos, own_goal, side, _tactics(p).double_up)


func _team_in_possession() -> int:
	return _st.ball.carrier.team if _st.ball.carrier != null else -1


func _is_defending(p: SimPlayer) -> bool:
	var poss := _team_in_possession()
	if poss == p.team:
		return false
	if poss != -1:
		return true
	var own_goal_x := -p.goal_centre.x
	return _st.ball.pos.x * own_goal_x > 0.0


func _should_mark(p: SimPlayer) -> bool:
	return p.mark_target != null and not p.is_keeper and _is_defending(p)


func _marking_position(p: SimPlayer) -> Vector2:
	return AIBrain.marking_position(p.mark_target.pos, Vector2(-p.goal_centre.x, 0.0),
			AIBrain.mark_gap(p.mark_target.pos, _st.ball.pos, Vector2(-p.goal_centre.x, 0.0),
			_tactics(p).mark_goalside, _tactics(p).mark_goalside_far)) + _separation(p)


## Where `p` runs, or waits to run, during a kickout or free.
func _restart_run_target(p: SimPlayer) -> Vector2:
	var target := _restart_runs.target(p.jersey)
	if _restart_runs.should_burst(p.jersey, p.pos):
		_maybe_dash(p, target - p.pos)
	return target + _separation(p)


func _attack_off_ball_target(p: SimPlayer) -> Vector2:
	if _is_attacker(p):
		var target := TeamPlanner.attack_target(_st.ball.pos, p.goal_centre,
				p.attack_dir, p.brief, _possession_age, _tactics(p))
		if TeamPlanner.should_burst(p.brief, _possession_age, _tactics(p).runner_count,
				p.pos, target):
			_maybe_dash(p, target - p.pos)
		return target + _separation(p)
	return _tactical_position(p, _tactics(p).attacking_width, p.brief.attack_home)


## Run the possession clock the forwards' runs are timed from. Only the other side
## winning the ball restarts it (mirrors match_scene._update_team_phases).
func _update_possession_age(dt: float) -> void:
	var possession := _team_in_possession()
	if possession != -1 and possession != _possession_team:
		_possession_team = possession
		_possession_age = 0.0
	else:
		_possession_age += dt


## True while `p`'s side has the ball or one of its passes is in the air (mirrors
## AIPlayer._is_team_attacking).
func _is_team_attacking(p: SimPlayer) -> bool:
	if _team_in_possession() == p.team:
		return true
	var b := _st.ball
	return b.state == SimBall.State.FLYING and b.intended_receiver != null \
			and b.intended_receiver.team == p.team


func _is_attacker(p: SimPlayer) -> bool:
	return p.brief.is_forward()


func _tactical_position(p: SimPlayer, width: float, home: Vector2) -> Vector2:
	return AIBrain.tactical_position(home, _st.ball.pos, width) + _separation(p)


func _separation(p: SimPlayer) -> Vector2:
	return AIBrain.separation(p.pos, _st.teammate_positions(p))


# ── Carrier perception helpers (delegate geometry to AIBrain) ─────────────────────--

func _carry_steer_dir(p: SimPlayer) -> Vector2:
	return AIBrain.carry_steer_dir(p.pos, p.goal_centre, p.attack_dir,
			_st.enemy_positions(p), _tactics(p).avoidance_strength)


func _nearest_enemy_distance(p: SimPlayer) -> float:
	return AIBrain.nearest_distance(p.pos, _st.enemy_positions(p))


func _goal_aim_point(p: SimPlayer) -> Vector2:
	return AIBrain.goal_aim_point(p.pos, p.goal_centre, _enemy_keeper_spot(p))


func _enemy_keeper_spot(p: SimPlayer) -> Vector2:
	var keeper := _st.enemy_keeper(p)
	return keeper.pos if keeper != null else Vector2.INF


func _finish(p: SimPlayer) -> AIBrain.Choice:
	if _tactics(p).wants_point:
		return AIBrain.Choice.POINT
	return AIBrain.finish(AIBrain.goal_chance(p.pos, _goal_aim_point(p), _enemy_keeper_spot(p)),
			p.pos.distance_to(p.goal_centre), p.shoots_through or _goal_lane_clear(p), _nearest_enemy_distance(p),
			_tactics(p).goal_appetite >= 1.0)


func _goal_lane_clear(p: SimPlayer) -> bool:
	return AIBrain.goal_lane_clear(p.pos, _goal_aim_point(p), _st.outfield_enemy_positions(p))


func _best_pass_target(p: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_score := -INF
	var enemy_pos := _st.enemy_positions(p)
	for t in _st.teammates_of(p):
		if t == p or t.is_carrying:
			continue
		var score := AIBrain.pass_target_score(_pass_spot(p, t), p.pos, p.goal_centre, p.attack_dir, enemy_pos,
				_tactics(p).kick_bias)
		if score > best_score:
			best_score = score
			best = t
	return best


## Mirrors AIPlayer._hurried_pass_target.
func _hurried_pass_target(p: SimPlayer) -> SimPlayer:
	if _nearest_enemy_distance(p) > AIBrain.HURRY_RANGE:
		return null
	var best: SimPlayer = null
	var best_score := -INF
	var enemy_pos := _st.enemy_positions(p)
	for t in _st.teammates_of(p):
		if t == p or t.is_keeper:
			continue
		var score := AIBrain.hurried_pass_score(_pass_spot(p, t), p.pos, p.attack_dir, enemy_pos)
		if score > best_score:
			best_score = score
			best = t
	return best


# ── Dash (mirrors AIPlayer._maybe_dash / _maybe_ai_dash) ──────────────────────────--

func _maybe_dash(p: SimPlayer, dir: Vector2) -> void:
	if p.dash_cd > 0.0 or p.dash_time > 0.0 or p.solo_slow > 0.0:
		return
	if not DashRules.has_dash(p.stamina) or dir.length() < 0.01:
		return
	p.dash_time = DashRules.DURATION
	p.dash_cd   = DashRules.GAP
	p.dash_dir  = dir.normalized()
	p.dash_mult = _pace_mult(p) * DashRules.build_speed(PlayerStyle.strength_of(Appearance.look_of(p.data))) \
			if p.data != null else 1.0
	p.stamina   = DashRules.spend(p.stamina)


func _maybe_ai_dash(p: SimPlayer) -> void:
	var b := _st.ball
	if b.state == SimBall.State.FREE or b.state == SimBall.State.FLYING:
		var target := _ball_recovery_target()
		var d := p.pos.distance_to(target)
		if d >= 50.0 and d <= 240.0 and not _is_beaten_to_pass(p, target):
			_maybe_dash(p, target - p.pos)
	elif b.state == SimBall.State.CARRIED and b.carrier != null and b.carrier.team != p.team \
			and b.carried_for >= AIBrain.patience_at(
				b.carrier.pos, Vector2(-p.goal_centre.x, 0.0), _tactics(p).press_patience):
		var d := p.pos.distance_to(b.carrier.pos)
		if d >= 21.0 and d <= 91.0:
			_maybe_dash(p, b.carrier.pos - p.pos)


# ── Movement primitives (mirror AIPlayer._move_toward / _move_dir / _avoid_offset) --

func _move_toward(p: SimPlayer, target: Vector2, speed: float, dt: float) -> void:
	if p.dash_time > 0.0:
		_move_dir(p, p.dash_dir, speed, dt)
		return
	var to_target := target - p.pos
	var dist := to_target.length()
	if dist < 10.0:
		p.vel = p.vel.lerp(Vector2.ZERO, AIPlayer.DECEL * dt)
		return
	var dir := to_target / dist
	_move_dir(p, dir + _avoid_offset(p, dir, dist - AIPlayer.PLAYER_RADIUS * 2.0), speed, dt)


func _move_dir(p: SimPlayer, dir: Vector2, speed: float, dt: float) -> void:
	if p.dash_time > 0.0:
		p.facing = p.dash_dir
		p.vel = p.vel.lerp(p.dash_dir * DashRules.SPEED * p.dash_mult, DashRules.ACCEL * dt)
		return
	if dir.length() < 0.01:
		p.vel = p.vel.lerp(Vector2.ZERO, AIPlayer.DECEL * dt)
		return
	dir = dir.normalized()
	p.facing = dir
	p.vel = p.vel.lerp(dir * speed, AIPlayer.ACCEL * dt)


func _avoid_offset(p: SimPlayer, desired_dir: Vector2, max_along: float) -> Vector2:
	if p.is_keeper:
		return Vector2.ZERO
	var strength := AIPlayer.AVOID_STRENGTH * _tactics(p).avoidance_strength
	if strength <= 0.0 or desired_dir.length() < 0.01:
		return Vector2.ZERO
	var push := Vector2.ZERO
	for n in _neighbours[p.index]:
		var rel := (n as SimPlayer).pos - p.pos
		var d := rel.length()
		if d < 0.01 or d > AIPlayer.AVOID_RADIUS:
			continue
		var along := rel.dot(desired_dir)
		if along <= 0.0 or along >= max_along:
			continue
		var lateral := rel - desired_dir * along
		var side: Vector2
		if lateral.length() > 1.0:
			side = -lateral.normalized()
		else:
			side = Vector2(-desired_dir.y, desired_dir.x)
		push += side * (1.0 - d / AIPlayer.AVOID_RADIUS)
	return push * strength


# ── Player collisions ─────────────────────────────────────────────────────────────
# The live match's players are CharacterBody2D bodies that depenetrate on move_and_slide,
# so defenders are real obstacles. The headless sim integrates pos directly, so without
# this pass players would slide through each other and attacks would reach goal far too
# easily (inflating scoring). One O(n²) pass per tick pushes any overlapping pair apart —
# a cheap approximation of the physics depenetration that keeps defending physical.

# The same pass records who is near whom, so steering need not search all 30 players.

func _resolve_player_collisions() -> void:
	var min_d := AIPlayer.PLAYER_RADIUS * 2.0
	var near := AIPlayer.AVOID_RADIUS
	var ps := _st.players
	var n := ps.size()
	var pos := PackedVector2Array()
	pos.resize(n)
	for i in n:
		pos[i] = ps[i].pos
		(_neighbours[i] as Array).clear()
	for i in n:
		var here := pos[i]
		for j in range(i + 1, n):
			var off := pos[j] - here
			if off.x > near or off.x < -near or off.y > near or off.y < -near:
				continue
			_neighbours[i].append(ps[j])
			_neighbours[j].append(ps[i])
			var d := off.length()
			if d >= min_d:
				continue
			var dir: Vector2
			if d < 0.0001:
				dir = Vector2(float(i - j), 1.0).normalized()   # exact overlap — split deterministically
			else:
				dir = off / d
			var push := dir * ((min_d - d) * 0.5)
			here -= push
			pos[j] += push
		pos[i] = here
	for i in n:
		ps[i].pos = PitchGeometry.outside_goals(pos[i], AIPlayer.PLAYER_RADIUS)


# ── Ball integration & pickups ────────────────────────────────────────────────────

func _integrate_ball(dt: float) -> void:
	var b := _st.ball
	b.skid_time = maxf(0.0, b.skid_time - dt)
	match b.state:
		SimBall.State.CARRIED:
			if b.carrier != null:
				b.pos = b.carrier.pos
			b.carried_for += dt
			b.vel = Vector2.ZERO
		SimBall.State.FREE:
			b.vel = BallPhysics.ground_friction_step(b.vel, dt)
			b.pos += b.vel * dt
		SimBall.State.FLYING:
			b.air_time += dt
			b.vel += b.drift() * dt
			b.pos += b.vel * dt
			b.vertical_speed -= BallPhysics.GRAVITY * dt
			b.height += b.vertical_speed * dt
			if b.height <= 0.0:
				b.height = 0.0
				b.vertical_speed = 0.0
				b.state = SimBall.State.FREE


func _can_pick_up(p: SimPlayer) -> bool:
	var is_kept_off := p.team == _st.ball.kickout_team \
			and not (_high_ball != null and KickoutRules.is_out(p.team, _high_ball.spot))
	return not p.is_carrying and not is_kept_off and p.stun_timer <= 0.0 and p.block_time <= 0.0 \
			and p.down_time <= 0.0 and p.fumble_time <= 0.0


## The contest for a high ball (mirrors match_scene._update_high_ball).
func _update_high_ball() -> void:
	var b := _st.ball
	if b.state == SimBall.State.CARRIED:
		_high_ball = null
		_flight_judged = false
		return
	if _high_ball == null:
		if b.state == SimBall.State.FREE:
			_flight_judged = false
		if b.state == SimBall.State.FREE or _flight_judged:
			return
		_flight_judged = true
		var teams := PackedInt32Array()
		var reaches := PackedFloat32Array()
		for p in _st.players:
			teams.append(p.team)
			reaches.append(HighBall.reach_of(Appearance.look_of(p.data).height, Trademarks.jump(p.data) * p.ability)
					if p.data != null else 0.0)
		_high_ball = HighBall.begin(b.pos, b.vel, b.drift(), b.height, b.vertical_speed, teams, reaches, _st.rng)
		if _high_ball == null:
			return
		var is_short := _kickout_team != -1 and not KickoutRules.is_mark(_kickout_team, _high_ball.spot)
		for p in _st.players:
			p.goes_up = HighBall.goes_up(p.pos.distance_to(_high_ball.spot), AIPlayer.CHASE_SPEED * _pace_mult(p),
					_high_ball.time_left, is_short)
	var landed := b.state == SimBall.State.FREE
	if landed and b.pos.distance_to(_high_ball.spot) > HighBall.CONTEST_RANGE:
		_high_ball = null
		return
	_high_ball.follow(b.height, b.vertical_speed)
	if not landed and not _high_ball.is_open():
		return
	var positions := PackedVector2Array()
	var able := PackedInt32Array()
	for p in _st.players:
		positions.append(p.pos)
		if _can_pick_up(p):
			able.append(p.index)
	_high_ball.ai_presses(able, positions)
	_settle_high_ball(landed, _high_ball.settle(landed, able, positions, _st.rng), positions)


func _settle_high_ball(landed: bool, result: Dictionary, positions: PackedVector2Array) -> void:
	var outcome: HighBall.Outcome = result["outcome"]
	if outcome == HighBall.Outcome.NONE and not landed:
		return
	var contest := _high_ball
	_high_ball = null
	var index: int = result["player"]
	for p in _st.players:
		if p.index != index and contest.has_pressed(p.index) and contest.is_contested(p.team, positions):
			p.fumble_time = HighBall.FUMBLE_TIME
	if index == -1:
		return
	var winner := _st.players[index]
	if outcome == HighBall.Outcome.CATCH:
		for p in _st.players:
			if p.team != winner.team and contest.has_pressed(p.index) and contest.in_reach(p.pos):
				p.cancel_kick()
				p.stun_timer = maxf(p.stun_timer, HighBall.BEATEN_TIME)
		winner.stats.catches += 1
	if outcome == HighBall.Outcome.CATCH or outcome == HighBall.Outcome.POSITION:
		_pick_up(winner)
		return
	var b := _st.ball
	_kickout_team = -1   # only a catch can be a mark
	winner.fumble_time = HighBall.FUMBLE_TIME
	b.last_touch_team = winner.team
	if outcome == HighBall.Outcome.PUNCH:
		var gap := contest.punch_target(index, winner.attack_dir, positions) - winner.pos
		b.pos = winner.pos
		_recorder.passed(winner.stats)
		_launch_hand_pass(gap.normalized(), BallPhysics.hand_pass_power_for_distance(gap.length()))
		return
	b.state = SimBall.State.FREE
	b.vel = contest.break_direction(_st.rng) * HighBall.BREAK_SPEED
	b.height = 0.0
	b.vertical_speed = 0.0
	b.shooter = null
	b.intended_receiver = null
	b.skid_time = HighBall.BREAK_SKID


## An opponent in the way of a flat pass cuts it out (mirrors match_scene._check_pass_cut).
func _check_pass_cut(from: Vector2) -> void:
	var b := _st.ball
	if b.state != SimBall.State.FLYING or not b.is_flat_pass or b.kickout_team != -1:
		return
	var opponents: Array[SimPlayer] = []
	var places := PackedVector2Array()
	var mates := PackedVector2Array()
	for p in _st.players:
		if not _can_pick_up(p):
			continue
		if p.team == b.last_touch_team:
			mates.append(p.pos)
		else:
			opponents.append(p)
			places.append(p.pos)
	var by := PassCut.cut_by(places, mates, b.struck_from, from, b.pos, b.is_kicked)
	if by == -1:
		return
	if PassCut.is_caught(places[by], from, b.pos):
		_pick_up(opponents[by])
		return
	b.state = SimBall.State.FREE
	b.vel *= PassCut.DEFLECT_PACE
	b.height = 0.0
	b.vertical_speed = 0.0
	b.skid_time = PassCut.DEFLECT_SKID
	b.last_touch_team = opponents[by].team
	b.intended_receiver = null
	_advanced_mark.cancel()


## A loose ball is gathered by the nearest eligible player within pick-up range.
func _resolve_pickups() -> void:
	var b := _st.ball
	if b.state != SimBall.State.FREE or b.skid_time > 0.0:
		return
	var taker: SimPlayer = null
	var best := AIPlayer.PICK_RADIUS
	for p in _acting:
		if not _can_pick_up(p):
			continue
		var d := p.pos.distance_to(b.pos)
		if d < best:
			best = d
			taker = p
	if taker != null:
		_pick_up(taker)


func _pick_up(p: SimPlayer) -> void:
	_recorder.gathered(p.stats, p.pos.x * p.attack_dir.x)
	_st.ball.kickout_team = -1
	p.is_carrying      = true
	p.steps_taken      = 0.0
	p.has_bounced      = false
	p.carry_timer      = 0.0
	p.pressured_for    = 0.0
	p.weighed_two      = false
	p.weighed_long     = false
	p.bold             = -1.0
	p.cancel_kick()
	p.tackle_immunity  = AIPlayer.TACKLE_IMMUNITY
	p.stuck_timer      = 0.0
	p.stuck_anchor     = p.pos
	var b := _st.ball
	b.state   = SimBall.State.CARRIED
	b.carrier = p
	b.carried_for = 0.0
	b.skid_time = 0.0
	b.shooter = null
	b.intended_receiver = null
	b.height  = 0.0
	b.vertical_speed = 0.0
	b.vel     = Vector2.ZERO
	b.last_touch_team = p.team


# ── AI tackling (mirrors match_scene._ai_tackles / _ai_attempt_tackle) ────────────--

func _ai_tackles() -> void:
	var victim := _st.current_carrier()
	if victim == null or victim.tackle_immunity > 0.0:
		return
	for t in _st.enemies_of(victim):
		var d := t as SimPlayer
		if not _can_tackle(d):
			continue
		if d.pos.distance_to(victim.pos) > TACKLE_REACH:
			continue
		if _st.rng.randf() > Referee.AI_TACKLE_CHANCE:
			continue
		_ai_attempt_tackle(d, victim)
		return


func _can_tackle(p: SimPlayer) -> bool:
	return not p.is_carrying and p.down_time <= 0.0 and p.stun_timer <= 0.0 and p.tackle_cd <= 0.0 and p.block_time <= 0.0 \
			and p.engage_time >= AIPlayer.TACKLE_ENGAGE_TIME


func _ai_attempt_tackle(defender: SimPlayer, victim: SimPlayer) -> void:
	var roll := _st.rng.randf()
	var skill := Referee.tackle_contest(defender.data, victim.data, defender.ability, victim.ability) \
			* _tactics(defender).tackle_bite
	var perfect := Referee.AI_PERFECT_CHANCE * skill
	var success := minf(Referee.AI_SUCCESS_CHANCE * skill, 1.0)
	if roll < perfect:
		_steal(defender, victim)
	elif roll < success:
		_knock_loose(defender, victim)
	else:
		var is_behind := not _legal_tackle_angle(defender, victim)
		var is_through := Discipline.is_through(victim.pos, victim.goal_centre, _st.outfield_enemy_positions(victim))
		if _st.rng.randf() < Discipline.foul_chance(is_behind, is_through, _tactics(defender).tackle_bite):
			defender.tackle_cd = AIPlayer.TACKLE_COOLDOWN
			defender.stats.fouls += 1
			var squad := _st.squads[defender.team]
			squad.book(defender.jersey - 1, Discipline.card_for(is_behind, is_through or Referee.in_large_square(
					victim.pos, victim.attack_dir.x), squad.roll()), _recorder)
			_on_tackle_foul(victim.team, victim.pos)
		else:
			_miss_tackle(defender)


func _steal(defender: SimPlayer, victim: SimPlayer) -> void:
	_recorder.tackled(defender.stats, victim.stats)
	_drop_carry(victim)
	victim.stun_timer = maxf(victim.stun_timer, AIPlayer.STUN_LOSE_BALL)
	_pick_up(defender)
	defender.tackle_cd = AIPlayer.TACKLE_COOLDOWN


func _knock_loose(defender: SimPlayer, victim: SimPlayer) -> void:
	_recorder.tackled(defender.stats, victim.stats)
	_drop_carry(victim)
	victim.stun_timer = maxf(victim.stun_timer, AIPlayer.STUN_KNOCK_LOOSE)
	var b := _st.ball
	b.carrier = null
	b.state   = SimBall.State.FREE
	b.vel     = TackleRules.spill_direction(defender.pos, victim.pos, _st.rng) * TackleRules.SPILL_SPEED
	b.height  = 0.0
	b.vertical_speed = 0.0
	b.skid_time = TackleRules.SKID_TIME
	defender.stun_timer = maxf(defender.stun_timer, TackleRules.OFF_BALANCE_TIME)
	defender.tackle_cd = AIPlayer.TACKLE_COOLDOWN


func _miss_tackle(defender: SimPlayer) -> void:
	defender.stun_timer = maxf(defender.stun_timer, AIPlayer.STUN_MISS)
	defender.tackle_cd  = AIPlayer.TACKLE_CD_MISS


## Drop possession without any award (the carry-state half of a tackle outcome).
func _drop_carry(p: SimPlayer) -> void:
	p.cancel_kick()
	p.is_carrying = false
	p.carry_timer = 0.0
	p.steps_taken = 0.0


func _legal_tackle_angle(tackler: SimPlayer, victim: SimPlayer) -> bool:
	return not TackleRules.is_from_behind(TackleRules.degrees_off(victim.facing, tackler.pos - victim.pos))


func _enemy_carrier_of(p: SimPlayer) -> SimPlayer:
	var c := _st.ball.carrier
	return c if c != null and c.team != p.team else null


# ── Blocking kicks (mirrors match_scene._update_blocks and _check_shot_block) ──────--

var _blocks := BlockRules.new()
## Kicks charged down so far, for tuning and tests.
var kicks_blocked := 0

func _update_blocks(dt: float) -> void:
	var kicker := _st.ball.carrier
	if kicker == null or kicker.kick == &"":
		_blocks.forget()
		return
	var to := kicker.kick_target.pos if kicker.kick == KickForecast.KICK_PASS and kicker.kick_target != null \
			else kicker.goal_centre
	var defenders := _st.roster(1 - kicker.team)
	var able := PackedInt32Array()
	for i in range(1, defenders.size()):   # not the keeper
		var p := defenders[i]
		if p.stun_timer <= 0.0 and p.tackle_cd <= 0.0 and p.block_time <= 0.0 \
				and BlockRules.is_placed(kicker.pos, kicker.pos.direction_to(to), p.pos):
			able.append(i)
	for i in _blocks.ai_goes(able, KickPower.charge_time(kicker.kick_power) - kicker.kick_time, 1.0, _st.rng, dt):
		var p := defenders[i]
		p.facing     = p.pos.direction_to(kicker.pos)
		p.vel        = p.facing * BlockRules.LUNGE
		p.block_time = BlockRules.ACTIVE
		p.dash_time  = 0.0


func _check_shot_block(from: Vector2) -> void:
	var b := _st.ball
	if b.state != SimBall.State.FLYING or not b.is_kicked or b.kickout_team != -1 or b.air_time > BlockRules.AIR_TIME:
		return
	var blocker: SimPlayer = null
	for p in _st.players:
		if p.block_time > 0.0 and p.team != b.last_touch_team \
				and BlockRules.stops(p.pos, from, b.pos, b.height, b.air_time) \
				and (blocker == null or p.pos.distance_to(from) < blocker.pos.distance_to(from)):
			blocker = p
	if blocker == null:
		return
	kicks_blocked += 1
	blocker.block_time = 0.0
	if b.kicker != null:
		b.kicker.stun_timer = maxf(b.kicker.stun_timer, BlockRules.KICKER_STUN)
		b.kicker = null
	blocker.stats.interceptions += 1
	b.vel = BlockRules.spill(b.vel, _st.rng)
	b.curl = Vector2.ZERO
	b.state = SimBall.State.FREE
	b.is_goal_attempt = false
	b.shooter = null
	b.intended_receiver = null
	b.is_two = false
	b.last_touch_team = blocker.team
	b.height = 0.0
	b.vertical_speed = 0.0
	b.skid_time = BlockRules.SKID_TIME
	_high_ball = null
	_advanced_mark.cancel()


# ── Kickout mark (mirrors match_scene._check_mark) ────────────────────────────────--

## The first clean catch of a kickout around midfield by the kicking team wins a free.
## Returns true if one was awarded.
func _check_mark() -> bool:
	var catcher := _st.ball.carrier
	if catcher == null:
		_advanced_mark.advance(FIXED_DT, _st.ball.state == SimBall.State.FREE)
	elif _advanced_mark.gathered(catcher.team, catcher.pos) and not catcher.is_keeper:
		_award_free(catcher.team, catcher.pos)
		_sp_goes = false
		_sp_is_mark = true
		return true
	if _kickout_team == -1 or catcher == null:
		return false
	var team := _kickout_team
	_kickout_team = -1
	if catcher.team != team or catcher.is_keeper or not KickoutRules.is_mark(team, catcher.pos):
		return false
	_award_free(team, catcher.pos)
	return true


# ── Goalkeeper save (mirrors match_scene._check_keeper_save) ──────────────────────--

func _check_keeper_save(prev: Vector2) -> void:
	var b := _st.ball
	if b.state != SimBall.State.FLYING or b.shooter == null:
		_save_rolled = false
		return
	if _save_rolled:
		return
	var goal_x := signf(b.vel.x) * PitchGeometry.HALF_LENGTH
	var keeper := _st.roster(0 if goal_x < 0.0 else 1)[0]
	if keeper.team == b.shooter.team or not Goalkeeping.is_on_target(prev, b.vel, b.height,
			b.vertical_speed, b.drift(), goal_x, false) \
			or not Goalkeeping.is_in_reach_up(b.height, Goalkeeping.is_on_target(prev, b.vel, b.height,
					b.vertical_speed, b.drift(), goal_x, true)):
		return
	var gap := Goalkeeping.passing_gap(keeper.pos, prev, b.pos)
	if gap == INF:
		return
	_save_rolled = true
	var is_diving := keeper.down_time > 0.0
	if gap > KEEPER_MARGIN + Goalkeeping.reach(keeper.data.tackling * keeper.ability if keeper.data != null else 50.0,
			Goalkeeping.DIVE_DOWN - keeper.down_time + FIXED_DT * 0.5 if is_diving else -1.0,
			Goalkeeping.is_behind(keeper.pos, prev, keeper.vel)):
		return   # beaten — runs on to scoring
	keeper.stats.saves += 1
	b.is_goal_attempt = false
	if Goalkeeping.is_held(gap, is_diving):
		_pick_up(keeper)
		if is_diving:   # AIPlayer.smother()
			keeper.vel = Vector2.ZERO
			keeper.down_time = Goalkeeping.HOLD_DOWN
			keeper.tackle_immunity = Goalkeeping.HOLD_DOWN + AIPlayer.TACKLE_IMMUNITY
		b.pos = keeper.pos
		return
	b.pos = prev
	b.vel = Goalkeeping.parry(keeper.pos, prev, goal_x, is_diving)
	b.shooter = null
	b.height  = 0.0
	b.vertical_speed = 0.0
	b.last_touch_team = keeper.team


# ── Scoring (mirrors match_scene._check_scoring; verdict from Referee) ────────────--

## Judge the ball's swept path prev→cur for a score. Returns true if a score was
## registered (and the restart awarded), so the caller skips the out-of-bounds check.
func _check_scoring(prev: Vector2, prev_h: float) -> bool:
	var b := _st.ball
	if b.shooter == null:
		return false
	var verdict := Referee.scoring_verdict(prev, prev_h, b.pos, b.height)
	if not verdict["scored"]:
		return false
	var attacking: int = verdict["attacking"]
	var is_goal: bool = verdict["is_goal"]
	if is_goal and _square_ball(attacking):
		_award_square_ball(Referee.other_team(attacking))
		return true
	_apply_score(attacking, is_goal, b.shooter)
	return true


func _apply_score(attacking: int, is_goal: bool, scorer: SimPlayer) -> void:
	var points := 2 if _st.ball.is_two else 1
	if attacking == 0:
		if is_goal: _st.home_goals += 1
		else: _st.home_points += points
	else:
		if is_goal: _st.away_goals += 1
		else: _st.away_points += points
	_recorder.scored(scorer.stats, is_goal, _st.ball.is_two)
	_award_kickout(Referee.other_team(attacking))


## A square ball (mirrors match_scene._square_ball).
func _square_ball(attacking_team: int) -> bool:
	if not _st.ball.from_set_piece:
		return false
	var s := signf(Referee.attack_goal_x(attacking_team))
	for t in _st.roster(attacking_team):
		if t != _st.ball.shooter and Referee.in_small_square((t as SimPlayer).pos, s):
			return true
	return false


# ── Out of bounds (mirrors match_scene._check_out_of_bounds) ──────────────────────--

func _check_out_of_bounds() -> void:
	var b := _st.ball
	var carried := b.state == SimBall.State.CARRIED
	var bp: Vector2
	if carried:
		if b.carrier == null:
			return
		bp = b.carrier.pos
	else:
		bp = b.pos

	if absf(bp.y) > PitchGeometry.HALF_WIDTH:
		var spot := Vector2(clampf(bp.x, -PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_LENGTH),
				signf(bp.y) * PitchGeometry.HALF_WIDTH)
		_award_sideline(Referee.other_team(b.last_touch_team), spot)
		return

	if absf(bp.x) >= PitchGeometry.HALF_LENGTH:
		var end_sign := signf(bp.x)
		var defending := 1 if end_sign > 0 else 0
		var attacking := Referee.other_team(defending)
		if b.last_touch_team == defending:
			_award_45(attacking, end_sign, bp.y)   # defender put it over their own end line
		else:
			_award_kickout(defending)               # wide shot / loose ball over the end line


# ── Referee awards → set pieces ───────────────────────────────────────────────────--

## The played match looks for an advantage first (FoulAdvantage). Here a foul is always a free
## or penalty at once, which is what most of them come to.
func _on_tackle_foul(fouled_team: int, pos: Vector2) -> void:
	var attack_sign := signf(Referee.attack_goal_x(fouled_team))
	if Referee.in_large_square(pos, attack_sign):
		_award_penalty(fouled_team)
	else:
		_award_free(fouled_team, pos)


func _award_free(team: int, pos: Vector2) -> void:
	var spot := Referee.clamp_to_pitch(pos)
	_begin_set_piece(spot, _nearest_player(team, spot), false)
	_maybe_solo_and_go()


func _award_penalty(team: int) -> void:
	var goal_x := Referee.attack_goal_x(team)
	var spot := Vector2(goal_x - signf(goal_x) * Referee.PENALTY_DIST, 0.0)
	_begin_set_piece(spot, _nearest_player(team, spot), false)
	_sp_is_penalty = true
	_clear_for_penalty()


func _award_45(team: int, end_sign: float, y: float) -> void:
	var spot := Vector2(end_sign * Referee.FORTY_FIVE_X,
			clampf(y, -PitchGeometry.HALF_WIDTH + 40.0, PitchGeometry.HALF_WIDTH - 40.0))
	_begin_set_piece(spot, _nearest_player(team, spot), false)
	_sp_is_45 = true


func _award_sideline(team: int, spot: Vector2) -> void:
	_begin_set_piece(spot, _nearest_player(team, spot), false)


func _award_kickout(team: int) -> void:
	var keeper := _st.roster(team)[0]
	_begin_set_piece(KickoutRules.spot(team), keeper, true)
	_st.ball.kickout_team = team
	_recorder.kickout(team)
	_kickout_team = team   # after the set-piece call, which clears any pending mark


func _award_square_ball(defending_team: int) -> void:
	var s := signf(Referee.defend_goal_x(defending_team))
	var spot := Vector2(s * KickoutRules.SPOT_X, 0.0)
	_begin_set_piece(spot, _nearest_player(defending_team, spot), false)
	_maybe_solo_and_go()


## Mirrors match_scene._award_set_piece.
func _maybe_solo_and_go() -> void:
	_sp_goes = not _sp_taker.is_keeper \
			and SoloAndGo.is_on(_sp_taker.team, _sp_taker.pos, _st.enemy_positions(_sp_taker)) \
			and _st.rng.randf() < SoloAndGo.CHANCE
	if _sp_goes:
		_sp_timer = SoloAndGo.AI_WAIT


func _nearest_player(team: int, spot: Vector2) -> SimPlayer:
	var best: SimPlayer = _st.roster(team)[0]
	var best_d := INF
	for t in _st.roster(team):
		var p := t as SimPlayer
		var d := p.pos.distance_to(spot)
		if d < best_d:
			best_d = d
			best = p
	return best


# ── Set-piece framework (a slimmed match_scene._award_set_piece / _tick_set_piece) --
# No HUD/countdown: the ball is placed with the taker, opponents stand back, and after a
# short delay the AI taker kicks. Everyone else keeps moving (and making runs) but cannot
# win the ball until it is released. Enough fidelity for a believable restart.

func _begin_set_piece(spot: Vector2, taker: SimPlayer, reset_home: bool) -> void:
	_play     = Play.SET_PIECE
	_sp_timer = AI_SET_PIECE_DELAY + _st.rng.randf_range(0.0, AI_SET_PIECE_VARIES)
	_sp_time  = 0.0
	_sp_is_45 = false
	_sp_is_penalty = false
	_sp_goes  = false
	_sp_is_mark = false
	_advanced_mark.cancel()
	_sp_goes_long = _st.rng.randf() < _st.tactics_for(taker.team).long_kickouts
	_sp_taker = taker
	_kickout_team = -1
	_st.ball.kickout_team = -1
	_recorder.ball_dead()
	_make_changes()
	if taker not in _st.players:
		taker = _nearest_player(taker.team, spot)
		_sp_taker = taker
	_high_ball = null
	_flight_judged = false
	for t in _st.players:
		var p := t as SimPlayer
		p.is_carrying    = false
		p.is_ball_chaser = false
	if reset_home:
		for t in _st.players:
			var p := t as SimPlayer
			p.pos = p.home_position
			p.vel = Vector2.ZERO
			p.dash_time = 0.0
			p.down_time = 0.0
			p.has_target = false
	taker.pos = spot
	_give_ball_to(taker, spot)
	_push_opponents_back(taker.team, spot)
	_begin_restart_runs(reset_home)


## Set both teams moving for the set piece (mirrors match_scene._begin_restart_runs).
func _begin_restart_runs(is_kickout: bool) -> void:
	var team := _sp_taker.team
	_possession_team = team
	_possession_age  = maxf(_st.tactics_for(0).counter_window, _st.tactics_for(1).counter_window)
	var positions: Array[Vector2] = []
	var busy: Array[int] = [_sp_taker.jersey]
	for p: SimPlayer in _st.everyone[team]:
		positions.append(p.pos)
		if p.down_time > 0.0 or not _st.squads[team].is_on(p.jersey - 1):
			busy.append(p.jersey)
	_restart_runs = RestartRuns.begin(is_kickout, _st.tactics_for(team), team, _sp_taker.pos,
			positions, busy)
	for t in _st.players:
		(t as SimPlayer).has_target = false


func _tick_set_piece(dt: float) -> void:
	_sp_timer -= dt
	_sp_time  += dt
	if _sp_taker == null:
		_play = Play.LIVE
		return
	if _sp_taker.is_carrying:
		_st.ball.pos = _sp_taker.pos
	_update_possession_age(dt)
	_keep_halves()
	_restart_runs.advance(dt, true)
	# Everyone but the taker may move and set up; opponents are held at the retreat line.
	for p in _acting:
		if p != _sp_taker:
			_player_tick(p, dt)
	_resolve_player_collisions()
	_push_opponents_back(_sp_taker.team, _sp_taker.pos)
	if _sp_timer <= 0.0:
		if _sp_goes:
			_sp_taker.tackle_immunity = AIPlayer.TACKLE_IMMUNITY
			_sp_taker = null
			_play = Play.LIVE
			return
		if _sp_is_mark:
			_ai_shoot(_sp_taker, false)
		elif _sp_taker.is_carrying:
			_take_set_piece(_sp_taker, _sp_time >= AI_SET_PIECE_LIMIT)
		if _sp_taker.is_carrying:
			return   # nobody is free yet
		_sp_taker = null
		_play = Play.LIVE


func _give_ball_to(taker: SimPlayer, spot: Vector2) -> void:
	for t in _st.players:
		var p := t as SimPlayer
		p.is_carrying = false
		p.steps_taken = 0.0
		p.carry_timer = 0.0
	taker.is_carrying     = true
	taker.has_bounced     = false
	taker.tackle_immunity = AIPlayer.TACKLE_IMMUNITY
	var b := _st.ball
	b.pos     = spot
	b.state   = SimBall.State.CARRIED
	b.carrier = taker
	b.carried_for = 0.0
	b.shooter = null
	b.height  = 0.0
	b.vertical_speed = 0.0
	b.vel     = Vector2.ZERO
	b.last_touch_team = taker.team


func _push_opponents_back(taker_team: int, spot: Vector2) -> void:
	var retreat := Referee.SET_PIECE_RETREAT
	for t in _st.roster(Referee.other_team(taker_team)):
		var p := t as SimPlayer
		var off := p.pos - spot
		var d := off.length()
		if d < retreat and not (_sp_is_penalty and p.is_keeper):
			var dir := off.normalized() if d > 0.01 else Vector2.UP
			p.pos = Referee.clamp_to_pitch(spot + dir * retreat)
	if _sp_is_penalty:
		_clear_for_penalty()


## Mirrors match_scene._clear_for_penalty.
func _clear_for_penalty() -> void:
	var end_sign := signf(Referee.attack_goal_x(_sp_taker.team))
	for t in _st.players:
		var p := t as SimPlayer
		if p.is_keeper and p.team != _sp_taker.team:
			p.pos = Vector2(end_sign * (PitchGeometry.HALF_LENGTH - Goalkeeping.GUARD_MIN_X),
					clampf(p.pos.y, -PitchGeometry.GOAL_HW, PitchGeometry.GOAL_HW))
		elif p != _sp_taker:
			p.pos = Referee.clear_of_penalty(p.pos, end_sign)


# ── Half-time / restart ───────────────────────────────────────────────────────────

func _reset_to_centre() -> void:
	_recorder.ball_dead()
	_make_changes()
	_high_ball = null
	for t in _st.players:
		var p := t as SimPlayer
		_reset_player(p)
	var b := _st.ball
	b.carrier = null
	b.state   = SimBall.State.FREE
	b.vel     = Vector2.ZERO
	b.pos     = Vector2.ZERO
	b.height  = 0.0
	b.vertical_speed = 0.0
	b.last_touch_team = -1
	b.shooter = null
	b.intended_receiver = null
	b.is_goal_attempt = false
	b.curl = Vector2.ZERO
	b.kickout_team = -1
	_kickout_team = -1
	_advanced_mark.cancel()
	_restart_runs = null
	_play = Play.LIVE
	_sp_taker = null
	_throw_in()


## Start a half (mirrors match_scene._throw_in).
func _throw_in() -> void:
	for team in 2:
		var roster := _st.roster(team)
		var homes := PackedVector2Array()
		for p: SimPlayer in roster:
			homes.append(p.home_position)
		var picked := ThrowIn.pick(homes)
		(roster[picked.x] as SimPlayer).pos = ThrowIn.contest_spot(team)
		(roster[picked.y] as SimPlayer).pos = ThrowIn.wait_spot(team)
	_st.ball.state          = SimBall.State.FLYING
	_st.ball.vel            = ThrowIn.velocity(_st.ball.wind)
	_st.ball.height         = ThrowIn.HEIGHT
	_st.ball.vertical_speed = ThrowIn.SPEED
	_st.ball.is_flat_pass   = false
	_flight_judged          = false
	_throwing_in            = true


## Send a player back to its formation spot with every transient timer cleared (mirrors
## AIPlayer.reset_for_restart).
func _reset_player(p: SimPlayer) -> void:
	p.pos = p.home_position
	p.vel = Vector2.ZERO
	p.facing = p.attack_dir
	p.is_carrying = false
	p.is_ball_chaser = false
	p.is_press_support = false
	p.steps_taken = 0.0
	p.has_bounced = false
	p.carry_timer = 0.0
	p.stuck_timer = 0.0
	p.stuck_anchor = p.home_position
	p.stun_timer = 0.0
	p.fumble_time = 0.0
	p.block_time = 0.0
	p.down_time = 0.0
	p.shot_seen = 0.0
	p.tackle_cd = 0.0
	p.tackle_immunity = 0.0
	p.engage_time = 0.0
	p.dash_time = 0.0
	p.dash_cd = 0.0
	p.pass_cd = 0.0
	p.solo_slow = 0.0
	p.link.stop()
	p.call_wait = 0.0
	p.stamina = 1.0
	p.has_target = false


# ── Attribute scaling (mirrors AIPlayer._attr_mult / _pace_mult) ──--

func _attr_mult(value: float, spread: float) -> float:
	return 1.0 + (clampf(value, 0.0, 100.0) - 50.0) / 50.0 * spread


func _pace_mult(p: SimPlayer) -> float:
	return _attr_mult(p.data.pace * p.ability if p.data != null else 50.0, AIPlayer.PACE_SPREAD) \
			* (Discipline.LIMP if p.is_hurt else 1.0)


func _run_speed(p: SimPlayer) -> float:
	return AIPlayer.WALK_SPEED * _pace_mult(p)


func _carry_speed(p: SimPlayer) -> float:
	return (AIPlayer.SOLO_SLOW_SPEED if p.solo_slow > 0.0 else AIPlayer.WALK_SPEED) * _pace_mult(p)


func _chase_speed(p: SimPlayer) -> float:
	var b := _st.ball
	if b.state == SimBall.State.CARRIED and b.carrier != null and b.carrier.team != p.team:
		return lerpf(AIPlayer.PRESS_SPEED, AIPlayer.WALK_SPEED, AIBrain.danger(b.carrier.pos,
				Vector2(-p.goal_centre.x, 0.0))) * _pace_mult(p)
	return AIPlayer.CHASE_SPEED * _pace_mult(p)


func _tactics(p: SimPlayer) -> TacticsData:
	return _st.tactics_for(p.team)


# ── Result ──────────────────────────────────────────────────────────────────────--

func _build_result() -> Dictionary:
	return MatchEnding.note({
		"home_score": {"goals": _st.home_goals, "points": _st.home_points},
		"away_score": {"goals": _st.away_goals, "points": _st.away_points},
		"report": _recorder.up_to_date(_st.home_goals * 3 + _st.home_points,
				_st.away_goals * 3 + _st.away_points, _st.squads),
	}, _st.half, _penalties)
