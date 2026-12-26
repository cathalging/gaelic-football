extends Node2D
## Match scene root — 15 v 15 with a match clock and player switching.
##
## Team A (home, blue) attacks toward +x.  Team B (away, red) attacks toward −x.
## The human controls one Team A player and can switch to the nearest teammate.
## All other players on both teams are AI-driven (same state machine).

@onready var _ball: Ball = $Ball
@onready var _hud:  HUD  = $HUD

const HALF_LENGTH   := PitchGeometry.HALF_LENGTH   # single source of truth: PitchGeometry
const HALF_WIDTH    := PitchGeometry.HALF_WIDTH
const GOAL_HW       := PitchGeometry.GOAL_HW       # widened so low shots can score
const HALF_DURATION := 30.0 * 60.0  # 30 game-minutes in game-seconds

# Referee geometry (squares, 45 m line, penalty spot, set-piece retreat) and the
# scoring + keeper-save odds now live in systems/match/referee.gd (Referee) as pure,
# node-free rules the headless sim can reuse. Reference them as Referee.<NAME>.
# A player taking a set piece / kickout has no countdown — they take it in their
# own time. An AI taker instead waits this long before kicking, so the human gets
# a beat to read the restart and react rather than being caught by an instant kick.
const AI_SET_PIECE_DELAY := 1.5  # seconds an AI taker waits before kicking

# ── Play / set-piece state ──────────────────────────────────────────────────────
# LIVE      — open play.
# SET_PIECE — ball placed for a free/45/penalty/kickout/sideline, counting down.
# REPLAY    — slow-motion action replay of the last couple of seconds (after a goal).
# SETTLE    — brief post-point pause: players hold, the ball is left to sail through
#             the posts (the camera follows it) before the kickout is awarded, so a
#             point isn't whisked off the line the instant it crosses.
enum Play { LIVE, SET_PIECE, REPLAY, SETTLE }
var _play_state := Play.LIVE
var _sp_timer     := 0.0
var _sp_countdown := 0.0
var _sp_taker: AIPlayer = null
var _sp_label   := ""

# ── Score settle (post-point) ─────────────────────────────────────────────────--
## Seconds a point is left to sail on (real time) before the kickout is awarded.
const SCORE_SETTLE_TIME := 1.1
var _settle_timer        := 0.0
var _settle_kickout_team := 0

# ── Goal feel: screen shake + slow-motion replay ─────────────────────────────────
const GOAL_SHAKE     := 16.0    # camera shake magnitude (px) on a goal — see BroadcastCamera
const FOUL_SHAKE     := 6.0     # smaller jolt when a card is shown
const REPLAY_SECONDS := 2.0     # how much footage to replay after a goal
const REPLAY_SPEED   := 0.3     # 0.3× = slow motion
const REPLAY_FRAMES  := 130     # ring-buffer capacity (~2.1 s at 60 fps)

@onready var _camera: BroadcastCamera = $BroadcastCamera
@onready var _crowd_audio: Node = $CrowdAudio
@onready var _crowd: Node2D = $Crowd
var _kick_preview := KickPreview.new()

var _sfx: AudioStreamPlayer = null
const _SFX_WHISTLE  := "res://assets/audio/whistle.wav"
const _SFX_TACKLE   := "res://assets/audio/tackle.wav"
const _SFX_SAVE     := "res://assets/audio/save.wav"
const _SFX_BLOCK    := "res://assets/audio/block.wav"

# The TV-style broadcast camera (follow + screen-shake) lives in its own node now —
# see scenes/match/broadcast_camera.gd. match_scene wires the ball into it on spawn
# and requests jolts via _camera.add_shake().

# Replay ring buffer of per-frame snapshots and playback cursor.
var _replay_frames: Array = []
var _replay_pos := 0.0
var _replay_dt  := 0.016667
var _pending_kickout_team := 1

# Per-player score tally for the full-time top-scorers panel: AIPlayer → Vector2i(goals, points).
var _scorers: Dictionary = {}

# ── Advantage rule (Group C) ─────────────────────────────────────────────────────
# After a foul, play is allowed to continue for a window. If the fouled team keeps
# the ball they play on; if they lose it the free is pulled back to the foul spot.
const ADVANTAGE_TIME := 2.5
var _adv_active := false
var _adv_timer  := 0.0
var _adv_team   := -1
var _adv_pos    := Vector2.ZERO
var _adv_label  := ""

# ── The mark (Group C) ──────────────────────────────────────────────────────────
# A clean catch from a kickout that travels beyond the 45 m line wins a free (mark).
var _kickout_pending := false   # a kickout has been taken; the first gather resolves it
var _kickout_team    := 0       # the team that kicked it out

# ── Wind (Group C) ──────────────────────────────────────────────────────────────
const WIND_MAX := 64.0   # px/s² lateral push at full strength; set once per match

# ── Tackling ──────────────────────────────────────────────────────────────────--
# A defender presses `tackle` near a carrier. The human plays a quick timing
# minigame (a cursor sweeps a bar; strike in the centre); the AI rolls a seeded
# outcome. Perfect = clean steal, slightly off = ball knocked loose, miss =
# tackler stunned + long cooldown. A tackle from behind is always a foul.
const TACKLE_REACH        := 64.0   # px from carrier needed to start a tackle. Kept a
									# little above AIPlayer.TACKLE_ENGAGE_RADIUS so that
									# once the engagement ring is full you are always in
									# range to actually strike the tackle.
const CONTEST_DURATION    := 2.0    # seconds before an un-struck contest is a miss
const CONTEST_LEASH       := 84.0   # carrier breaks away if it gets this far off
const CONTEST_SWEEP_SPEED := 1.7    # cursor sweeps across the bar (cycles/sec, ping-pong)
const CONTEST_GOOD_HW     := 0.20   # half-width of the "good" (knock-loose) zone
const CONTEST_PERFECT_HW  := 0.07   # half-width of the "perfect" (clean steal) zone
const KNOCK_LOOSE_SPEED   := 360.0  # speed the ball spills at when knocked loose

# A foul is only the *extreme* edge of a mistimed strike — most mis-hits are just a
# failed tackle, so the game keeps flowing. Striking from behind the carrier widens
# the foul band a little (a behind tackle is riskier), but is still mostly a miss.
const CONTEST_FOUL_OFF       := 0.46  # |cursor-0.5| at/above this = foul (front/side)
const CONTEST_FOUL_OFF_BEHIND := 0.36 # …a bit easier to foul when tackling from behind

# AI tackle odds (per-frame commit chance and the outcome bands) now live in Referee
# (Referee.AI_TACKLE_CHANCE / AI_PERFECT_CHANCE / AI_SUCCESS_CHANCE / AI_FOUL_*), so the
# headless sim resolves tackles on the same numbers. Referenced as Referee.<NAME> below.

var _rng := RandomNumberGenerator.new()

# Live human tackle contest.
var _contest_active   := false
var _contest_cursor   := 0.0
var _contest_dir      := 1.0
var _contest_timer    := 0.0
var _contest_defender: AIPlayer = null
var _contest_victim:   AIPlayer = null

## Game-minutes elapsed per real second. 1.0 = real-time 30-minute halves;
## higher = faster. 8.0 → ~3m45s real per half (~7.5-minute match plus breaks).
const CLOCK_SPEED   := 8.0

var _home_goals  := 0
var _home_points := 0
var _away_goals  := 0
var _away_points := 0

var _match_time   := 0.0  # game-seconds elapsed this half
var _half         := 1
var _clock_frozen := false
var _halftime_pause := false  # true during the half-time interval — play is suspended

# ── Formation positions ────────────────────────────────────────────────────────
# Team A: home, attacks +x, defends left goal (x=−700).
# GK | 3 full backs | 3 half backs | 2 midfielders | 3 half fwds | 3 full fwds
const _TEAM_A_POSITIONS: Array = [
	Vector2(-820.0,    0.0),   # GK
	Vector2(-630.0, -220.0),   # Full back L
	Vector2(-630.0,    0.0),   # Full back C
	Vector2(-630.0,  220.0),   # Full back R
	Vector2(-375.0, -275.0),   # Half back L
	Vector2(-375.0,    0.0),   # Half back C
	Vector2(-375.0,  275.0),   # Half back R
	Vector2(-105.0, -140.0),   # Midfielder L  ← index 7, initially controlled
	Vector2(-105.0,  140.0),   # Midfielder R
	Vector2( 205.0, -275.0),   # Half forward L
	Vector2( 205.0,    0.0),   # Half forward C
	Vector2( 205.0,  275.0),   # Half forward R
	Vector2( 490.0, -180.0),   # Full forward L
	Vector2( 490.0,    0.0),   # Full forward C
	Vector2( 490.0,  180.0),   # Full forward R
]

# Team B: away, attacks −x, defends right goal (x=+700).
const _TEAM_B_POSITIONS: Array = [
	Vector2( 820.0,    0.0),   # GK
	Vector2( 630.0, -220.0),   # Full back L
	Vector2( 630.0,    0.0),   # Full back C
	Vector2( 630.0,  220.0),   # Full back R
	Vector2( 375.0, -275.0),   # Half back L
	Vector2( 375.0,    0.0),   # Half back C
	Vector2( 375.0,  275.0),   # Half back R
	Vector2( 105.0, -140.0),   # Midfielder L
	Vector2( 105.0,  140.0),   # Midfielder R
	Vector2(-205.0, -275.0),   # Half forward L
	Vector2(-205.0,    0.0),   # Half forward C
	Vector2(-205.0,  275.0),   # Half forward R
	Vector2(-490.0, -180.0),   # Full forward L
	Vector2(-490.0,    0.0),   # Full forward C
	Vector2(-490.0,  180.0),   # Full forward R
]

# Where each team's human seats start: outfield slots handed out in this order
# (midfielders, then half-forwards, then half-backs) — never the keeper.
const _HUMAN_START_SLOTS: Array[int] = [7, 8, 10, 9, 11, 5, 4, 6]

# Per-seat marker colours (and HUD accents), chosen to read clearly against both
# kits (blue / red) and each other. Seat i uses SEAT_COLORS[i].
const SEAT_COLORS: Array[Color] = [
	Color(0.20, 0.92, 0.95),   # P1 — cyan
	Color(1.00, 0.85, 0.15),   # P2 — yellow
	Color(0.95, 0.35, 0.85),   # P3 — magenta
	Color(0.55, 0.95, 0.35),   # P4 — lime
]

var _team_a: Array = []   # Array[AIPlayer]
var _team_b: Array = []   # Array[AIPlayer]

# One PlayerInput per human seat (built from GameManager.match_config), each
# driving the AIPlayer it controls. Empty = an all-AI exhibition. Seat 0 is the
# "primary" seat the shared HUD power bar / stamina readout follows.
var _slots: Array = []   # Array[PlayerInput]

# Turn-based give-and-go: the last human passer and their team. When a teammate
# next gathers the pass, control of the receiver is handed to a different human
# on that team (or back to the passer if they're the only human). Cleared once
# the handoff resolves. See _on_player_passed / _update_human_assignment.
var _last_pass_passer: AIPlayer = null
var _last_pass_team := -1

# Per-team tactics profiles. Quick Play uses the baseline default for both; career
# mode will later supply each club's own profile here. Passed to every AIPlayer on
# spawn so behaviour is driven by data, not baked constants.
var _tactics_a: TacticsData = TacticsData.new()
var _tactics_b: TacticsData = TacticsData.new()

# TeamPlanner phase clock. A possession change opens a short counter/recovery
# window, after which both sides settle into their normal attacking/defensive shape.
var _phase_possession_team := -1
var _phase_possession_age := 0.0

# The two clubs contesting this match (from GameManager.match_config). null in Quick
# Play with no career context — placeholder squads are synthesised (see _resolve_squad).
var _home_club: ClubData = null
var _away_club: ClubData = null
## Seed for this match's deterministic rolls (tackle/save outcomes, wind, shot
## spread). From MatchConfig.match_seed; 0 = the default Quick Play seed. Mixed into
## the sim RNGs so a given seed reproduces the match (see CLAUDE.md determinism).
var _match_seed := 0

# Player switching. switch_player takes the seat's teammate nearest the ball (or
# the opposition carrier), skipping any player another human already controls;
# repeated presses within SWITCH_CYCLE_TIME step out to the next-nearest. A
# right-stick flick instead grabs the nearest player in that direction. The cycle
# state lives per seat on the PlayerInput.
const SWITCH_CYCLE_TIME := 0.3
const RS_FLICK_ON  := 0.6       # right-stick magnitude that registers a flick
const RS_FLICK_OFF := 0.3       # must fall below this before another flick fires


func _ready() -> void:
	var cfg: MatchConfig = GameManager.match_config
	if cfg == null:
		cfg = MatchConfig.single_player()
	_home_club  = cfg.home_club
	_away_club  = cfg.away_club
	_match_seed = cfg.match_seed
	if _home_club != null and _away_club != null:
		_hud.set_team_names(_home_club.club_name, _away_club.club_name)

	_spawn_team(0, _TEAM_A_POSITIONS, _team_a, _resolve_squad(_home_club, 0))
	_spawn_team(1, _TEAM_B_POSITIONS, _team_b, _resolve_squad(_away_club, 1))

	for ai in _team_a:
		(ai as AIPlayer).enemies = _team_b
	for ai in _team_b:
		(ai as AIPlayer).enemies = _team_a
	_assign_marks()
	# Referee signals — both teams can commit steps fouls. Illegal-tackle fouls are
	# raised directly by the tackle resolution in this script (see _on_tackle_foul).
	for ai in _team_a + _team_b:
		(ai as AIPlayer).foul_committed.connect(_on_foul)
		(ai as AIPlayer).passed.connect(_on_player_passed)

	# Seeded RNG for AI tackle resolution — avoids global randf() so the live
	# scene stays reproducible from a fixed seed (see CLAUDE.md determinism rules).
	# The match seed is mixed in so different fixtures differ while a given seed
	# reproduces exactly; seed 0 (Quick Play) leaves the original constant unchanged.
	_rng.seed = 0x6AA11 ^ _match_seed

	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Master"
	add_child(_sfx)

	_setup_slots()

	add_child(_kick_preview)

	_setup_wind()

	_hud.update_score(0, 0, 0, 0)
	_hud.set_clock("H1  00:00")
	_hud.setup_minimap(_team_a, _team_b, _ball, HALF_LENGTH, HALF_WIDTH)

	# Wire the ball into the broadcast camera and snap it onto the projected ball so it
	# doesn't swoop in. The camera then drives its own follow + shake each frame.
	_camera.ball = _ball
	_camera.make_current()
	_camera.global_position = PitchProjection.ground(_ball.global_position)


func _play_sfx(path: String, vol_db: float = 0.0) -> void:
	if _sfx == null:
		return
	_sfx.stream = load(path)
	_sfx.volume_db = vol_db
	_sfx.play()


## Pick a steady match wind from the seeded RNG and tell the ball about it. Drawn
## once at kick-off so it's deterministic for the match.
func _setup_wind() -> void:
	var angle := _rng.randf_range(0.0, TAU)
	var strength := _rng.randf_range(0.4, 1.0) * WIND_MAX
	_ball.wind = Vector2.RIGHT.rotated(angle) * strength
	var dir_label := "→" if _ball.wind.x >= 0.0 else "←"
	_hud.show_event("Wind %s" % dir_label, 2.0)


func _unhandled_input(event: InputEvent) -> void:
	# Pause from any device returns to the menu. Per-seat switch and tackle are
	# polled per device in _poll_seat_actions so each player drives only their own.
	if event.is_action_pressed("pause"):
		GameManager.return_to_main_menu()


func _physics_process(delta: float) -> void:
	# Per-seat switch / tackle / flick — polled first so a tackle press can strike
	# an active contest (the handler gates itself by play state).
	_poll_seat_actions()
	if _play_state == Play.REPLAY:
		return
	if _play_state == Play.SETTLE:
		_tick_settle(delta)
		return
	if _play_state == Play.SET_PIECE:
		_tick_set_piece(delta)
		return
	if _halftime_pause:
		# The whole match is suspended during the interval (see _on_half_over).
		_update_hud_indicators()
		return
	if _contest_active:
		# The whole match is frozen for the tackle minigame — only the contest
		# advances, so the carrier can't run off with the ball before you strike.
		_tick_human_contest(delta)
		_update_hud_indicators()
		return
	_record_frame()
	_resolve_pickups()
	_update_team_phases(delta)
	_update_ball_chasers()
	_update_human_assignment()
	_ai_tackles()
	_check_shot_block(delta)
	_check_keeper_save()
	_check_scoring()
	if _play_state != Play.LIVE:
		return   # a score just fired (→ SETTLE / REPLAY); don't also run mark/OOB this frame
	_check_mark()
	_tick_advantage(delta)
	_check_out_of_bounds()
	_update_power_bar()
	_update_hud_indicators()


## Assign a shared phase to every player. This is deliberately central rather than
## every player inferring a phase from local distance, so a transition reads as a
## coordinated team movement and remains easy to reproduce in MatchRunner.
func _update_team_phases(delta: float) -> void:
	var possession := -1
	if _ball.carrier != null:
		possession = (_ball.carrier as AIPlayer).team
	# Only the other side winning the ball restarts the clock. A loose ball or a pass in
	# flight keeps it running, otherwise every completed pass would look like a turnover
	# and the attack would never settle.
	if possession != -1 and possession != _phase_possession_team:
		_phase_possession_team = possession
		_phase_possession_age = 0.0
	else:
		_phase_possession_age += delta
	for team_id in [0, 1]:
		var tactics := _tactics_a if team_id == 0 else _tactics_b
		var phase := TeamPlanner.phase_for(team_id, _phase_possession_team, _phase_possession_age,
				tactics.counter_window)
		var roster: Array = _team_a if team_id == 0 else _team_b
		for player in roster:
			(player as AIPlayer).team_phase = phase
			(player as AIPlayer).possession_age = _phase_possession_age


func _process(delta: float) -> void:
	_update_kick_preview()
	for s in _slots:
		var slot := s as PlayerInput
		slot.switch_timer = maxf(0.0, slot.switch_timer - delta)
	if _play_state == Play.REPLAY:
		_tick_replay(delta)
		return
	if _clock_frozen or _play_state == Play.SET_PIECE or _play_state == Play.SETTLE or _contest_active:
		return
	_match_time += delta * CLOCK_SPEED
	_update_clock_display()
	if _match_time >= HALF_DURATION:
		_on_half_over()


# ── Spawning ───────────────────────────────────────────────────────────────────

func _spawn_team(team_id: int, positions: Array, roster: Array, squad: Array) -> void:
	for i in positions.size():
		var pos: Vector2 = positions[i]
		var ai     := AIPlayer.new()
		ai.team    = team_id
		ai.jersey  = i + 1   # 1 = GK … 15 = full forward (see formation arrays)
		ai.is_keeper = i == 0   # roster index 0 is the goalkeeper
		ai.ball    = _ball
		ai.tactics = _tactics_a if team_id == 0 else _tactics_b
		ai.data    = squad[i] if i < squad.size() else null   # PlayerData → on-pitch quality
		ai.match_seed = _match_seed
		var shape  := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = AIPlayer.PLAYER_RADIUS
		shape.shape   = circle
		ai.add_child(shape)
		ai.global_position = pos
		ai.home_position   = pos
		add_child(ai)
		roster.append(ai)
	for ai in roster:
		(ai as AIPlayer).teammates = roster


## Build the 15-man squad (Array[PlayerData]) for a team, indexed to match the
## formation arrays: 0 = GK, 1–6 backs, 7–8 midfield, 9–14 forwards. A career match
## passes a ClubData whose squad supplies each player's attributes; Quick Play has no
## club, so we synthesise baseline players (every attribute 50). The AIPlayer
## attribute mapping treats 50 as "play exactly as the pre-attribute build did", so a
## placeholder squad reproduces today's feel — quality only matters once a career
## supplies real, varied squads. A partial club squad is padded with placeholders.
func _resolve_squad(club: ClubData, team_id: int) -> Array:
	var src: Array = club.squad if club != null else []
	var out: Array = []
	for i in _TEAM_A_POSITIONS.size():
		if i < src.size() and src[i] != null:
			out.append(src[i])
		else:
			var pd := PlayerData.new()
			pd.position     = _placeholder_position(i)
			pd.display_name = "%s %d" % ["Home" if team_id == 0 else "Away", i + 1]
			out.append(pd)
	return out


## The on-pitch position string for formation index `i` (see the formation arrays),
## used when synthesising a placeholder squad.
func _placeholder_position(i: int) -> String:
	if i == 0:
		return "GK"
	if i <= 6:
		return "DEF"
	if i <= 8:
		return "MID"
	return "FWD"


# ── Man-marking assignments ──────────────────────────────────────────────────────
# Pair each team's backs and midfielders (roster indices 1..8) with the opposing
# forward / midfielder they man-mark. Forwards (9..14) and the keeper (0) hold a
# zone, so the attacking unit stays high and stretches the defence. Mirror map:
# full backs↔full forwards, half backs↔half forwards, midfield↔midfield.
const _MARK_MIRROR := {1: 12, 2: 13, 3: 14, 4: 9, 5: 10, 6: 11, 7: 7, 8: 8}

func _assign_marks() -> void:
	for i in _MARK_MIRROR:
		var j: int = _MARK_MIRROR[i]
		(_team_a[i] as AIPlayer).mark_target = _team_b[j] as AIPlayer
		(_team_b[i] as AIPlayer).mark_target = _team_a[j] as AIPlayer


# ── Human seats & control ──────────────────────────────────────────────────────

## Build a PlayerInput per human seat from the active MatchConfig and hand each
## one a starting outfielder on its team. With no config (isolated testing) this
## falls back to a single keyboard seat on the home team.
func _setup_slots() -> void:
	var cfg: MatchConfig = GameManager.match_config
	if cfg == null:
		cfg = MatchConfig.single_player()
	var used := {0: 0, 1: 0}   # next start-slot index per team
	for i in cfg.slots.size():
		var slot_data: MatchPlayerSlot = cfg.slots[i]
		var pi := PlayerInput.new()
		pi.is_keyboard   = slot_data.is_keyboard
		pi.device        = slot_data.device_id
		pi.team          = slot_data.team
		pi.marker_color  = SEAT_COLORS[i % SEAT_COLORS.size()]
		pi.label         = "P%d" % (i + 1)
		add_child(pi)
		var roster: Array = _team_a if slot_data.team == 0 else _team_b
		var slot_idx: int = _HUMAN_START_SLOTS[used[slot_data.team] % _HUMAN_START_SLOTS.size()]
		used[slot_data.team] += 1
		_assign(pi, roster[slot_idx] as AIPlayer)
		_slots.append(pi)
	_hud.setup_player_hud(_slots)


## Human seats playing for `team`, in seat order.
func _humans_on(team: int) -> Array:
	var out: Array = []
	for s in _slots:
		if (s as PlayerInput).team == team:
			out.append(s)
	return out


## The seat currently controlling `player`, or null if it's AI-driven.
func _slot_controlling(player: AIPlayer) -> PlayerInput:
	for s in _slots:
		if (s as PlayerInput).controlled == player:
			return s as PlayerInput
	return null


## Hand `slot` control of `target`: release the seat's previous player back to AI,
## take the target off any other seat, and wire the new one. Dash refills so a
## switched-to player can immediately make a decisive break after winning the ball.
func _assign(slot: PlayerInput, target: AIPlayer) -> void:
	if target == null or slot.controlled == target:
		return
	if slot.controlled != null:
		var prev := slot.controlled as AIPlayer
		prev.is_human_controlled = false
		prev.is_selected         = false
		prev.input               = null
		prev.marker_color        = AIPlayer.C_MARKER
		prev.cancel_windup()
	var other := _slot_controlling(target)
	if other != null and other != slot:
		other.controlled = null   # _ensure_seats_assigned will re-seat it next frame
	target.is_human_controlled = true
	target.is_selected         = true
	target.input               = slot
	target.marker_color        = slot.marker_color
	target.refill_dash()
	slot.controlled = target


## Switching grabs the seat's teammate closest to the ball — or to the opposition
## carrier, if there is one — skipping anyone another human already controls.
## Repeated presses within SWITCH_CYCLE_TIME step out to the next-closest.
func _switch_player(slot: PlayerInput) -> void:
	if _play_state != Play.LIVE:
		return   # control stays put during set pieces, settles, replays and contests
	var ref_pos := _ball.global_position
	var carrier := _opponent_carrier_of(slot.team)
	if carrier:
		ref_pos = carrier.global_position

	# Keep cycling the same shortlist on rapid presses; rebuild once it lapses.
	if slot.switch_timer <= 0.0 or slot.switch_cycle.is_empty():
		slot.switch_cycle = _switch_shortlist(slot, ref_pos)
		slot.switch_index = 0
	elif not slot.switch_cycle.is_empty():
		slot.switch_index = (slot.switch_index + 1) % slot.switch_cycle.size()
	slot.switch_timer = SWITCH_CYCLE_TIME
	if slot.switch_index < slot.switch_cycle.size():
		_assign(slot, slot.switch_cycle[slot.switch_index])


## The carrier on the team opposing `team`, if any.
func _opponent_carrier_of(team: int) -> AIPlayer:
	for t in (_team_b if team == 0 else _team_a):
		if (t as AIPlayer).is_carrying:
			return t as AIPlayer
	return null


## The seat's outfielders nearest `ref_pos`, closest first — excluding the keeper,
## the seat's current player, and anyone another human already controls (no
## poaching another player's man).
func _switch_shortlist(slot: PlayerInput, ref_pos: Vector2) -> Array:
	var pool: Array = []
	for t in (_team_a if slot.team == 0 else _team_b):
		var ai := t as AIPlayer
		if ai == slot.controlled or ai.is_keeper:
			continue
		var owner := _slot_controlling(ai)
		if owner != null and owner != slot:
			continue   # held by another human — off-limits
		pool.append(ai)
	pool.sort_custom(func(a, b):
		return a.global_position.distance_to(ref_pos) < b.global_position.distance_to(ref_pos))
	return pool.slice(0, 3)


## Switch `slot` to the closest free teammate lying roughly in `dir` from the
## seat's current player (the right-stick flick).
func _switch_in_direction(slot: PlayerInput, dir: Vector2) -> void:
	if slot.controlled == null:
		return
	var origin := (slot.controlled as AIPlayer).global_position
	var best: AIPlayer = null
	var best_score := -INF
	for t in (_team_a if slot.team == 0 else _team_b):
		var ai := t as AIPlayer
		if ai == slot.controlled or ai.is_keeper:
			continue
		var owner := _slot_controlling(ai)
		if owner != null and owner != slot:
			continue
		var off := ai.global_position - origin
		var d := off.length()
		if d < 1.0:
			continue
		var align := off.normalized().dot(dir)
		if align < 0.35:
			continue   # must be roughly in the flicked direction
		var score := align * 1000.0 - d   # prefer well-aligned, then nearest
		if score > best_score:
			best_score = score
			best       = ai
	if best:
		_assign(slot, best)


## Read each joypad seat's right stick for a flick-to-switch (edge-triggered),
## and poll the switch / tackle buttons per seat. Tackle is handled in every play
## state (the handler gates itself); switching only while play is LIVE.
func _poll_seat_actions() -> void:
	for s in _slots:
		var slot := s as PlayerInput
		if slot.just_pressed("tackle"):
			_on_tackle_pressed(slot)
	if _play_state != Play.LIVE or _contest_active:
		return
	for s in _slots:
		var slot := s as PlayerInput
		if slot.just_pressed("switch_player"):
			_switch_player(slot)
		var dir := slot.flick(RS_FLICK_ON, RS_FLICK_OFF)
		if dir != Vector2.ZERO:
			_switch_in_direction(slot, dir)


## A human just completed a pass — remember the passer so the receiver can be
## handed to a different human on the team when they gather it (turn-based play).
func _on_player_passed(by: AIPlayer) -> void:
	_last_pass_passer = by
	_last_pass_team   = by.team


## Keep every team's carrier under human control where a human is available, and
## apply the turn-based handoff: on a completed pass, the receiver goes to a human
## other than the passer (or back to the passer if they are the only human). A
## carrier won loose / by a tackle goes to the nearest human on the team.
func _update_human_assignment() -> void:
	# If the opposition gathered the ball, the pending give-and-go is void.
	var any_carrier := _current_carrier()
	if any_carrier != null and _last_pass_team != -1 and any_carrier.team != _last_pass_team:
		_last_pass_passer = null
		_last_pass_team   = -1
	for team in [0, 1]:
		var humans := _humans_on(team)
		if humans.is_empty():
			continue
		var carrier := _team_carrier(team)
		if carrier == null:
			continue
		if _slot_controlling(carrier) != null:
			if _last_pass_team == team:
				_last_pass_passer = null   # receiver already human-held — handoff done
			continue
		# Carrier is AI-driven — a human should take over.
		var slot: PlayerInput = null
		if _last_pass_passer != null and _last_pass_team == team and carrier != _last_pass_passer:
			var passer_slot := _slot_controlling(_last_pass_passer)
			slot = _other_human(humans, passer_slot)
		else:
			slot = _nearest_human(humans, carrier.global_position)
		if slot != null:
			_assign(slot, carrier)
		_last_pass_team   = -1
		_last_pass_passer = null
	_ensure_seats_assigned()


## The carrier on `team`, if any.
func _team_carrier(team: int) -> AIPlayer:
	for t in (_team_a if team == 0 else _team_b):
		if (t as AIPlayer).is_carrying:
			return t as AIPlayer
	return null


## Pick a human seat other than `exclude` (the give-and-go target); fall back to
## `exclude` when it is the only human on the team.
func _other_human(humans: Array, exclude: PlayerInput) -> PlayerInput:
	for s in humans:
		if s != exclude:
			return s as PlayerInput
	return exclude


## The human seat whose controlled player is nearest `pos`.
func _nearest_human(humans: Array, pos: Vector2) -> PlayerInput:
	var best: PlayerInput = null
	var best_d := INF
	for s in humans:
		var slot := s as PlayerInput
		if slot.controlled == null:
			return slot   # an empty seat should grab the carrier immediately
		var d := (slot.controlled as AIPlayer).global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best   = slot
	return best


## Make sure no seat is left controlling nothing (after a player was taken from it
## by another seat): give it the nearest free teammate.
func _ensure_seats_assigned() -> void:
	for s in _slots:
		var slot := s as PlayerInput
		if slot.controlled != null and is_instance_valid(slot.controlled):
			continue
		slot.controlled = null
		var target := _nearest_free_teammate(slot, _ball.global_position)
		if target != null:
			_assign(slot, target)


## The teammate of `slot` nearest `pos` that no human controls (keeper excluded).
func _nearest_free_teammate(slot: PlayerInput, pos: Vector2) -> AIPlayer:
	var best: AIPlayer = null
	var best_d := INF
	for t in (_team_a if slot.team == 0 else _team_b):
		var ai := t as AIPlayer
		if ai.is_keeper:
			continue
		if _slot_controlling(ai) != null:
			continue
		var d := ai.global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best   = ai
	return best


# ── Tackling ──────────────────────────────────────────────────────────────────--

func _current_carrier() -> AIPlayer:
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		if ai.is_carrying:
			return ai
	return null


## A seat pressed `tackle`. Either strike the active contest (only the seat
## running it can), or start one against an opponent carrier in reach (an illegal
## angle is an instant foul).
func _on_tackle_pressed(slot: PlayerInput) -> void:
	if _play_state != Play.LIVE:
		return
	if _contest_active:
		if slot.controlled == _contest_defender:
			_resolve_human_contest()
		return
	var defender := slot.controlled as AIPlayer
	if defender == null or not defender.can_tackle():
		return
	var victim := _current_carrier()
	if victim == null or victim.team == defender.team:
		return
	if defender.global_position.distance_to(victim.global_position) > TACKLE_REACH:
		return
	# Any in-range tackle starts the timing contest — the angle only nudges how
	# foul-prone a badly mistimed strike is (resolved at the end).
	_start_human_contest(defender, victim)


func _start_human_contest(defender: AIPlayer, victim: AIPlayer) -> void:
	_contest_active   = true
	_contest_defender = defender
	_contest_victim   = victim
	_contest_cursor   = 0.0
	_contest_dir      = 1.0
	_contest_timer    = 0.0
	# Freeze the whole match while the timing minigame plays out — the tackler is
	# committed and the carrier can't escape until you strike (or mistime it).
	for t in _team_a + _team_b:
		(t as AIPlayer).frozen = true
	_hud.set_status("Tackle! — time it")


func _tick_human_contest(delta: float) -> void:
	_contest_timer += delta

	# Sweep the cursor back and forth across the bar.
	_contest_cursor += _contest_dir * CONTEST_SWEEP_SPEED * delta
	if _contest_cursor >= 1.0:
		_contest_cursor = 1.0
		_contest_dir    = -1.0
	elif _contest_cursor <= 0.0:
		_contest_cursor = 0.0
		_contest_dir    = 1.0
	# A better defender (higher tackling) gets a wider sweet spot; 50 = the base widths.
	var skill := _contest_defender.tackle_skill()
	_hud.show_tackle_meter(_contest_cursor, CONTEST_GOOD_HW * skill, CONTEST_PERFECT_HW * skill)

	var v := _contest_victim
	# Carrier was dispossessed some other way (steps, another tackler) → call it off.
	if v == null or not v.is_carrying:
		_end_human_contest()
		return
	# Carrier broke away out of reach → contest lost, brief recovery.
	if _contest_defender.global_position.distance_to(v.global_position) > CONTEST_LEASH:
		_contest_defender.begin_tackle_cooldown(AIPlayer.TACKLE_COOLDOWN)
		_end_human_contest()
		return
	# Ran out of time without striking → mistimed.
	if _contest_timer >= CONTEST_DURATION:
		_contest_defender.miss_tackle()
		_hud.show_event("Mistimed!", 1.0)
		_end_human_contest()


func _resolve_human_contest() -> void:
	var off := absf(_contest_cursor - 0.5)
	var def := _contest_defender
	var vic := _contest_victim
	var foul := false
	if vic != null and vic.is_carrying:
		# Scale the sweet-spot widths by the defender's tackling (matches the meter
		# drawn in _tick_human_contest); 50 = the base widths.
		var skill := def.tackle_skill()
		var perfect_hw := CONTEST_PERFECT_HW * skill
		var good_hw := CONTEST_GOOD_HW * skill
		var foul_off := CONTEST_FOUL_OFF_BEHIND if not def.is_legal_tackle_angle(vic) else CONTEST_FOUL_OFF
		if off <= perfect_hw:
			_play_sfx(_SFX_TACKLE)
			def.steal_from(vic)
			_hud.show_event("Clean tackle!", 1.0)
		elif off <= good_hw:
			_play_sfx(_SFX_TACKLE, -4.0)
			def.knock_loose(vic, _loose_dir(vic), KNOCK_LOOSE_SPEED)
			_hud.show_event("Ball loose!", 1.0)
		elif off >= foul_off:
			# Wildly mistimed — a clumsy challenge gives away a foul.
			def.begin_tackle_cooldown(AIPlayer.TACKLE_COOLDOWN)
			foul = true
		else:
			def.miss_tackle()
			_hud.show_event("Missed!", 1.0)
	var foul_team := vic.team if vic != null else 0
	var foul_pos  := vic.global_position if vic != null else Vector2.ZERO
	# Unfreeze the world first, so a foul's set-piece can re-freeze everyone
	# cleanly (otherwise the contest teardown would unfreeze it straight after).
	_end_human_contest()
	if foul:
		_on_tackle_foul(foul_team, foul_pos)


func _end_human_contest() -> void:
	_contest_active = false
	for t in _team_a + _team_b:
		(t as AIPlayer).frozen = false
	_contest_defender = null
	_contest_victim   = null
	_hud.hide_tackle_meter()
	_hud.clear_status()


## AI defenders tackle automatically: an in-range eligible defender commits with a
## small per-frame chance, then a seeded roll decides the outcome (the human plays
## the timing minigame for the same odds instead).
func _ai_tackles() -> void:
	var victim := _current_carrier()
	if victim == null or victim._tackle_immunity > 0.0:
		return
	var defenders: Array = _team_b if victim.team == 0 else _team_a
	for t in defenders:
		var d := t as AIPlayer
		if d.is_human_controlled or not d.can_tackle():
			continue
		if d.global_position.distance_to(victim.global_position) > TACKLE_REACH:
			continue
		if _rng.randf() > Referee.AI_TACKLE_CHANCE:
			continue
		_ai_attempt_tackle(d, victim)
		return


func _ai_attempt_tackle(defender: AIPlayer, victim: AIPlayer) -> void:
	var roll := _rng.randf()
	# A better tackler (higher tackling attribute) widens both success bands; 50 = the
	# original constants, so a default squad rolls exactly as before.
	var skill := defender.tackle_skill()
	var perfect := Referee.AI_PERFECT_CHANCE * skill
	var success := minf(Referee.AI_SUCCESS_CHANCE * skill, 1.0)
	if roll < perfect:
		defender.steal_from(victim)
	elif roll < success:
		defender.knock_loose(victim, _loose_dir(victim), KNOCK_LOOSE_SPEED)
	else:
		# Failed tackle — usually just a missed challenge, only occasionally a foul
		# (and a little more often when coming from behind).
		var foul_chance := Referee.AI_FOUL_BEHIND if not defender.is_legal_tackle_angle(victim) else Referee.AI_FOUL_FRONT
		if _rng.randf() < foul_chance:
			defender.begin_tackle_cooldown(AIPlayer.TACKLE_COOLDOWN)
			_on_tackle_foul(victim.team, victim.global_position)
		else:
			defender.miss_tackle()


## A spilled-ball direction: forward of the carrier with a little seeded scatter.
func _loose_dir(victim: AIPlayer) -> Vector2:
	return victim.facing.rotated(_rng.randf_range(-0.9, 0.9))


# ── Pickups ───────────────────────────────────────────────────────────────────

## Give a loose ball to the nearest eligible player in reach. This is decided here for
## both teams at once: when each player grabbed the ball in its own update, whichever
## team came first in the scene tree won every contested ball. A dead heat is a coin
## flip from the match RNG.
func _resolve_pickups() -> void:
	if _ball.ball_state != Ball.State.FREE:
		return
	var taker: AIPlayer = null
	var best := AIPlayer.PICK_RADIUS
	for t in _all_players():
		var ai := t as AIPlayer
		if not ai.can_pick_up():
			continue
		var d := ai.global_position.distance_to(_ball.global_position)
		if d >= AIPlayer.PICK_RADIUS:
			continue
		var tied := taker != null and is_equal_approx(d, best)
		if (tied and _rng.randf() < 0.5) or (not tied and d < best):
			best  = d
			taker = ai
	if taker != null:
		taker.pick_up_ball()


# ── Ball chaser assignment ────────────────────────────────────────────────────

func _update_ball_chasers() -> void:
	_assign_chaser(_team_a)
	_assign_chaser(_team_b)


## Give one AI on `team` the job of going for the ball. Human-controlled players are never
## picked: they ignore the assignment, so the ball would be left for them.
func _assign_chaser(team: Array) -> void:
	# Clear both defensive assignments first.
	for t in team:
		var ai := t as AIPlayer
		ai.is_ball_chaser = false
		ai.is_press_support = false

	# In possession the team stretches into its attacking shape. When defending a
	# carrier, assign a primary chaser plus one goalside cover defender; the rest keep
	# their marks and lanes so pressure stays compact rather than congested.
	for t in team:
		if (t as AIPlayer).is_carrying:
			return
	var enemy_carrier := _opponent_carrier_of((team[0] as AIPlayer).team)
	if enemy_carrier != null:
		_assign_press_pair(team, enemy_carrier)
		return

	# Ball is loose — designate the closest eligible AI as chaser. The keeper is
	# never the chaser; it holds its line and only gathers balls that come to it.
	var chaser: AIPlayer = null
	var recovery_point := _ball.predicted_landing_point() if _ball.ball_state == Ball.State.FLYING else _ball.global_position
	var receiver := _ball.intended_receiver as AIPlayer
	if receiver != null and receiver in team and not receiver.is_human_controlled:
		receiver.is_ball_chaser = true
		return
	var best_dist := INF
	for t in team:
		var ai := t as AIPlayer
		if ai.is_human_controlled:
			continue
		if ai.is_keeper:
			continue
		var d := ai.global_position.distance_to(recovery_point)
		if d < best_dist:
			best_dist = d
			chaser    = ai
	if chaser:
		chaser.is_ball_chaser = true


## Pick the closest defender to harry the carrier, then a second one to shade the
## goalside exit. The support role is deliberately not a second full-speed chaser.
func _assign_press_pair(team: Array, carrier: AIPlayer) -> void:
	var ranked: Array[AIPlayer] = []
	for t in team:
		var ai := t as AIPlayer
		if ai.is_keeper or ai.is_human_controlled:
			continue
		ranked.append(ai)
	ranked.sort_custom(func(a: AIPlayer, b: AIPlayer) -> bool:
		return a.global_position.distance_to(carrier.global_position) < b.global_position.distance_to(carrier.global_position))
	if not ranked.is_empty():
		ranked[0].is_ball_chaser = true
	if ranked.size() > 1:
		ranked[1].is_press_support = true


# ── Shot blocking (charge-down) ──────────────────────────────────────────────────
# A goal attempt is driven in low and hard (see Ball.release_kick). A defender can
# *charge it down* only in the first instant of flight, while it is still beside the
# shooter — after that it has cleared the close defenders and is the keeper's to
# stop (see _check_keeper_save). Without this window a low shot stayed blockable for
# its whole trajectory, so the packed defence made goals impossible. Point attempts
# are lofted above head height, so they sail over and are never charged down here.
const SHOT_BLOCK_HEIGHT := 24.0   # ball must be below this (arc px) to be charged down
const SHOT_BLOCK_RADIUS := 20.0   # how close a body must be to the ball to charge it
const BLOCK_WINDOW      := 0.18   # seconds after the kick a goal shot can be charged down
const BLOCK_ALIGN       := 0.5    # the blocker must be roughly in front of the shot line

var _goal_flight := 0.0   # seconds the current goal attempt has been in flight

func _check_shot_block(delta: float) -> void:
	if _ball.ball_state != Ball.State.FLYING or not _ball.is_goal_attempt:
		_goal_flight = 0.0
		return
	_goal_flight += delta
	if _goal_flight > BLOCK_WINDOW:
		return   # past the charge-down window — only the keeper can stop it now
	if _ball.height > SHOT_BLOCK_HEIGHT:
		return
	var vdir := _ball.velocity.normalized()
	for t in _all_players():
		var ai := t as AIPlayer
		# The keeper does not charge down — they make a save at the line instead.
		if ai == _ball.shooter or ai.is_keeper:
			continue
		var to_ai := ai.global_position - _ball.global_position
		if to_ai.length() > SHOT_BLOCK_RADIUS + AIPlayer.PLAYER_RADIUS:
			continue
		# Only a body in front of the ball, in the shot's line, charges it down.
		if to_ai.length() > 0.01 and vdir.dot(to_ai.normalized()) < BLOCK_ALIGN:
			continue
		# Charged down — the ball cannons off the blocker and spills loose.
		var n := -to_ai
		n = n.normalized() if n.length() > 0.01 else -vdir
		_ball.velocity        = n * KNOCK_LOOSE_SPEED
		_ball.is_goal_attempt = false
		_ball.shooter         = null
		_ball.last_touch_team = ai.team
		_ball.height          = 0.0
		_ball.vertical_speed  = 0.0
		_play_sfx(_SFX_BLOCK)
		_camera.add_shake(FOUL_SHAKE)
		_hud.show_event("Blocked!", 1.0)
		return


# ── Goalkeeper save ──────────────────────────────────────────────────────────────
# Once a low goal attempt reaches the goal mouth it is the keeper's to stop. The
# save is a single seeded roll (deterministic — see CLAUDE.md) whose odds depend on
# how close the keeper is to where the ball is crossing: a shot straight at the
# keeper is nearly always saved, one placed into the far corner usually beats them.
# This is what makes placement (and the keeper's positioning) decide goals.
const KEEPER_SAVE_TRIGGER := 70.0   # ball within this of the goal line → resolve the save
# Save odds (span/max/min) are Referee.keeper_save_chance — see systems/match/referee.gd.

var _save_rolled := false   # at most one save attempt per shot

# Previous-frame ball state, for a swept goal-line test so a score is registered
# even on the frame a fast (or just-landing) shot crosses the line.
var _prev_ball_pos    := Vector2.ZERO
var _prev_ball_height := 0.0

func _check_keeper_save() -> void:
	if _ball.ball_state != Ball.State.FLYING or not _ball.is_goal_attempt:
		_save_rolled = false
		return
	if _save_rolled or _ball.height > SHOT_BLOCK_HEIGHT:
		return
	var goal_sign := signf(_ball.velocity.x)
	if goal_sign == 0.0:
		return
	var bx := _ball.global_position.x
	var by := _ball.global_position.y
	if absf(bx - goal_sign * HALF_LENGTH) > KEEPER_SAVE_TRIGGER:
		return   # not at the goal mouth yet
	if absf(by) >= GOAL_HW + 6.0:
		return   # not on target — let _check_scoring rule it wide
	# The keeper defending the goal the ball is heading toward.
	var keeper := (_team_a if goal_sign < 0.0 else _team_b)[0] as AIPlayer
	var gap := absf(keeper.global_position.y - by)
	var chance := Referee.keeper_save_chance(gap)
	_save_rolled = true
	if _rng.randf() >= chance:
		return   # beaten — the ball runs on to _check_scoring for the goal
	# Saved — the keeper parries the ball back out, away from goal.
	var out := Vector2(-goal_sign, signf(by) * 0.4).normalized()
	_ball.velocity        = out * KNOCK_LOOSE_SPEED
	_ball.is_goal_attempt = false
	_ball.shooter         = null
	_ball.last_touch_team = keeper.team
	_ball.height          = 0.0
	_ball.vertical_speed  = 0.0
	_play_sfx(_SFX_SAVE)
	_camera.add_shake(FOUL_SHAKE)
	_hud.show_event("Save!", 1.0)


# ── Scoring ────────────────────────────────────────────────────────────────────

## Register a score by sweeping the ball's path against each goal line. Using the
## crossing point (not the post-line position) keeps points that drift on the wind
## or land right at the line from being lost. Over the crossbar = point; driven in
## under it = goal. Only a struck shot can score — a pass that drifts over cannot.
func _check_scoring() -> void:
	var cur := _ball.global_position
	var prev := _prev_ball_pos
	var prev_h := _prev_ball_height
	_prev_ball_pos    = cur
	_prev_ball_height = _ball.height

	if _ball.shooter == null:
		return   # not a shot — passes and clearances can't score
	# A ball merely rolling on the ground can't score; allow it while airborne or on
	# the very frame it touches down at the line (prev frame still had height).
	if _ball.ball_state != Ball.State.FLYING and prev_h <= 0.0:
		return

	# Did the ball's path cross a goal line on target this frame? The swept crossing
	# point and arc height are judged in Referee (pure rules); we just apply the verdict.
	var verdict := Referee.scoring_verdict(prev, prev_h, cur, _ball.height)
	if not verdict["scored"]:
		return   # no crossing, or wide — _check_out_of_bounds handles the restart

	var attacking: int = verdict["attacking"]
	var defending := _other_team(attacking)
	var is_goal: bool = verdict["is_goal"]   # under the bar = goal, over the bar = point
	# Square ball only disallows a goal (an attacker fouling the small square).
	if is_goal and _square_ball(attacking):
		_award_square_ball(defending)
		return
	if attacking == 0:
		_score_for_home(is_goal)
	else:
		_score_for_away(is_goal)


func _score_for_home(is_goal: bool) -> void:
	_crowd.cheer(0, is_goal)
	if is_goal:
		_home_goals += 1
		_credit_scorer(_ball.shooter, true)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("GOAL!  Home %d-%02d" % [_home_goals, _home_points])
		_celebrate_goal(1)   # away keeper restarts
	else:
		_home_points += 1
		_credit_scorer(_ball.shooter, false)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("Point!  Home %d-%02d" % [_home_goals, _home_points])
		if _crowd_audio:
			_crowd_audio.react_score(false)
		_begin_settle(1)   # let it sail through before the away kickout


func _score_for_away(is_goal: bool) -> void:
	_crowd.cheer(1, is_goal)
	if is_goal:
		_away_goals += 1
		_credit_scorer(_ball.shooter, true)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("GOAL!  Away %d-%02d" % [_away_goals, _away_points])
		_celebrate_goal(0)   # home keeper restarts
	else:
		_away_points += 1
		_credit_scorer(_ball.shooter, false)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("Point!  Away %d-%02d" % [_away_goals, _away_points])
		if _crowd_audio:
			_crowd_audio.react_score(false)
		_begin_settle(0)   # let it sail through before the home kickout


## A goal: jolt the camera, cheer the crowd, then roll the slow-motion replay.
## The kickout to `kickout_team` is awarded once the replay finishes.
func _celebrate_goal(kickout_team: int) -> void:
	_camera.add_shake(GOAL_SHAKE)
	if _crowd_audio:
		_crowd_audio.react_score(true)
	_start_replay(kickout_team)


## Record that `scorer` registered a goal or a point (for the full-time panel).
func _credit_scorer(scorer: Node2D, is_goal: bool) -> void:
	if scorer == null or not (scorer is AIPlayer):
		return
	var tally: Vector2i = _scorers.get(scorer, Vector2i.ZERO)
	if is_goal:
		tally.x += 1
	else:
		tally.y += 1
	_scorers[scorer] = tally


# ── Score settle (post-point) ─────────────────────────────────────────────────--

## After a point — or a shot that drifts wide — hold the players and let the ball
## coast on for SCORE_SETTLE_TIME so you actually see it sail over the bar / past the
## post (the camera keeps following it), then award the kickout. The ball keeps flying
## under its own physics while we wait — we just stop awarding the restart instantly.
## A goal is unaffected (it runs the slow-motion replay instead).
func _begin_settle(kickout_team: int) -> void:
	_play_state          = Play.SETTLE
	_settle_timer        = SCORE_SETTLE_TIME
	_settle_kickout_team = kickout_team
	_adv_active          = false   # the score ends any running advantage
	_freeze_all(true)              # players hold; the (flying) ball is unaffected


func _tick_settle(delta: float) -> void:
	_settle_timer -= delta
	_update_hud_indicators()
	if _settle_timer <= 0.0:
		_play_state = Play.LIVE   # _award_kickout re-freezes for the set piece
		_award_kickout(_settle_kickout_team)


# ── Out of bounds ──────────────────────────────────────────────────────────────

func _check_out_of_bounds() -> void:
	# A carried ball counts as out the moment the carrier crosses a line — this is
	# what stops an AI dribbling off the pitch with no whistle and forcing a manual
	# restart. last_touch_team is the carrier's team, so the awards resolve the
	# same as a loose ball that went out off them.
	var carried := _ball.ball_state == Ball.State.CARRIED
	var bp: Vector2
	if carried:
		if _ball.carrier == null:
			return
		bp = _ball.carrier.global_position
	else:
		bp = _ball.global_position

	# Sideline — thrown/kicked in by the team that did NOT put it out.
	if abs(bp.y) > HALF_WIDTH:
		var spot := Vector2(clampf(bp.x, -HALF_LENGTH, HALF_LENGTH), signf(bp.y) * HALF_WIDTH)
		_award_sideline(_other_team(_ball.last_touch_team), spot)
		return

	# Crossed an end line outside the posts.
	if abs(bp.x) > HALF_LENGTH and abs(bp.y) >= GOAL_HW:
		var end_sign      := signf(bp.x)
		var defending     := 1 if end_sign > 0 else 0   # team defending that goal
		var attacking     := _other_team(defending)
		if _ball.last_touch_team == defending:
			# Defender put it over their own end line → 45 to the attackers.
			_award_45(attacking, end_sign, bp.y)
		elif not carried and _ball.shooter != null:
			# Attacker's shot drifted wide → let it sail out (camera follows) for the
			# settle beat before the kickout, the same as a point, rather than snapping
			# straight to the restart.
			_begin_settle(defending)
		else:
			# A loose ball run out over the end line off an attacker → kickout now.
			_award_kickout(defending)


# ── Restart / reset ──────────────────────────────────────────────────────────--

## Freeze or unfreeze every player at once (used to stop play dead at half-time).
func _freeze_all(on: bool) -> void:
	for t in _team_a + _team_b:
		(t as AIPlayer).frozen = on


## Send both teams back to their formation spots and drop the ball on the centre
## spot for a fresh contest — the second-half restart.
func _reset_to_centre() -> void:
	_phase_possession_team = -1
	_phase_possession_age  = 0.0
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		ai.reset_for_restart(ai.home_position)
	_ball.carrier         = null
	_ball.ball_state      = Ball.State.FREE
	_ball.velocity        = Vector2.ZERO
	_ball.global_position = Vector2.ZERO
	_ball.height          = 0.0
	_ball.vertical_speed  = 0.0
	_ball.last_touch_team = -1
	_ball.shooter         = null
	_prev_ball_pos        = Vector2.ZERO
	_prev_ball_height     = 0.0


# ── Match clock ────────────────────────────────────────────────────────────────

func _update_clock_display() -> void:
	var t    := minf(_match_time, HALF_DURATION)
	var mins := int(t) / 60
	var secs := int(t) % 60
	_hud.set_clock("H%d  %02d:%02d" % [_half, mins, secs])


func _on_half_over() -> void:
	_clock_frozen = true
	_match_time   = HALF_DURATION
	_update_clock_display()
	if _half == 1:
		# Stop play dead for the interval: end any tackle contest, freeze everyone,
		# and kill the ball so a shot in flight can't sneak in during the break.
		if _contest_active:
			_end_human_contest()
		_halftime_pause = true
		_freeze_all(true)
		_ball.ball_state      = Ball.State.FREE
		_ball.carrier         = null
		_ball.velocity        = Vector2.ZERO
		_ball.global_position = Vector2.ZERO   # park it safely in-bounds for the break
		_ball.height          = 0.0
		_ball.vertical_speed  = 0.0
		_play_sfx(_SFX_WHISTLE, 2.0)
		_hud.show_event("HALF TIME", 3.0)
		await get_tree().create_timer(3.5).timeout
		_half       = 2
		_match_time = 0.0
		_reset_to_centre()
		# TODO: teams swap ends at half-time
		_freeze_all(false)
		_halftime_pause = false
		_clock_frozen = false
	else:
		_play_sfx(_SFX_WHISTLE, 2.0)
		_hud.show_event("FULL TIME", 3.0)
		_hud.show_scoreboard(
			_home_goals, _home_points, _away_goals, _away_points, _top_scorers()
		)
		# Deliver the played result in MatchEngine's canonical shape, so career
		# systems treat a played and a simulated fixture identically. Quick Play has
		# no listener; career flow will connect to match_finished to record it.
		MatchEngine.report_play_result(_build_result())
		await get_tree().create_timer(9.0).timeout
		GameManager.return_to_main_menu()


# ── HUD updates ────────────────────────────────────────────────────────────────

func _update_power_bar() -> void:
	# The centre power bar follows whichever seat is currently winding up a kick
	# (only one player ever charges at a time with a single ball).
	for s in _slots:
		var c := (s as PlayerInput).controlled as AIPlayer
		if c == null:
			continue
		var p := c.windup_power()
		if p >= 0.0:
			_hud.set_power(p)
			return
	_hud.hide_power()


## Show where the ball is going: for a human carrier, the kick they would make now; for a
## ball in the air, where it comes down. The kick is forecast from the values that will
## launch it, so only a shot's random aim error is left out, and that is drawn as a spread.
func _update_kick_preview() -> void:
	_camera.look_at_spot = Vector2.INF
	if _halftime_pause or (_play_state != Play.LIVE and _play_state != Play.SET_PIECE):
		_kick_preview.clear()
		return
	var tick := 1.0 / Engine.physics_ticks_per_second
	if _ball.ball_state == Ball.State.FLYING:
		var fall := KickForecast.run(_ball.global_position, _ball.velocity, _ball.height,
				_ball.vertical_speed, _ball.wind, tick, _ball.shooter != null)
		_kick_preview.show_flight(fall)
		_camera.look_at_spot = fall.landing
		return
	var kicker := _current_carrier()
	if kicker == null or not kicker.is_human_controlled:
		_kick_preview.clear()
		return
	var kick := kicker.next_kick()
	var kind: StringName = kick["kind"]
	var launch := KickForecast.launch(kind, kick["dir"], kick["power"])
	var is_pass := kind == KickForecast.HAND_PASS or kind == KickForecast.KICK_PASS
	var forecast := KickForecast.run(_ball.global_position, launch["velocity"], launch["height"],
			launch["vertical_speed"], _ball.wind, tick, not is_pass)
	var receiver: AIPlayer = null
	var lost := false
	if is_pass:
		receiver = _first_to_ball(forecast, kicker)
		lost = forecast.goes_out if receiver == null else receiver.team != kicker.team
	_kick_preview.show_kick(forecast, kicker.marker_color, null if lost else receiver, lost,
			kick["spread"], kick["committed"])
	# A long kick lands off screen unless the camera looks ahead, from the charge until it lands.
	if kicker.windup_power() >= 0.0:
		_camera.look_at_spot = forecast.landing


## The player of either team likely to gather a pass from `kicker`, or null.
func _first_to_ball(forecast: KickForecast, kicker: AIPlayer) -> AIPlayer:
	var players: Array[AIPlayer] = []
	var positions := PackedVector2Array()
	var speeds := PackedFloat32Array()
	for t in _all_players():
		var ai := t as AIPlayer
		if ai != kicker and ai.can_pick_up():
			players.append(ai)
			positions.append(ai.global_position)
			speeds.append(ai.loose_ball_speed())
	var first := forecast.first_to_ball(positions, speeds, AIPlayer.PICK_RADIUS)
	return players[first] if first != -1 else null


# ── Events ─────────────────────────────────────────────────────────────────────

## Steps violation — free kick to the opposition at the spot (play advantage first).
func _on_foul(pos: Vector2, team: int) -> void:
	_hud.show_event("Steps!", 1.5)
	_begin_advantage(_other_team(team), pos, "Free kick")


## Illegal tackle — penalty if it happened in the large square the fouled team
## is attacking, otherwise a free kick at the spot.
func _on_tackle_foul(fouled_team: int, pos: Vector2) -> void:
	if _crowd_audio:
		_crowd_audio.react_foul()
	var attack_sign := signf(_attack_goal_x(fouled_team))
	if Referee.in_large_square(pos, attack_sign):
		# A cynical foul denying a goal chance in the square — straight red.
		_hud.show_card(true)
		_camera.add_shake(FOUL_SHAKE)
		_award_penalty(fouled_team)
	else:
		# A clumsy illegal challenge — yellow card and a free (advantage permitting).
		_hud.show_card(false)
		_hud.show_event("Free — illegal tackle", 1.5)
		_begin_advantage(fouled_team, pos, "Free — illegal tackle")


# ── Advantage rule ───────────────────────────────────────────────────────────--

## Start playing advantage for `team` after a foul: remember the pending free, then
## let play run for ADVANTAGE_TIME. _tick_advantage decides whether to wave it on or
## pull it back. A goal-denying foul in the square goes straight to a penalty and
## never reaches here.
func _begin_advantage(team: int, pos: Vector2, label: String) -> void:
	_adv_active = true
	_adv_timer  = ADVANTAGE_TIME
	_adv_team   = team
	_adv_pos    = pos
	_adv_label  = label
	_hud.show_event("Advantage", 1.0)


func _tick_advantage(delta: float) -> void:
	if not _adv_active:
		return
	_adv_timer -= delta
	var carrier := _current_carrier()
	# Opposition won the ball back → no advantage came of it, pull it back now.
	if carrier != null and carrier.team != _adv_team:
		_finish_advantage(true)
		return
	if _adv_timer <= 0.0:
		# Window up: if the fouled team has possession, play on; else award the free.
		_finish_advantage(carrier == null or carrier.team != _adv_team)


func _finish_advantage(award: bool) -> void:
	_adv_active = false
	if award:
		_award_free(_adv_team, _adv_pos)


# ── The mark ──────────────────────────────────────────────────────────────────--

## Resolve a mark: the first player to gather a kickout. If it's the kicking team
## catching beyond the 45 m line, award them a free (mark); otherwise just play on.
func _check_mark() -> void:
	if not _kickout_pending:
		return
	if _ball.ball_state != Ball.State.CARRIED or _ball.carrier == null:
		return
	var catcher := _ball.carrier as AIPlayer
	_kickout_pending = false
	if catcher.team != _kickout_team or catcher.is_keeper:
		return   # opposition broke it up, or the keeper kept it short — no mark
	if absf(catcher.global_position.x) <= Referee.FORTY_FIVE_X + 40.0:
		# Caught out around midfield, beyond the 45 — that's a mark.
		_hud.show_event("Mark!", 1.5)
		_award_free(catcher.team, catcher.global_position)


# ── Referee awards ───────────────────────────────────────────────────────────--

func _award_free(team: int, pos: Vector2) -> void:
	var spot := _clamp_to_pitch(pos)
	_award_set_piece("Free kick", spot, _nearest_player(team, spot))


func _award_penalty(team: int) -> void:
	var goal_x := _attack_goal_x(team)
	var spot   := Vector2(goal_x - signf(goal_x) * Referee.PENALTY_DIST, 0.0)
	_award_set_piece("Penalty!", spot, _nearest_player(team, spot))


func _award_45(team: int, end_sign: float, y: float) -> void:
	var spot := Vector2(end_sign * Referee.FORTY_FIVE_X, clampf(y, -HALF_WIDTH + 40.0, HALF_WIDTH - 40.0))
	_award_set_piece("45", spot, _nearest_player(team, spot))


func _award_sideline(team: int, spot: Vector2) -> void:
	_award_set_piece("Sideline ball", spot, _nearest_player(team, spot))


func _award_kickout(team: int) -> void:
	# The conceding/defending keeper restarts from their small square.
	var roster: Array = _team_a if team == 0 else _team_b
	var keeper := roster[0] as AIPlayer
	_award_set_piece("Kickout", keeper.home_position, keeper, true)
	# Arm the mark: the first clean catch beyond the 45 wins a free. Set after the
	# set-piece call, which clears any previous pending mark.
	_kickout_pending = true
	_kickout_team    = team


func _award_square_ball(defending_team: int) -> void:
	# Free out to the defenders from the front of their large square (20 m line).
	var s    := signf(_defend_goal_x(defending_team))
	var spot := Vector2(s * (HALF_LENGTH - 260.0), 0.0)   # 20 m line
	_hud.show_event("Square ball!", 1.5)
	_award_set_piece("Free out", spot, _nearest_player(defending_team, spot))


# ── Set-piece framework ─────────────────────────────────────────────────────--

## Stop play, place the ball with `taker`, and force the opposition to stand
## back. Only the taker is frozen (holding the spot); everyone else is free to
## move and make runs, but no one can win the ball until the kick (chasers and
## tackles are off). The taker then holds the ball until they kick it:
##  • human's team → control is handed over and the kick is armed immediately, so
##    there is no enforced wait — aim & kick in your own time;
##  • opposition   → the AI waits AI_SET_PIECE_DELAY (so you get a beat to react),
##    then takes the kick.
## Pass `reset_home` (kickouts) to snap both teams back to their formation spots
## first. Play resumes the moment the taker releases the ball.
func _award_set_piece(label: String, spot: Vector2, taker: AIPlayer, reset_home: bool = false) -> void:
	_play_sfx(_SFX_WHISTLE, -4.0)
	if _contest_active:
		_end_human_contest()   # a whistle ends any in-progress tackle contest
	# Any whistle ends a running advantage and clears a pending mark.
	_adv_active      = false
	_kickout_pending = false
	_play_state   = Play.SET_PIECE
	_sp_timer     = 0.0
	# No countdown for a human taker; the AI waits a beat before kicking.
	var human_team := not _humans_on(taker.team).is_empty()
	_sp_countdown = 0.0 if human_team else AI_SET_PIECE_DELAY
	_sp_taker     = taker
	_sp_label     = label

	# Everyone but the taker is released so both teams can set up and make runs
	# during the dead ball instead of standing frozen. Nobody may win the ball,
	# though: ball-chasers are cleared (no one presses), tackles are gated to
	# LIVE play, and the ball stays glued to the taker until they kick it.
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		ai.cancel_windup()
		ai.is_carrying        = false
		ai.is_set_piece_taker = false
		ai.set_piece_locked   = false
		ai.is_ball_chaser     = false
		ai.frozen             = false

	# A kickout resets both teams to their formation starting spots, so play
	# restarts from a clean shape rather than wherever the last passage ended.
	if reset_home:
		_reset_to_home_positions()

	taker.global_position = spot
	_give_ball_to(taker, spot)
	taker.is_set_piece_taker = true
	taker.set_piece_locked   = true   # can aim during the countdown, but not yet kick
	taker.frozen             = true   # the taker holds the spot until they release it

	# Opposition must retreat the regulation distance from the ball.
	_push_opponents_back(taker.team, spot)
	# Clear anyone (either team) overlapping the taker's new spot, so a player who
	# was standing where the ball is placed — e.g. whoever just gave away a steps
	# free — is nudged off instead of jittering against the taker's body.
	_separate_from_taker(taker)

	if human_team:
		# A human team's restart — hand a seat control of the taker and arm it
		# immediately so there is no enforced wait before they can aim and kick.
		_set_set_piece_controller(taker)
		_arm_set_piece()
	else:
		_hud.set_status("%s — %d" % [label, int(ceil(AI_SET_PIECE_DELAY))])
	_hud.hide_power()


func _tick_set_piece(delta: float) -> void:
	_sp_timer += delta
	if _sp_taker == null:
		_resume_play()
		return

	# Keep the held ball glued to the taker (it normally tracks the carrier in
	# Ball._physics_process, which also runs, but this guards placement).
	if _sp_taker.is_carrying:
		_ball.global_position = _sp_taker.global_position

	# The opposition may move and make runs, but never inside the regulation
	# distance — hold them out each frame so no one creeps onto the ball before
	# it is kicked (and the human can't park a defender on the taker).
	_push_opponents_back(_sp_taker.team, _sp_taker.global_position)

	# Phase 1 — the ball is placed and a 3-second countdown runs. Nobody may act.
	if _sp_countdown > 0.0:
		_sp_countdown -= delta
		var secs := maxi(1, int(ceil(_sp_countdown)))
		_hud.set_status("%s — %d" % [_sp_label, secs])
		if _sp_countdown <= 0.0:
			_arm_set_piece()
		return

	# Phase 2 — countdown done, play is armed.
	if _sp_taker.is_carrying:
		if not _sp_taker.is_human_controlled:
			_sp_taker.take_set_piece()   # AI taker kicks now
		else:
			_update_power_bar()          # human may be charging a shot
	else:
		# The taker has kicked/passed → play is live again.
		_resume_play()


## End the countdown: free the taker to kick and update the on-screen prompt.
func _arm_set_piece() -> void:
	_sp_countdown = 0.0
	if _sp_taker == null:
		return
	_sp_taker.set_piece_locked = false
	if _sp_taker.is_human_controlled:
		_hud.set_status("%s — aim & kick" % _sp_label)
	else:
		_hud.set_status(_sp_label)


func _resume_play() -> void:
	_play_state = Play.LIVE
	_hud.clear_status()
	_hud.hide_power()
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		ai.frozen             = false
		ai.is_set_piece_taker = false
		ai.set_piece_locked   = false
	if _sp_taker:
		# Grace period so the restart isn't tackled the instant play resumes.
		_sp_taker._tackle_immunity = AIPlayer.TACKLE_IMMUNITY
	_sp_taker = null


## Hand a human seat on the taker's team control of the set-piece taker (the seat
## whose player is nearest, so it's the natural one). Other seats keep their
## players; a seat that loses its player is re-seated by _ensure_seats_assigned.
func _set_set_piece_controller(taker: AIPlayer) -> void:
	var humans := _humans_on(taker.team)
	if humans.is_empty():
		return
	var slot := _slot_controlling(taker)
	if slot == null:
		slot = _nearest_human(humans, taker.global_position)
	_assign(slot, taker)
	_ensure_seats_assigned()


## Snap every player back to their formation starting spot and kill their
## momentum. Used for a kickout so both teams reset to their shape instead of
## restarting from wherever the previous passage of play left them; they are then
## free to break from those spots (the set piece releases everyone but the taker).
func _reset_to_home_positions() -> void:
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		ai.global_position = ai.home_position
		ai.velocity        = Vector2.ZERO
		ai._dash_time      = 0.0   # kill any in-flight dash burst so they hold the spot


## Shove every opponent of `taker_team` out to Referee.SET_PIECE_RETREAT from the ball.
func _push_opponents_back(taker_team: int, spot: Vector2) -> void:
	var opp: Array = _team_b if taker_team == 0 else _team_a
	var retreat := Referee.SET_PIECE_RETREAT
	for t in opp:
		var ai := t as AIPlayer
		var off := ai.global_position - spot
		var d := off.length()
		if d < retreat:
			var dir := off.normalized() if d > 0.01 else Vector2.UP
			ai.global_position = _clamp_to_pitch(spot + dir * retreat)


## Push any player overlapping the taker out to a clear gap, so a teammate (or the
## fouler) standing on the set-piece spot doesn't fight the taker's collision body.
func _separate_from_taker(taker: AIPlayer) -> void:
	var min_d := AIPlayer.PLAYER_RADIUS * 2.4
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		if ai == taker:
			continue
		var off := ai.global_position - taker.global_position
		var d := off.length()
		if d < min_d:
			var dir := off.normalized() if d > 0.01 else Vector2.UP
			ai.global_position = _clamp_to_pitch(taker.global_position + dir * min_d)


## Strip possession from everyone and give the ball to `taker` at `spot`.
func _give_ball_to(taker: AIPlayer, spot: Vector2) -> void:
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		ai.is_carrying  = false
		ai.steps_taken  = 0.0
		ai._carry_timer = 0.0
	taker.is_carrying      = true
	taker.steps_taken      = 0.0
	taker.has_bounced      = false
	taker._tackle_immunity = AIPlayer.TACKLE_IMMUNITY
	_ball.global_position  = spot
	_ball.pick_up(taker)
	# Re-anchor the swept-score tracker on the placed ball so the restart can't read
	# as a goal-line crossing.
	_prev_ball_pos    = spot
	_prev_ball_height = 0.0


# ── Referee geometry helpers ────────────────────────────────────────────────--
# Thin delegators to the node-free rules in systems/match/referee.gd (Referee), kept
# so the many in-scene call sites read unchanged while the logic lives in one reusable
# place. The squares/45/penalty geometry and the scoring + keeper-save odds are there.

func _other_team(team: int) -> int:
	return Referee.other_team(team)


## Goal x-coordinate the given team attacks.
func _attack_goal_x(team: int) -> float:
	return Referee.attack_goal_x(team)


## Goal x-coordinate the given team defends.
func _defend_goal_x(team: int) -> float:
	return Referee.defend_goal_x(team)


## True if any player of `attacking_team` is inside the small square they attack
## (a square ball — score is disallowed).
func _square_ball(attacking_team: int) -> bool:
	var s: float    = signf(_attack_goal_x(attacking_team))
	var roster: Array = _team_a if attacking_team == 0 else _team_b
	for t in roster:
		if Referee.in_small_square((t as AIPlayer).global_position, s):
			return true
	return false


func _clamp_to_pitch(pos: Vector2) -> Vector2:
	return Referee.clamp_to_pitch(pos)


func _nearest_player(team: int, spot: Vector2) -> AIPlayer:
	var roster: Array = _team_a if team == 0 else _team_b
	var best: AIPlayer = roster[0]
	var best_dist := INF
	for t in roster:
		var ai := t as AIPlayer
		var d := ai.global_position.distance_to(spot)
		if d < best_dist:
			best_dist = d
			best      = ai
	return best


func _all_players() -> Array:
	return _team_a + _team_b


# ── Live HUD indicators (possession + stamina) ─────────────────────────────────--

func _update_hud_indicators() -> void:
	var carrier := _current_carrier()
	_hud.set_possession(carrier.team if carrier else -1)
	for i in _slots.size():
		var c := (_slots[i] as PlayerInput).controlled as AIPlayer
		if c:
			_hud.set_player_stamina(i, c.stamina)


# ── Slow-motion goal replay ──────────────────────────────────────────────────────

## Each LIVE physics frame, snapshot the ball + every player into a ring buffer so
## the last ~2 seconds can be replayed in slow motion after a goal.
func _record_frame() -> void:
	var positions := PackedVector2Array()
	var facings   := PackedVector2Array()
	var poses     := PackedInt32Array()
	for t in _all_players():
		var ai := t as AIPlayer
		positions.append(ai.global_position)
		facings.append(ai.facing)
		poses.append(ai.recorded_pose())
	_replay_frames.append({
		"ball":   _ball.global_position,
		"height": _ball.height,
		"held":   _ball.ball_state == Ball.State.CARRIED,
		"pos":    positions,
		"fac":    facings,
		"pose":   poses,
	})
	if _replay_frames.size() > REPLAY_FRAMES:
		_replay_frames.pop_front()


## Freeze the world and start playing the recorded buffer back at REPLAY_SPEED.
func _start_replay(kickout_team: int) -> void:
	_pending_kickout_team = kickout_team
	if _replay_frames.size() < 8:
		_award_kickout(kickout_team)   # not enough footage — skip straight to the kickout
		return
	_play_state = Play.REPLAY
	_replay_pos = 0.0
	_replay_dt  = maxf(get_physics_process_delta_time(), 0.0001)
	_ball.replay_frozen = true
	for t in _all_players():
		(t as AIPlayer).replay = true
	_hud.set_status("REPLAY")


func _tick_replay(delta: float) -> void:
	var n := _replay_frames.size()
	# Advance through the buffer at REPLAY_SPEED relative to how it was recorded.
	_replay_pos += (delta / _replay_dt) * REPLAY_SPEED
	if n == 0 or _replay_pos >= float(n - 1):
		_finish_replay()
		return
	_apply_replay_frame(_replay_frames[int(_replay_pos)])


func _apply_replay_frame(frame: Dictionary) -> void:
	_ball.global_position = frame["ball"]
	_ball.height          = frame["height"]
	_ball.replay_held     = frame["held"]
	_ball.queue_redraw()
	var positions: PackedVector2Array = frame["pos"]
	var facings:   PackedVector2Array = frame["fac"]
	var poses:     PackedInt32Array   = frame["pose"]
	var players := _all_players()
	for i in players.size():
		var ai := players[i] as AIPlayer
		ai.global_position = positions[i]
		ai.facing          = facings[i]
		ai.show_recorded_pose(poses[i])
		ai.redraw()


func _finish_replay() -> void:
	_ball.replay_frozen = false
	for t in _all_players():
		(t as AIPlayer).replay = false
	_replay_frames.clear()
	_hud.clear_status()
	_award_kickout(_pending_kickout_team)


# ── Result ───────────────────────────────────────────────────────────────────────

## The played match result in MatchEngine's canonical shape (see
## MatchEngine._empty_result): goals and points per team, reported separately so the
## UI can show "1-12" lines. A simulated fixture returns the same shape, so leagues,
## stats and (later) multiplayer never care which path ran.
func _build_result() -> Dictionary:
	return {
		"home_score": {"goals": _home_goals, "points": _home_points},
		"away_score": {"goals": _away_goals, "points": _away_points},
		"events": [],  # TODO: emit a scoring/card timeline once events are modelled
	}


# ── Full-time top scorers ────────────────────────────────────────────────────────

## Scorers sorted by weight (goal = 3, point = 1), best first, capped at five.
func _top_scorers() -> Array:
	var entries: Array = []
	for p in _scorers:
		var tally: Vector2i = _scorers[p]
		var ai := p as AIPlayer
		entries.append({
			"team":   ai.team,
			"jersey": ai.jersey,
			"goals":  tally.x,
			"points": tally.y,
		})
	entries.sort_custom(func(a, b):
		return (a["goals"] * 3 + a["points"]) > (b["goals"] * 3 + b["points"]))
	return entries.slice(0, 5)
