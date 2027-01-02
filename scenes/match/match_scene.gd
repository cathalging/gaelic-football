extends Node2D
## Match scene root — 15 v 15 with a match clock and player switching.
##
## Team A (home) attacks toward +x.  Team B (away) attacks toward −x.
## The human controls one Team A player and can switch to the nearest teammate.
## All other players on both teams are AI-driven (same state machine).

@onready var _ball: Ball = $Ball
@onready var _hud:  HUD  = $HUD

const HALF_LENGTH   := PitchGeometry.HALF_LENGTH   # single source of truth: PitchGeometry
const HALF_WIDTH    := PitchGeometry.HALF_WIDTH
const GOAL_HW       := PitchGeometry.GOAL_HW       # widened so low shots can score

# Referee geometry (squares, 45 m line, penalty spot, set-piece retreat) and the
# scoring now live in systems/match/referee.gd (Referee) as pure,
# node-free rules the headless sim can reuse. Reference them as Referee.<NAME>.
# A player taking a set piece / kickout has no countdown — they take it in their
# own time. An AI taker instead waits this long before kicking, so the human gets
# a beat to read the restart and react rather than being caught by an instant kick.
const AI_SET_PIECE_DELAY := 1.5  # seconds an AI taker waits before kicking
const AI_SET_PIECE_VARIES := 1.2 # …plus up to this much, at random, so it can't be timed
const AI_SET_PIECE_LIMIT := 4.0  # …and the longest it waits for somebody to get free

# ── Play / set-piece state ──────────────────────────────────────────────────────
# LIVE      — open play.
# SET_PIECE — ball placed for a free/45/penalty/kickout/sideline, counting down.
# REPLAY    — slow-motion action replay of the last couple of seconds (after a goal).
# SETTLE    — brief post-point pause: players hold, the ball is left to sail through
#             the posts (the camera follows it) before the kickout is awarded, so a
#             point isn't whisked off the line the instant it crosses.
# WHISTLE   — a foul was just whistled: the referee signals and the taker walks to the ball.
# SHOOTOUT  — penalties after extra time (see _start_shootout).
enum Play { LIVE, SET_PIECE, REPLAY, SETTLE, WHISTLE, SHOOTOUT }
var _play_state := Play.LIVE
var _sp_timer     := 0.0
var _sp_countdown := 0.0
var _sp_taker: AIPlayer = null
var _sp_label   := ""

# ── Score settle (post-point) ─────────────────────────────────────────────────--
## Seconds a point is left to sail on (real time) before the kickout is awarded.
const SCORE_SETTLE_TIME := 1.1
const GOAL_SETTLE_TIME  := 0.6   # after a goal: the ball hits the net before anybody celebrates
var _settle_timer        := 0.0
var _settle_kickout_team := 0
var _settle_then_replay := false

# ── Goal feel: screen shake + slow-motion replay ─────────────────────────────────
const GOAL_SHAKE     := 16.0    # camera shake magnitude (px) on a goal — see BroadcastCamera
const FOUL_SHAKE     := 6.0     # smaller jolt when a card is shown
const CELEBRATION_TIME := 2.3   # seconds the scorer is shown before the replay
const REPLAY_AFTER     := 0.4   # seconds after the goal that are in the replay
const GOAL_SKIP_GUARD  := 0.9   # seconds from a goal until it can be skipped, so a kick isn't a skip

@onready var _camera: BroadcastCamera = $BroadcastCamera
@onready var _crowd_audio: CrowdAudio = $CrowdAudio
@onready var _audio: MatchAudio = $MatchAudio
@onready var _impacts: MatchImpacts = $Impacts
@onready var _crowd: Node2D = $Crowd
@onready var _pitch: Node2D = $Pitch
@onready var _goals: Node2D = $Goals
@onready var _penalty_view: PenaltyView = $PenaltyView
@onready var _ceremony: MatchCeremony = $Ceremony
var _kick_preview := KickPreview.new()
var _run_guide := PlaceGuide.new()         # whom a person would send on a run at a restart
var _place_guides: Array[PlaceGuide] = []   # one for each of _own_players_here()

# The TV-style broadcast camera (follow + screen-shake) lives in its own node now —
# see scenes/match/broadcast_camera.gd. match_scene wires the ball into it on spawn
# and requests jolts via _camera.add_shake().

# A goal: the celebrations and the replay (see GoalReplay), either of which can be skipped.
var _goal_replay: GoalReplay = null
var _is_celebrating := false
var _goal_age := 0.0
var _goal_skipped := false
var _pending_kickout_team := 1

# Who scored and what every player did, for the report at the end. It only listens.
var _recorder := MatchRecorder.new()

# What is said about it, on the HUD. It only listens too.
var _commentary: Commentary = null

# ── Fouls ─────────────────────────────────────────────────────────────────────────
# A foul is either whistled or played on (FoulAdvantage decides). When it is whistled, play
# stops for a moment (Play.WHISTLE) so the foul and the referee's signal can be seen while
# the taker walks to the ball.
const WHISTLE_TIME     := 1.3    # shortest stop before the free can be taken
const FREE_KICK        := "Free kick"
const FREE_OUT         := "Free out"
const PENALTY          := "Penalty!"
const KICKOUT          := "Kickout"
const FORTY_FIVE       := "45"
## Kicks that have to be off the ground. A free can be from the hands too, and is.
const OFF_THE_GROUND: Array[String] = [KICKOUT, FORTY_FIVE, PENALTY]
const WHISTLE_MAX_TIME := 3.0    # longest wait for the taker to get there
const WHISTLE_ARRIVED  := 16.0   # px from the spot that counts as there
const STAND_BACK_SPEED := 135.0  # how fast the other team is moved back from the spot
const FOUL_SPILL_SPEED := 130.0  # speed the ball runs loose at when the carrier is knocked over
var _foul := FoulAdvantage.new()
var _card := Referee.Card.NONE   # given for the last foul and not shown yet, with who got it
var _card_words := ""
var _card_stats: PlayerMatchStats = null

# The contest for the ball in the air, or null.
var _high_ball: HighBall = null
var _flight_judged := false   # whether this flight has been looked at for one
var _contest_pressed: Array[PlayerInput] = []   # seats that have had their go
var _contest_grace := 0.0     # >0 just after one is decided, when a late press isn't a tackle
const CONTEST_GRACE := 0.25
var _official: MatchOfficial = null
var _whistle_go    := false        # a person has asked to solo and go before the free is set up
var _whistle_timer := 0.0
var _whistle_label := ""
var _whistle_spot  := Vector2.ZERO

# ── The mark (Group C) ──────────────────────────────────────────────────────────
# A clean catch from a kickout that travels beyond the 45 m line wins a free (mark).
var _advanced_mark := AdvancedMark.new()
var _throwing_in := false       # the ball is up at the start of a half
var _sp_is_foul := false        # given for a foul, and not a mark or a sideline ball
var _sp_is_mark := false        # an advanced mark, which an AI always takes a point from
var _sp_is_free := false        # a free, which can be taken as a solo and go
var _sp_ai_goes := false        # …and an AI is about to
var _sp_goes_long := false      # an AI kickout that will be driven to midfield
var _runs_held := INF   # seconds the button has been held since it sent one runner; INF when it hasn't
var _restart_runs: RestartRuns = null   # the runs for the current kickout or free (see RestartRuns)
var _kickout_pending := false   # a kickout has been taken; the first gather resolves it
var _kickout_team    := 0       # the team that kicked it out

# ── Wind (Group C) ──────────────────────────────────────────────────────────────
const WIND_MAX := 36.0   # px/s² lateral push at full strength; set once per match

# ── Tackling ──────────────────────────────────────────────────────────────────--
# Play never stops for a tackle. A person presses `tackle` when the ring on the carrier is full (see
# TackleRules); the AI rolls a seeded outcome (odds in Referee, shared with the headless
# sim), after a visible wind-up if the carrier is a person.
const TACKLE_REACH        := 45.0   # px from carrier an AI needs to tackle. Kept a
									# little above AIPlayer.TACKLE_ENGAGE_RADIUS.

var _rng := RandomNumberGenerator.new()

# The person's tackle now landing: they are lunging and the carrier is caught.
var _lunger: AIPlayer = null
var _lunge_victim: AIPlayer = null
var _lunge_outcome := TackleRules.Chance.NONE
var _lunge_phase := TackleRules.Phase.NONE

# The AI now winding up a tackle on a person.
var _windup_defender: AIPlayer = null
var _windup_victim: AIPlayer = null
var _break_in := INF      # seconds until the AI on the ball tries to break a person's tackle
var _helper: AIPlayer = null     # who comes for the ball while it is shielded
var _shielder: AIPlayer = null   # who was shielding the ball a step ago
var _break_hints := 3     # times left this match to tell people how to break one

## Game-minutes elapsed per real second. 1.0 = real-time 30-minute halves;
## higher = faster. 8.0 → ~3m45s real per half (~7.5-minute match plus breaks).
const CLOCK_SPEED   := 8.0
const MARKED := 70.0   # px within which an opponent makes shielding the ball worth a reminder
const SHOT_DEFENDER_NEAR := 130.0   # px within which a person could stop a shot (see _update_pace)
const PHYSICS_RATE  := 60   # physics steps per second of match, as in project.godot

var _home_goals  := 0
var _home_points := 0
var _away_goals  := 0
var _away_points := 0

var _match_time   := 0.0  # game-seconds elapsed this half
var _half         := 1    # 3 and 4 are extra time (see MatchEnding)
var _ending := MatchEnding.Rule.DRAW
var _penalties: Array[int] = []
var _clock_frozen := false
var _is_final := false   # for show: there is a parade, and the winners get a cup
var _parade_note := ""   # set until the parade has started
var _halftime_pause := false  # true during the half-time interval — play is suspended

# Where each team's human seats start: outfield slots handed out in this order
# (midfielders, then half-forwards, then half-backs) — never the keeper.
const _HUMAN_START_SLOTS: Array[int] = [7, 8, 10, 9, 11, 5, 4, 6]

# Per-seat marker colours (and HUD accents), chosen to read clearly against both
# most kits and each other. Seat i uses SEAT_COLORS[i].
const SEAT_COLORS: Array[Color] = [
	Color(0.20, 0.92, 0.95),   # P1 — cyan
	Color(1.00, 0.85, 0.15),   # P2 — yellow
	Color(0.95, 0.35, 0.85),   # P3 — magenta
	Color(0.55, 0.95, 0.35),   # P4 — lime
]

# Those on the pitch, each keeper first. Somebody sent off or in the sin bin is only in _everyone.
var _team_a: Array = []   # Array[AIPlayer]
var _team_b: Array = []   # Array[AIPlayer]
var _everyone: Array[Array] = [[], []]   # all fifteen of each team by place, home then away

# One PlayerInput per human seat (built from GameManager.match_config), each
# driving the AIPlayer it controls. Empty = an all-AI exhibition. Seat 0 is the
# "primary" seat the shared HUD power bar follows.
var _slots: Array = []   # Array[PlayerInput]
var _all_seats: Array = []   # the same as they were at the start, with null for those who have left

# Turn-based give-and-go: the last human passer and their team. When a teammate
# next gathers the pass, control of the receiver is handed to a different human
# on that team (or back to the passer if they're the only human). Cleared once
# the handoff resolves. See _on_player_passed / _update_human_assignment.
var _last_pass_passer: AIPlayer = null
var _last_pass_team := -1
var _last_was_hand_pass := false   # the last time the ball was struck

# Per-team tactics profiles: each club's own in a career (see _ready), the baseline
# default in Quick Play. Passed to every AIPlayer on
# spawn so behaviour is driven by data, not baked constants.
var _tactics_a: TacticsData = TacticsData.new()
var _tactics_b: TacticsData = TacticsData.new()
var _difficulties: Array[Difficulty] = [Difficulty.new(), Difficulty.new()]   # of each team's AI players

# TeamPlanner phase clock. A possession change opens a short counter/recovery
# window, after which both sides settle into their normal attacking/defensive shape.
var _phase_possession_team := -1
var _phase_possession_age := 0.0

# The two clubs contesting this match (from GameManager.match_config), or exhibition
# sides if it has none.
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
const PLAYERS_A_SIDE := 15
## Someone who plays as one person sees more of the pitch, as they are often far from the ball.
const OWN_PLAYER_ZOOM := 1.7
## The same with several people like that, who may be far apart.
const OWN_PLAYERS_ZOOM := 1.45
const RS_FLICK_ON  := 0.6       # right-stick magnitude that registers a flick
const RS_FLICK_OFF := 0.3       # must fall below this before another flick fires


## A person in goal whose shooting is this good comes up to take the 45s and the long frees.
const PLACE_KICKER := 45
const HOLD_FOR_ALL := 0.35   # seconds to hold switch_player at a restart to send everybody
## Holding switch_player in goal runs the match this many times as fast while play is at the far end …
const HURRY_SPEED := 3
## … which is this far past halfway, in px, and until the ball is back over it.
const HURRY_FROM := 60.0
## A person in goal farther than this from the ball isn't kept in view, as it would hide the play.
const KEEPER_IN_VIEW := 620.0

var _usual_zoom := 2.0
var _is_hurrying := false
var _shot_pace := ShotPace.new()

var _full_time := false
var _team_colors: Array[Color] = []
var _managed_team := -1
var _both_managed := false   # the menu can go between two managers' teams
var _kits: Array[Array] = []   # home then away: outfield, goalkeeper
## Who is on the pitch and the bench, how tired they are and each team's tactics (home, away).
var _squads: Array[MatchSquad] = []
## Sends the match to the other computers it is played from, or null if there are none.
var _live: MatchBroadcast = null
var _watched := false   # a manager is watching, and the AI plays for both teams


func _ready() -> void:
	PlayerFrames.load_all()
	var cfg: MatchConfig = GameManager.match_config
	if cfg == null:
		cfg = MatchConfig.single_player()
	_home_club  = cfg.home_club if cfg.home_club != null else Appearance.exhibition_club(0)
	_away_club  = cfg.away_club if cfg.away_club != null else Appearance.exhibition_club(1)
	_match_seed = cfg.match_seed
	_ending = cfg.ending
	_watched = cfg.is_watched()
	_hud.set_team_names(_home_club.club_name, _away_club.club_name)
	_managed_team = cfg.managed_team
	_both_managed = cfg.both_managed
	_difficulties = [Difficulty.of(cfg.level_of(0)), Difficulty.of(cfg.level_of(1))]
	_squads = [MatchSquad.of(_home_club, 0, _resolve_squad(_home_club, 0)),
			MatchSquad.of(_away_club, 1, _resolve_squad(_away_club, 1))]
	MatchSquad.even_out(_squads[0], _squads[1])
	for squad in _squads:
		squad.draw_luck(_match_seed)
		squad.can_be_hurt = _has_injuries()
		squad.reacts = cfg.is_run_by_computer(squad.team)
	if _managed_team != -1 and _watched:
		_squads[_managed_team].has_assistant = false
		if _both_managed:
			_squads[1 - _managed_team].has_assistant = false
	if not cfg.manager_peers.is_empty():   # each at their own computer
		_both_managed = false
		_managed_team = cfg.manager_peers.find(GameManager.match_line.me)
		for squad in _squads:
			squad.has_assistant = cfg.manager_peers[squad.team] == -1 or not cfg.slots_for_team(squad.team).is_empty()
	_tactics_a = _squads[0].tactics_now(_difficulties[0].adjusted(_squads[0].tactics))
	_tactics_b = _squads[1].tactics_now(_difficulties[1].adjusted(_squads[1].tactics))

	var briefs := Formation.briefs(_tactics_a, _tactics_b)
	var kits := KitRules.choose(_home_club, _away_club)
	_spawn_team(0, _team_a, briefs[0], kits.home, kits.home_keeper)
	_spawn_team(1, _team_b, briefs[1], kits.away, kits.away_keeper)
	_kits = [[kits.home, kits.home_keeper], [kits.away, kits.away_keeper]]
	_crowd.dress(kits.home, kits.away, cfg.occasion)
	_is_final = cfg.occasion != null and cfg.occasion.is_final
	_team_colors = [kits.home_label, kits.away_label]
	%BreakBoard.set_match([_home_club.club_name, _away_club.club_name] as Array[String], _team_colors, cfg.occasion)
	_hud.set_team_colors(kits.home_label, kits.away_label)
	_hud.commentary.level = GameManager.settings.commentary
	_commentary = Commentary.new(_home_club.club_name, _away_club.club_name, cfg.occasion, _match_seed)
	_commentary.said.connect(_hud.say)

	_everyone = [_team_a.duplicate(), _team_b.duplicate()]
	for ai in _team_a:
		(ai as AIPlayer).enemies = _team_b
	for ai in _team_b:
		(ai as AIPlayer).enemies = _team_a
	_take_up_tactics()
	_tire()
	_know_styles()
	# Referee signals — both teams can commit steps fouls. Illegal-tackle fouls are
	# raised directly by the tackle resolution in this script (see _on_tackle_foul).
	for ai in _team_a + _team_b:
		(ai as AIPlayer).foul_committed.connect(_on_foul)
		(ai as AIPlayer).passed.connect(_on_player_passed)
		(ai as AIPlayer).tackled.connect(func(by: AIPlayer, victim: AIPlayer) -> void:
			_recorder.tackled(by.stats, victim.stats)
			_crowd_sees_ball_won(by))

	# Seeded RNG for AI tackle resolution — avoids global randf() so the live
	# scene stays reproducible from a fixed seed (see CLAUDE.md determinism rules).
	# The match seed is mixed in so different fixtures differ while a given seed
	# reproduces exactly; seed 0 (Quick Play) leaves the original constant unchanged.
	_rng.seed = 0x6AA11 ^ _match_seed

	_pitch.wear_under(_all_thirty(), cfg.occasion.weather if cfg.occasion != null else MatchOccasion.Weather.CLOUDY)
	_audio.follow(_ball)
	_crowd_audio.follow(_ball)
	if cfg.occasion != null:
		_crowd_audio.fill(cfg.occasion)
		_pitch.add_sibling(MatchWeather.new(cfg.occasion, _pitch, _crowd))
		if not _is_final:   # the board of the parade says it all
			_hud.show_occasion(cfg.occasion)

	_impacts.set_up(_all_thirty(), _audio, _pitch, cfg.occasion)
	_impacts.felt.connect(_on_impact_felt)

	_usual_zoom = _camera.zoom.x
	%WatchBar.visible = false
	_ceremony.set_up(_all_thirty(), _crowd, _camera, _hud, %BreakBoard)
	for team in 2:
		var captain := DressingRoom.captain_place(_club_of(team)) if _club_of(team) != null else -1
		if captain != -1:
			_ceremony.captains[team] = captain
	%BreakBoard.stay_above = %WatchBar
	_setup_slots()
	_ceremony.prompt = _break_prompt()
	if _managed_team != -1 and _club_of(_managed_team) != null and _club_of(_managed_team).id > 0 \
			or _captains_team_here() != -1:
		_ceremony.talk_prompt = "%s to talk to your team" % ControlNames.of("pause", _slots.is_empty() or _slots[0].is_keyboard)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)

	_official = MatchOfficial.new()
	_official.ball    = _ball
	_official.players = _all_players()
	_official.kit     = kits.referee
	_official.card_shown.connect(_hud.show_card)
	add_child(_official)
	_official.take_position()
	_goal_replay = GoalReplay.new(_ball, _all_thirty(), _official)
	_goals.ball = _ball

	add_child(_kick_preview)
	for seat in _own_players_here():
		_place_guides.append(PlaceGuide.new())
		add_child(_place_guides[-1])
	add_child(_run_guide)
	_penalty_view.set_up(_all_thirty(), _ball, _goals, _kick_preview, _crowd, _pitch,
			cfg.occasion != null and cfg.occasion.is_evening)
	_penalty_view.changed.connect(_turn_controls)
	_ball.released.connect(_on_ball_struck)
	_ball.gathered.connect(func(by: Node2D) -> void:
		var player := by as AIPlayer
		_recorder.gathered(player.stats, player.global_position.x * player._attack_dir.x))

	_setup_wind()
	if _is_final:
		_wait_for_parade(cfg.occasion)
	else:
		_throw_in()
		_say_first_words()

	if _watched:
		%WatchBar.visible = true
		%WatchBar.focus_speed()

	_hud.update_score(0, 0, 0, 0)
	_hud.set_clock("H1  00:00")
	_hud.setup_minimap(_team_a, _team_b, _ball, HALF_LENGTH, HALF_WIDTH)

	# Wire the ball into the broadcast camera and snap it onto the projected ball so it
	# doesn't swoop in. The camera then drives its own follow + shake each frame.
	_camera.ball = _ball
	_camera.make_current()
	_camera.global_position = PitchProjection.ground(_ball.global_position)
	var first := FirstUse.new()
	first.position = _camera.global_position
	add_child(first)
	_connect_computers()


## In a match played from several computers, let the others follow it.
func _connect_computers() -> void:
	if GameManager.match_line != null:
		_live = MatchBroadcast.new(self, GameManager.match_line)
		add_child(_live)


## Pick a steady match wind from the seeded RNG and tell the ball about it. Drawn
## once at kick-off so it's deterministic for the match.
func _setup_wind() -> void:
	var angle := _rng.randf_range(0.0, TAU)
	var strength := _rng.randf_range(0.4, 1.0) * WIND_MAX
	_ball.wind = Vector2.RIGHT.rotated(angle) * strength


## What everyone should know as play starts. Each computer has its own words, for the players there.
func _say_first_words() -> void:
	var styles := _style_words()
	if _own_players_here().is_empty():
		_hud.show_words("Wind %s" % ("→" if _ball.wind.x >= 0.0 else "←") + styles, 2.0 if styles == "" else 3.5)
	else:
		_hud.show_words(_own_player_intro() + styles, 4.0 if styles == "" else 5.0)


## A line for each team that has a style of its own: "Kerry: Long ball".
func _style_words() -> String:
	var out := ""
	for squad in _squads:
		if squad.reacts and squad.tactics.style != TeamStyle.Kind.NONE:
			out += "\n%s: %s" % [_club_of(squad.team).club_name, TeamStyle.name_of(squad.tactics)]
	return out


func _unhandled_input(event: InputEvent) -> void:
	# Pause from any device opens the menu. Per-seat switch and tackle are
	# polled per device in _poll_seat_actions so each player drives only their own.
	if event.is_action_pressed("pause"):
		_open_menu()


## Stop for a player who has switched to another window. A match nobody plays in goes on, and so
## does one with people at other computers.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not _has_others():
		_stop_for_seat("")


## A controller has come out, or run flat, while it was playing.
func _on_joy_connection_changed(device: int, connected: bool) -> void:
	for s in _slots:
		var slot := s as PlayerInput
		if not connected and not slot.is_away and not slot.is_keyboard and slot.device == device:
			_stop_for_seat("%s's controller has been disconnected." % slot.label)


## Open the menu because somebody can't play on, with `words` to say why.
func _stop_for_seat(words: String) -> void:
	if _slots.is_empty() or _full_time or get_tree().paused:
		return
	_open_menu()
	%MatchMenu.tell(words)


## A contact, for the controllers of the people at this computer whose player it was.
func _on_impact_felt(player: AIPlayer, weak: float, strong: float, seconds: float) -> void:
	if not GameManager.settings.rumble:
		return
	for s in _slots:
		if (s as PlayerInput).controlled == player and not (s as PlayerInput).is_away:
			_device_of(s).rumble(weak, strong, seconds)


## What somebody at this computer plays with.
func _device_of(seat: PlayerInput) -> PlayerInput:
	return seat


func _exit_tree() -> void:
	_set_speed(1)
	GameManager.settings.hints.save()


# ── Match menu and speed ───────────────────────────────────────────────────────

func _open_menu() -> void:
	if _full_time:
		_leave()
		return
	get_tree().paused = true
	var warning := "" if GameManager.career_mode == GameManager.CareerMode.NONE \
			else "This match won't count. Press again to leave."
	if _live != null:
		_live.hold(MatchLine.HOST, true)
	if _has_others():
		warning = "This ends the match for everybody. Press again to leave."
	%MatchMenu.open(_score_line(), warning, _report(), _team_colors,
			-1 if _both_managed else _managed_team)
	_show_managed_team()
	if %BreakBoard.visible:
		%MatchMenu.open_talk()


## Whether anybody follows the match from another computer.
func _has_others() -> bool:
	var line := GameManager.match_line
	return line != null and (not line.is_host() or not line.others.is_empty())


func _show_managed_team() -> void:
	if _managed_team != -1:
		var kits: Array[KitData] = []
		kits.assign(_kits[_managed_team])
		%MatchMenu.show_team(_squads[_managed_team], _recorder.minute, kits,
				_club_of(_managed_team).club_name if _both_managed else "")
		if not _both_managed:
			%MatchMenu.show_opponent(_club_of(1 - _managed_team).club_name,
					_squads[1 - _managed_team].tactics_now())
	elif _captains_team_here() != -1:
		%MatchMenu.show_talk(_squads[_captains_team_here()])


## The team of somebody at this computer who is on the pitch as its captain, in a Player Career, or -1.
func _captains_team_here() -> int:
	return _captains_team(_own_players_here())


func _captains_team(seats: Array[PlayerInput]) -> int:
	for seat in seats:
		if seat.controlled != null and _club_of(seat.team) != null and _club_of(seat.team).captain == seat.player_id:
			return seat.team
	return -1


## The same for the computer `peer`.
func captains_team_at(peer: int) -> int:
	return _captains_team(_own_player_seats().filter(func(s: PlayerInput) -> bool: return s.peer == peer))


## The other manager has a turn at the menu.
func _on_other_team_requested() -> void:
	_managed_team = 1 - _managed_team
	_show_managed_team()


func _on_menu_closed() -> void:
	if _live != null:
		_live.hold(MatchLine.HOST, false)   # which carries on once nobody holds it
	else:
		carry_on()


## Start again after a pause.
func carry_on() -> void:
	get_tree().paused = false
	for s in _slots:
		(s as PlayerInput).release_all()   # they may have let go of a button since
	if _watched:
		%WatchBar.focus_speed()


func _leave() -> void:
	get_tree().paused = false
	if _live != null:
		_live.finish()
	GameManager.leave_match()


## Slow down a little while a shot is lined up that a person takes, or is near enough to stop. Each
## step is shorter rather than there being fewer of them, so it stays smooth, and at other computers too.
func _update_pace(delta: float) -> void:
	if _watched or Engine.time_scale > 1.0:
		return
	var is_to_save := _slots.any(func(s: PlayerInput) -> bool:
		return s.controlled != null and (s.controlled as AIPlayer).saves_by_hand() and (s.controlled as AIPlayer).is_shot_coming())
	_shot_pace.advance(delta / Engine.time_scale, _is_shot_on(),
			ShotPace.LONGEST + (ShotPace.TO_SAVE if is_to_save else 0.0))
	Engine.time_scale = _shot_pace.pace


func _is_shot_on() -> bool:
	if _play_state == Play.LIVE and _slots.any(func(s: PlayerInput) -> bool:
			return s.controlled != null and _is_shot_at(s.controlled as AIPlayer)):
		return true
	var shooter := _current_carrier()
	if shooter == null or _play_state != Play.LIVE or _halftime_pause or not shooter.is_shooting():
		return false
	if shooter.is_human_controlled:
		return shooter.is_lining_up()
	return _slots.any(func(s: PlayerInput) -> bool:
		var them := s.controlled as AIPlayer
		return them != null and them.team != shooter.team \
				and them.global_position.distance_to(shooter.global_position) < SHOT_DEFENDER_NEAR)


## True while a shot at goal is on its way to a person who has to save it, or somebody is about to have one.
func _is_shot_at(keeper: AIPlayer) -> bool:
	if not keeper.saves_by_hand():
		return false
	var shooter := _current_carrier()
	return keeper.is_shot_coming() or (shooter != null and shooter.team != keeper.team and shooter.is_going_for_goal() \
			and shooter.global_position.distance_to(keeper.global_position) < Goalkeeping.READ_RANGE)


## Run the match `speed` times as fast. The physics runs that many more times a second, so
## each step is as long as ever and the match plays out the same.
func _set_speed(speed: int) -> void:
	_shot_pace = ShotPace.new()
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = PHYSICS_RATE * speed
	Engine.max_physics_steps_per_frame = 8 * speed


## A person in goal has little to do while play is at the other end, so they can hurry it along. Only when
## nobody else plays in the match.
func _update_hurry() -> void:
	var from := 0.0 if _is_hurrying else HURRY_FROM
	var wanted := _can_hurry(from) and (_slots[0] as PlayerInput).pressed("switch_player")
	if wanted != _is_hurrying:
		_is_hurrying = wanted
		_set_speed(HURRY_SPEED if wanted else 1)


func _can_hurry(from: float = HURRY_FROM) -> bool:
	if _slots.size() != 1 or _live != null or _halftime_pause or _full_time:
		return false
	var own := (_slots[0] as PlayerInput).controlled as AIPlayer
	return own != null and own.is_own_player and own.is_keeper and not own.is_carrying \
			and _play_state not in [Play.REPLAY, Play.SHOOTOUT] and own != _sp_taker \
			and _ball.global_position.x * own._attack_dir.x > from


func _on_speed_chosen(speed: int) -> void:
	_set_speed(speed)


## The same when the speed was chosen at another computer.
func show_speed(speed: int) -> void:
	_set_speed(speed)
	%WatchBar.show_speed(speed)


func _physics_process(delta: float) -> void:
	# Per-seat switch / tackle / flick (the handlers gate themselves by play state).
	_poll_seat_actions()
	_update_hurry()
	_update_pace(delta)
	_tick_clock(delta)
	_contest_grace = maxf(0.0, _contest_grace - delta)
	if _play_state == Play.REPLAY:
		_check_goal_skip(delta)
		return
	_impacts.watch(_current_carrier(), _play_state == Play.LIVE and not _halftime_pause, delta)
	if _play_state == Play.SETTLE:
		_tick_settle(delta)
		return
	if _play_state == Play.WHISTLE:
		_tick_whistle(delta)
		return
	if _play_state == Play.SET_PIECE:
		_goal_replay.record()   # a free or a penalty may go straight in
		_tick_set_piece(delta)
		return
	if _play_state == Play.SHOOTOUT:
		_tick_shootout(delta)
		return
	if _halftime_pause:
		# The whole match is suspended during the interval (see _on_half_over).
		if _parade_note != "":
			_hold_parade()
		_tick_break(delta)
		_update_hud_indicators()
		return
	_goal_replay.record()
	_check_kickout_out()
	_update_high_ball()
	if _throwing_in and _high_ball == null:
		_end_throw_in()
	_check_pass_cut(delta)
	_resolve_pickups()
	_update_restart_runs(delta)
	_update_team_phases(delta)
	_update_ball_chasers(delta)
	_update_human_assignment()
	_tick_lunge()
	_ai_tackles(delta)
	_ai_breaks(delta)
	_watch_shield()
	_update_blocks(delta)
	_update_tackle_ring()
	_check_shot_block(delta)
	_check_keeper_save()
	_check_scoring()
	_watch_penalty(delta)
	if _play_state != Play.LIVE:
		return   # a score just fired (→ SETTLE / REPLAY); don't also run mark/OOB this frame
	_check_mark()
	_tick_advantage(delta)
	if _play_state != Play.LIVE:
		return   # whistled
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
		_keep_halves(roster)


## Have a team keep enough players in each half.
func _keep_halves(roster: Array) -> void:
	var progress := PackedFloat32Array()
	var is_busy := PackedByteArray()
	for ai: AIPlayer in roster:
		progress.append(ai.global_position.x * ai._attack_dir.x)
		is_busy.append(int(ai.is_human_controlled or ai.is_carrying or ai.is_ball_chaser))
	var orders := HalfwayRule.orders(progress, is_busy)
	for i in roster.size():
		(roster[i] as AIPlayer).half_order = orders[i]


func _process(delta: float) -> void:
	_update_kick_preview()
	if _play_state == Play.REPLAY:
		_tick_replay(delta)
	_update_view()
	_update_place_guides(delta)
	_update_run_guide()
	_update_control_bar(delta)
	for s in _slots:
		var slot := s as PlayerInput
		slot.switch_timer = maxf(0.0, slot.switch_timer - delta)


## Run the clock. In step with the physics, not the frames drawn, so that players tire and
## substitutes come on at the same moment whatever the speed.
func _tick_clock(delta: float) -> void:
	if _clock_frozen or _play_state != Play.LIVE:
		return
	_match_time = minf(_match_time + delta * CLOCK_SPEED, MatchEnding.seconds(_half))
	var before := _recorder.minute
	_recorder.set_clock(_half, _match_time)
	if _recorder.minute != before:
		_see_injuries()
		_tire()
		_stir_crowd()
		_show_absences()
	_recorder.hold(_ball.carrier.team if _ball.carrier != null else -1, delta)
	_update_clock_display()
	if _is_time_up() and not _is_shot_in_air():
		_on_half_over()


func _is_time_up() -> bool:
	return _match_time >= MatchEnding.seconds(_half)


## The referee lets a shot that is on its way finish before blowing for the end of a half.
func _is_shot_in_air() -> bool:
	return _ball.ball_state == Ball.State.FLYING and _ball.shooter != null


# ── Spawning ───────────────────────────────────────────────────────────────────

func _spawn_team(team_id: int, roster: Array, places: Array,
		kit: KitData, keeper_kit: KitData) -> void:
	_squads[team_id].line_out(_recorder)
	for i in Formation.SIZE:
		var ai     := AIPlayer.new()
		ai.team    = team_id
		ai.jersey  = i + 1   # 1 = GK … 15 = full forward (see Formation)
		ai.is_keeper = i == 0   # roster index 0 is the goalkeeper
		ai.ball    = _ball
		ai.tactics = _tactics_a if team_id == 0 else _tactics_b
		ai.difficulty = _difficulties[team_id]
		ai.shirt   = i + 1
		ai.data    = _squads[team_id].players[i]   # PlayerData → on-pitch quality
		ai.match_seed = _match_seed
		ai.stats   = _squads[team_id].stats[i]
		ai.look    = Appearance.look_of(ai.data)
		ai.kit     = keeper_kit if ai.is_keeper else kit
		var shape  := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = AIPlayer.PLAYER_RADIUS
		shape.shape   = circle
		ai.add_child(shape)
		ai.global_position = (places[i] as PlayerBrief).home
		add_child(ai)
		roster.append(ai)
	for ai in roster:
		(ai as AIPlayer).teammates = roster


func _club_of(team: int) -> ClubData:
	return _home_club if team == 0 else _away_club


## Build the 15-man squad (Array[PlayerData]) for a team, indexed to match the
## formation arrays: 0 = GK, 1–6 backs, 7–8 midfield, 9–14 forwards. A career match
## passes a ClubData whose squad supplies each player's attributes, and so does Quick Play
## (PlayerFactory.give_side). A partial club squad is padded with average players, who
## have 50 for everything, which is what the match is tuned for.
func _resolve_squad(club: ClubData, team_id: int) -> Array:
	var src: Array = club.squad if club != null else []
	var out: Array = []
	for i in Formation.SIZE:
		if i < src.size() and src[i] != null:
			out.append(src[i])
		else:
			var pd := PlayerData.new()
			pd.position     = _placeholder_position(i)
			pd.foot         = PlayerFactory.foot_of(i + 1)
			pd.jump         = PlayerFactory.jump_of(i + 1)
			pd.display_name = "%s %d" % ["Home" if team_id == 0 else "Away", i + 1]
			out.append(pd)
	return out


## The on-pitch position string for formation index `i` (see Formation),
## used when synthesising a placeholder squad.
func _placeholder_position(i: int) -> String:
	if i == 0:
		return "GK"
	if i <= 6:
		return "DEF"
	if i <= 8:
		return "MID"
	return "FWD"


# ── Places and man-marking ───────────────────────────────────────────────────────

## Give everyone their place in the team and their man from the two teams' tactics. Where both
## teams have the same number in a line, each has a man. A spare player holds a zone.
func _take_up_tactics() -> void:
	var briefs := Formation.briefs(_tactics_a, _tactics_b, [_squads[0].empty_places(), _squads[1].empty_places()])
	for ai: AIPlayer in _all_thirty():
		ai.brief = briefs[ai.team][ai.jersey - 1]
		ai.home_position = ai.brief.home
		ai.opponent = _everyone[1 - ai.team][ai.brief.opponent - 1]
		if ai.opponent.is_off:
			ai.opponent = null
		ai.mark_target = ai.opponent if ai.brief.marks else null


# ── The managers ────────────────────────────────────────────────────────────────

## An order from the manager in the match menu (see MatchSquad).
func _on_order_given(kind: String, numbers: Array[int]) -> void:
	if _managed_team != -1:
		give_order(_managed_team, kind, numbers)
	elif kind == MatchSquad.HALF_TIME_TALK and _captains_team_here() != -1:
		give_order(_captains_team_here(), kind, numbers)
	_show_managed_team()


## The same from the manager of either team, who may be at another computer.
func give_order(team: int, kind: String, numbers: Array[int]) -> void:
	var squad := _squads[team]
	var d := ManagerDecision.make(kind, _club_of(team), numbers)
	if not squad.order(d, _recorder.minute):
		return
	_recorder.report.orders.append(d)
	_use_tactics(team)
	if _play_state == Play.SET_PIECE:
		_make_changes()
		_report()   # gives the new players a rating


## Play from here on as the team's tactics now are.
func _use_tactics(team: int) -> void:
	var squad := _squads[team]
	var now := squad.tactics_now(_difficulties[team].adjusted(squad.tactics))
	if team == 0:
		_tactics_a = now
	else:
		_tactics_b = now
	for t in _all_thirty():
		(t as AIPlayer).tactics = _tactics_a if (t as AIPlayer).team == 0 else _tactics_b
	_take_up_tactics()


## Somebody playing asks their whole team to attack, press or sit back, or to stop if it was doing that already.
## Not for whoever plays as one player, who isn't in charge of the others.
func _poll_quick_tactics() -> void:
	if not _can_ask_team():
		return
	for slot: PlayerInput in _slots:
		for action in QuickTactics.ACTIONS:
			if slot.player_id == 0 and slot.just_pressed(action):
				var kind := QuickTactics.ACTIONS[action]
				_ask_team(slot.team, kind if _squads[slot.team].quick != kind else QuickTactics.Kind.NONE)


func _can_ask_team() -> bool:
	return not _halftime_pause and not _full_time and _play_state not in [Play.REPLAY, Play.SHOOTOUT]


func _ask_team(team: int, kind: QuickTactics.Kind) -> void:
	if _squads[team].quick == kind:
		return
	_squads[team].ask_for(kind, _recorder.minute)
	_use_tactics(team)
	_hud.show_quick(team, kind)


## The ball is dead: each team makes its changes.
func _make_changes() -> void:
	var lead := _lead()
	var all_news: PackedStringArray = []
	for squad in _squads:
		var roster := _everyone[squad.team]
		var seen := _recorder.report.events.size()
		var changed := squad.make_changes(_recorder)
		for move in squad.moves:
			_trade_spots(roster[move.x], roster[move.y])
		for place in changed:
			var p := squad.players[place]
			(roster[place] as AIPlayer).become(p, squad.stats[place], squad.shirt_of(p))
			(roster[place] as AIPlayer).ability = squad.ability_in_play(place, _recorder.minute)
		var news: PackedStringArray = squad.news
		var is_new_stance := squad.read_score(lead if squad.team == 0 else -lead, _recorder.minute)
		if is_new_stance or (squad.has_style() and not changed.is_empty()):
			_use_tactics(squad.team)
		if is_new_stance:
			if squad.stance != LateGame.Stance.USUAL:
				news.append(LateGame.words(squad.stance))
		for event: MatchEvent in _recorder.report.events.slice(seen):
			if event.kind != MatchEvent.Kind.SUBSTITUTION:
				continue
			news.append("%s on for %s" % [event.player_name.get_slice(" ", 1),
					event.other_name.get_slice(" ", 1)])
		if not news.is_empty():
			all_news.append("%s\n%s" % [_club_of(squad.team).club_name, "\n".join(news)])
	for squad in _squads:
		for p in squad.returned:
			if p in squad.players:   # or a substitute has taken their place already
				_commentary.came_back(squad.stats[squad.players.find(p)])
	if not all_news.is_empty():
		_hud.show_event("\n".join(all_news), 3.5)
	_see_absences()
	_know_styles()
	if _live != null:
		_live.tell_line_up()
	_seat_own_players()


## Two players have swapped places in their team. Each place is a node, so for the players to stay where they are
## the nodes have to swap, and so do the people who have them.
func _trade_spots(a: AIPlayer, b: AIPlayer) -> void:
	if a.is_set_piece_taker or b.is_set_piece_taker:
		return   # the free has been set up: as before, they change on the spot
	var spot := a.global_position
	var way := a.facing
	a.global_position = b.global_position
	a.facing = b.facing
	b.global_position = spot
	b.facing = way
	for slot: PlayerInput in _slots:
		if slot.player_id == 0 and slot.controlled in [a, b]:
			var other := b if slot.controlled == a else a
			_release(slot)
			if other.input == null:
				_assign(slot, other)
			break


## Take in who is off the pitch, in the sin bin or for good, and who is hurt.
func _see_absences() -> void:
	var is_different := false
	for squad in _squads:
		for ai: AIPlayer in _everyone[squad.team]:
			ai.is_hurt = ai.data in squad.hurt
			var is_off := squad.away.has(ai.data)
			var for_good := is_off and squad.away[ai.data] == MatchSquad.NEVER
			if is_off == ai.is_off and for_good == ai.is_off_for_good:
				continue
			is_different = true
			if is_off:
				ai.leave_pitch(for_good)
			else:
				ai.come_back()
	_show_absences()
	if not is_different:
		return
	_end_high_ball()   # it goes by places in the list of everybody
	for team in 2:   # in place, because players and the minimap hold on to these arrays
		(_team_a if team == 0 else _team_b).assign(_everyone[team].filter(
				func(p: AIPlayer) -> bool: return not p.is_off))
	_official.players = _all_players()
	_take_up_tactics()
	_free_seats()


## People don't keep a player who has gone off.
func _free_seats() -> void:
	for slot: PlayerInput in _slots:
		var ai := slot.controlled as AIPlayer
		if slot.player_id == 0 and (ai == null or ai.is_off):
			_release(slot)
			_assign(slot, _nearest_free_teammate(slot, _ball.global_position))


## Who is off, on the scoreboard.
func _show_absences() -> void:
	var out: Array = []
	for squad in _squads:
		for p: PlayerData in squad.away:
			var left := squad.away[p] - _recorder.minute
			out.append([squad.team, squad.shirt_of(p), -1 if squad.away[p] == MatchSquad.NEVER else maxi(left, 0)])
	_hud.show_absences(out)


## Whether players can get hurt here.
func _has_injuries() -> bool:
	return true


## Somebody may have pulled up. They go on as best they can until the ball is dead, so that play never stops for it.
func _see_injuries() -> void:
	for squad in _squads:
		var p := squad.injury_at(_recorder.minute, _recorder)
		if p == null:
			continue
		var stats := squad.stats[squad.players.find(p)]
		_hud.show_event("%s is hurt%s" % [stats.player_name.get_slice(" ", 1) if p.id != 0 else stats.player_name,
				"" if squad.has_cover(squad.players.find(p)) else "\nNobody is left to come on"], 2.0)
		_commentary.hurt(stats)
		_see_absences()
		if _live != null:
			_live.tell_line_up()


## Work out what everyone is known for in this match. Call it whenever somebody new comes on.
func _know_styles() -> void:
	var everyone: Array[PlayerData] = []
	everyone.assign(_all_players().map(func(ai: AIPlayer) -> PlayerData: return ai.data))
	for t in _all_players():
		(t as AIPlayer).style = PlayerStyle.among((t as AIPlayer).data, everyone)


## Everyone plays a little worse as they tire.
func _tire() -> void:
	for t in _all_players():
		var ai := t as AIPlayer
		ai.ability = _squads[ai.team].ability_in_play(ai.jersey - 1, _recorder.minute)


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
		var pi := _make_seat(slot_data, i)
		if pi.player_id != 0:
			_slots.append(pi)
			continue   # _seat_own_players() finds their player
		var roster: Array = _team_a if slot_data.team == 0 else _team_b
		var slot_idx: int = _HUMAN_START_SLOTS[used[slot_data.team] % _HUMAN_START_SLOTS.size()]
		used[slot_data.team] += 1
		_assign(pi, roster[slot_idx] as AIPlayer)
		_slots.append(pi)
	_all_seats = _slots.duplicate()
	_seat_own_players()
	_hud.setup_player_hud(_slots)
	_hud.quick_told.connect(func(kind: int) -> void:
		UiAudio.play(&"accept" if kind != QuickTactics.Kind.NONE else &"back"))


## The input for `seat`, which has `place` in the match's list of them.
func _make_seat(seat: MatchPlayerSlot, place: int) -> PlayerInput:
	var pi := _make_input(seat)
	pi.peer          = seat.peer
	pi.any_device    = seat.any_device
	pi.is_keyboard   = seat.is_keyboard
	pi.device        = seat.device_id
	pi.team          = seat.team
	pi.marker_color  = SEAT_COLORS[place % SEAT_COLORS.size()]
	pi.label         = seat.person if seat.person != "" else "P%d" % (place + 1)
	pi.player_id     = seat.player_id
	pi.target        = seat.target
	pi.target_amount = seat.target_amount
	add_child(pi)
	for p in _club_of(pi.team).squad:
		if pi.player_id != 0 and p.id == pi.player_id:
			pi.label = p.display_name.get_slice(" ", 1)
			_squads[pi.team].keep.append(p)
	return pi


func _make_input(seat: MatchPlayerSlot) -> PlayerInput:
	var is_here := GameManager.match_line == null or seat.peer == GameManager.match_line.me
	var out := PlayerInput.new() if is_here else FrameInput.new()
	out.is_away = not is_here
	return out


## Someone's computer has gone: the AI takes over their player.
func remove_seat(slot: PlayerInput) -> void:
	_release(slot)
	_slots.erase(slot)
	_all_seats[_all_seats.find(slot)] = null
	slot.queue_free()
	_hud.setup_player_hud(_slots)
	if _roaming_humans_on(slot.team).is_empty():
		_ask_team(slot.team, QuickTactics.Kind.NONE)   # there is nobody left to stop it
	_show_own_view()


## Somebody whose seat was taken away is back in it.
func return_seat(place: int) -> void:
	if _all_seats[place] != null:
		return
	var slot := _make_seat(GameManager.match_config.slots[place], place)
	_all_seats[place] = slot
	_slots.assign(_all_seats.filter(func(s: Variant) -> bool: return s != null))
	_hud.setup_player_hud(_slots)
	if slot.player_id != 0:
		_seat_own_players()
	else:
		_assign(slot, _nearest_free_teammate(slot, _ball.global_position))


## Give each seat that plays as one person that person, or nobody while they are off the pitch.
## Call it whenever somebody new comes on.
func _seat_own_players() -> void:
	for s in _slots:
		var slot := s as PlayerInput
		if slot.player_id == 0:
			continue
		var own: AIPlayer = null
		for t in (_team_a if slot.team == 0 else _team_b):
			if (t as AIPlayer).data.id == slot.player_id:
				own = t as AIPlayer
		if own != slot.controlled:
			_release(slot)
			_assign(slot, own)
	_show_own_view()


## The camera goes closer for people here who play as one player and are on the pitch. While all such
## people are off, at every computer, the match can be speeded up.
func _show_own_view() -> void:
	if _own_player_seats().is_empty():
		return
	var is_anybody_on := _own_player_seats().any(func(s: PlayerInput) -> bool: return s.controlled != null)
	if _watched == is_anybody_on:
		_set_watching(not is_anybody_on)
	if not _camera.is_close_up():
		_camera.show_play_at(_play_zoom())


## How close the camera is in play.
func _play_zoom() -> float:
	match _own_players_on():
		0: return _usual_zoom
		1: return OWN_PLAYER_ZOOM
	return OWN_PLAYERS_ZOOM


## How many people here who play as one player are on the pitch.
func _own_players_on() -> int:
	return _own_players_here().filter(func(s: PlayerInput) -> bool: return s.controlled != null).size()


## Show or hide the speed controls, for someone with no part in the match for now.
func _set_watching(on: bool) -> void:
	_watched = on
	%WatchBar.visible = on
	if on:
		%WatchBar.focus_speed()
	else:
		get_viewport().gui_release_focus()
		_set_speed(1)
		%WatchBar.show_speed(1)


func _own_player_intro() -> String:
	var seats := _own_players_here()
	const HOW := "\nPress pass to call for the ball\nWhite arrow: they can find you"
	if seats.size() > 1:
		var lines: Array[String] = []
		for s in seats:
			lines.append("%s: %s" % [s.label, "number %d" % (s.controlled as AIPlayer).shirt \
					if s.controlled != null else "on the bench"])
		return "\n".join(lines) + HOW
	var seat := seats[0]
	if seat.controlled != null and (seat.controlled as AIPlayer).is_keeper:
		return ControlNames.fill_in("You are %s, in goal\nThe kickouts are yours\nHold {switch_player} to speed up play at the far end" \
				% seat.label, _is_at_keyboard(seat), false)
	if seat.controlled != null:
		return "You are %s, number %d" % [seat.label, (seat.controlled as AIPlayer).shirt] + HOW
	return "You start on the bench" if _squads[seat.team].bench.any(func(p: PlayerData) -> bool:
		return p.id == seat.player_id) else "You are not in the squad today"


## The seats of people who each play as one player.
func _own_player_seats() -> Array[PlayerInput]:
	var out: Array[PlayerInput] = []
	for s in _slots:
		if (s as PlayerInput).player_id != 0:
			out.append(s)
	return out


## Those of them who are at this computer.
func _own_players_here() -> Array[PlayerInput]:
	return _own_player_seats().filter(func(s: PlayerInput) -> bool: return not s.is_away)


## Human seats on `team` that can take over any player, in seat order.
func _roaming_humans_on(team: int) -> Array:
	return _humans_on(team).filter(func(s: PlayerInput) -> bool: return s.player_id == 0)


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
## take the target off any other seat, and wire the new one. They always get a full dash, so a
## switched-to player can immediately make a decisive break after winning the ball.
func _assign(slot: PlayerInput, target: AIPlayer) -> void:
	if target == null or slot.controlled == target:
		return
	_release(slot)
	var other := _slot_controlling(target)
	if other != null and other != slot:
		other.controlled = null   # _ensure_seats_assigned will re-seat it next frame
	target.cancel_windup()
	target.is_human_controlled = true
	target.is_selected         = true
	target.input               = slot
	target.marker_color        = slot.marker_color
	target.is_own_player       = slot.player_id != 0
	target.refill_dash()
	target.reset_tackle_chance()
	slot.controlled = target


## Give the seat's player back to the AI.
func _release(slot: PlayerInput) -> void:
	if slot.controlled == null:
		return
	var prev := slot.controlled as AIPlayer
	prev.is_human_controlled = false
	prev.is_selected         = false
	prev.is_own_player       = false
	prev.input               = null
	prev.marker_color        = AIPlayer.C_MARKER
	prev.cancel_windup()
	slot.controlled = null


## Switching grabs the seat's teammate closest to the ball — or to the opposition
## carrier, if there is one — skipping anyone another human already controls.
## Repeated presses within SWITCH_CYCLE_TIME step out to the next-closest. Under a high ball it is
## where the ball will land that counts, as the ball itself may still be at the other end. While the other side
## take a restart there is time to choose, so presses go on through the whole team, however slowly they come.
func _switch_player(slot: PlayerInput) -> void:
	if _is_facing_restart(slot):
		_switch_at_restart(slot)
		return
	if _play_state != Play.LIVE:
		return   # control stays put during our own set pieces, settles and replays
	var ref_pos := _high_ball.spot if _high_ball != null else _ball.global_position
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


## True while the other side have a free, a kickout or the like to take.
func _is_facing_restart(slot: PlayerInput) -> bool:
	return _play_state in [Play.SET_PIECE, Play.WHISTLE] and _sp_taker != null and slot.team != _sp_taker.team


## The next of the seat's team, from the ball outwards, or from halfway for a kickout, which is where a long one
## drops. Whoever they started with comes last, and then it goes round again.
func _switch_at_restart(slot: PlayerInput) -> void:
	if slot.switch_cycle.is_empty():
		var from := _whistle_spot if _play_state == Play.WHISTLE \
				else Vector2.ZERO if _ball.kickout_team != -1 else _sp_taker.global_position
		slot.switch_cycle = _switch_shortlist(slot, from, PLAYERS_A_SIDE)
		if slot.controlled != null:
			slot.switch_cycle.append(slot.controlled)
		slot.switch_index = -1
	for i in slot.switch_cycle.size():
		slot.switch_index = (slot.switch_index + 1) % slot.switch_cycle.size()
		var next := slot.switch_cycle[slot.switch_index] as AIPlayer
		if next != slot.controlled and _slot_controlling(next) == null:
			_assign(slot, next)
			return


func _forget_switches() -> void:
	for slot: PlayerInput in _slots:
		slot.switch_cycle = []


## The carrier on the team opposing `team`, if any.
func _opponent_carrier_of(team: int) -> AIPlayer:
	for t in (_team_b if team == 0 else _team_a):
		if (t as AIPlayer).is_carrying:
			return t as AIPlayer
	return null


## The seat's outfielders nearest `ref_pos`, closest first — excluding the keeper,
## the seat's current player, and anyone another human already controls (no
## poaching another player's man).
func _switch_shortlist(slot: PlayerInput, ref_pos: Vector2, most := 3) -> Array:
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
	return pool.slice(0, most)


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
## state (the handler gates itself); switching while play is LIVE, or the other side have a restart to take.
func _poll_seat_actions() -> void:
	_poll_quick_tactics()
	for s in _slots:
		var slot := s as PlayerInput
		if _is_contest_open():
			if slot.just_pressed("tackle"):
				_on_contest_pressed(slot, false)
			elif slot.just_pressed("pass"):
				_on_contest_pressed(slot, true)
		elif slot.just_pressed("tackle") and _contest_grace <= 0.0:
			_on_tackle_pressed(slot)
	for s in _slots:
		var slot := s as PlayerInput
		if _play_state == Play.SET_PIECE and _sp_taker != null and slot.controlled == _sp_taker:
			_poll_restart_runs(slot)
		if _play_state != Play.LIVE and not _is_facing_restart(slot):
			continue
		var on := slot.controlled as AIPlayer
		if on != null and slot.just_pressed("sprint"):
			_ask_for_return(slot, on)
		if on != null and on.is_carrying:
			if slot.just_pressed("switch_player") and on.send_runner(on.aim_dir) == null:
				_hud.show_event("Nobody there to send", 0.8)
			continue
		if slot.player_id != 0 or _penalty_view.is_open:
			continue
		var stays := _is_under_high_ball(slot.controlled as AIPlayer)
		if slot.just_pressed("switch_player") and not stays:
			_switch_player(slot)
		var dir := slot.flick(RS_FLICK_ON, RS_FLICK_OFF)
		if dir != Vector2.ZERO and not stays:
			_switch_in_direction(slot, dir)


## Somebody dashed while their own hand pass was in the air: they stay with the passer, and an AI
## receiver gives it back once they are free (see LinkPlay). Another person who gets it does as they like.
func _ask_for_return(slot: PlayerInput, passer: AIPlayer) -> void:
	var receiver := _ball.intended_receiver as AIPlayer
	if _last_pass_passer != passer or not _last_was_hand_pass or _ball.ball_state != Ball.State.FLYING \
			or receiver == null or receiver.team != passer.team or receiver.is_keeper or receiver.is_human_controlled \
			or _other_human(_roaming_humans_on(passer.team), slot) != slot:
		return
	passer.link.start_one_two(receiver.jersey, true)
	_hud.show_event("One-two!", 0.6)


## Whether a person is running on for the ball that `carrier` has, so keeps the player they have.
func _is_awaited(carrier: AIPlayer) -> bool:
	return _last_pass_passer != null and _last_pass_team == carrier.team and _last_pass_passer.link.is_asked \
			and _last_pass_passer.link.is_one_two_with(carrier.jersey) \
			and _slot_controlling(_last_pass_passer) != null


## True while `player` is where a dropping ball will land. Nobody is switched away from them then, as
## a press a moment early would give the ball away.
func _is_under_high_ball(player: AIPlayer) -> bool:
	return player != null and _is_contest_open() and _high_ball.in_reach(player.global_position)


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
		var humans := _roaming_humans_on(team)
		if humans.is_empty():
			continue
		var carrier := _team_carrier(team)
		if carrier == null:
			continue
		if _slot_controlling(carrier) != null:
			if _last_pass_team == team:
				_last_pass_passer = null   # receiver already human-held — handoff done
			continue
		if _is_awaited(carrier):
			continue
		# Carrier is AI-driven — a human should take over.
		var slot: PlayerInput = null
		var passer: AIPlayer = null
		if _last_pass_passer != null and _last_pass_team == team and carrier != _last_pass_passer:
			passer = _last_pass_passer
			slot = _other_human(humans, _slot_controlling(passer))
		else:
			slot = _nearest_human(humans, carrier.global_position)
		if slot != null:
			_assign(slot, carrier)
		if passer != null and _last_was_hand_pass and not passer.is_human_controlled:
			passer.run_on_after_pass(carrier)   # and can be given it back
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
		if slot.player_id != 0:
			continue   # they have no part in the match for now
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


## A seat pressed `tackle`. With a chance on (see TackleRules), the defender lunges and the carrier is caught
## until it lands, so a pass can't slip away after a good press. Pressed near the carrier
## with no chance on, it is mistimed. Anywhere else it does nothing.
func _on_tackle_pressed(slot: PlayerInput) -> void:
	if _play_state != Play.LIVE or _halftime_pause or _lunger != null:
		return
	var defender := slot.controlled as AIPlayer
	if defender == null or not defender.is_ready_to_tackle():
		return
	var victim := _opponent_carrier_of(slot.team)
	if victim == null:
		_tries_block(defender)
		return
	if victim.is_shielded():
		return
	var chance := defender.tackle_chance()
	var phase := defender.tackle_phase()
	if slot is FrameInput:   # go by what was on their screen
		phase  = (slot as FrameInput).tackle_seen()[0]
		chance = (slot as FrameInput).tackle_seen()[1]
	if chance == TackleRules.Chance.NONE:
		if _tries_block(defender):
			return
		if defender.global_position.distance_to(victim.global_position) <= TackleRules.MISTIME_RANGE:
			_mistime_tackle(defender, victim)
		return
	_lunger        = defender
	_lunge_victim  = victim
	_lunge_outcome = chance
	_lunge_phase   = phase
	defender.lunge_at(victim)
	victim.apply_stun(TackleRules.LUNGE_TIME + 0.1)


## A mistimed press nearly always just fails. Only one made in contact can be a foul, at the
## same rare odds as a failed AI tackle.
func _mistime_tackle(defender: AIPlayer, victim: AIPlayer) -> void:
	var in_contact := defender.global_position.distance_to(victim.global_position) <= TACKLE_REACH
	defender.mistime_tackle()
	if in_contact and _is_foul(defender, victim):
		_on_tackle_foul(defender, victim)
	else:
		_impacts.strike(MatchImpacts.Kind.STUMBLE, defender)
		_hud.show_event("Mistimed!", 0.7)


## Land the lunge once the defender arrives, or has had long enough to.
func _tick_lunge() -> void:
	if _lunger == null:
		return
	var defender := _lunger
	var victim := _lunge_victim
	var arrived := defender.global_position.distance_to(victim.global_position) <= AIPlayer.PLAYER_RADIUS * 2.5
	if victim.is_carrying and not arrived and defender._lunge_time > 0.0:
		return
	var outcome := _lunge_outcome
	_end_lunge()
	if not victim.is_carrying:
		return   # lost the ball some other way first
	_impacts.strike(MatchImpacts.Kind.TACKLE, victim, defender)
	if outcome == TackleRules.Chance.CLEAN:
		_audio.play(&"tackle")
		defender.steal_from(victim)
		_hud.show_event("Clean tackle!", 1.0)
	else:
		_audio.play(&"tackle", 0.8)
		var by := _slot_controlling(defender)
		defender.knock_loose(victim, TackleRules.spill_towards(defender.global_position, victim.global_position,
				by.move_vector() if by != null else Vector2.ZERO))
		_hud.show_event("Ball loose!", 1.0)


func _end_lunge() -> void:
	if _lunger != null:
		_lunger.end_lunge()
	_lunger        = null
	_lunge_victim  = null
	_lunge_outcome = TackleRules.Chance.NONE


func _end_windup() -> void:
	if _windup_defender != null:
		_windup_defender.tackle_windup = 0.0
	_windup_defender = null
	_windup_victim   = null


## Call off tackles and contests in progress and clear their markings, whenever play stops.
func _cancel_tackles() -> void:
	_blocks.forget()
	_end_high_ball()
	_end_lunge()
	_end_windup()
	for t in _all_players():
		(t as AIPlayer).ring_phase = TackleRules.Phase.NONE
		(t as AIPlayer).is_caught  = false
		(t as AIPlayer).shows_dash = false
		(t as AIPlayer).block_left = INF
	for s in _slots:
		if s is FrameInput:
			(s as FrameInput).forget_tackles()


## Show the ring on the carrier. With several people defending, the most advanced one shows.
func _update_tackle_ring() -> void:
	for t in _all_players():
		(t as AIPlayer).ring_phase = TackleRules.Phase.NONE
		(t as AIPlayer).shows_dash = false
	var carrier := _current_carrier()
	for s in _slots:
		if s is FrameInput:
			_remember_tackle(s as FrameInput, carrier)
	if carrier == null:
		return
	carrier.shows_dash = not carrier.is_human_controlled and not _humans_on(_other_team(carrier.team)).is_empty()
	if carrier == _lunge_victim:
		carrier.ring_phase = _lunge_phase
		return
	var best: AIPlayer = null
	for s in _humans_on(_other_team(carrier.team)):
		var defender := (s as PlayerInput).controlled as AIPlayer
		if defender == null or not defender.is_ready_to_tackle() or defender._tackle_ring <= 0.0:
			continue
		if best == null or _ring_rank(defender) > _ring_rank(best):
			best = defender
	if best != null:
		carrier.ring_phase = best.tackle_phase()
		carrier.ring_fill  = minf(best._tackle_ring, 1.0)


func _remember_tackle(slot: FrameInput, carrier: AIPlayer) -> void:
	var defender := slot.controlled as AIPlayer
	if carrier == null or defender == null or defender.team == carrier.team:
		slot.remember_tackle(TackleRules.Phase.NONE, TackleRules.Chance.NONE)
	else:
		slot.remember_tackle(defender.tackle_phase(), defender.tackle_chance())


## White first, then gold, then the fullest ring.
func _ring_rank(defender: AIPlayer) -> float:
	match defender.tackle_phase():
		TackleRules.Phase.WHITE:  return 3.0
		TackleRules.Phase.LOOSE, TackleRules.Phase.FADING: return 2.0
	return defender._tackle_ring


## AI defenders tackle automatically: an in-range eligible defender commits with a small
## per-frame chance, then a seeded roll decides the outcome. Against a person nothing is rolled for: it winds up
## first, in plain view, so they can dash clear or release the ball.
func _ai_tackles(delta: float) -> void:
	if _windup_defender != null:
		_tick_windup(delta)
		return
	var victim := _current_carrier()
	if victim == null or victim._tackle_immunity > 0.0 or victim == _lunge_victim:
		return
	var defenders: Array = _team_b if victim.team == 0 else _team_a
	for t in defenders:
		var d := t as AIPlayer
		if d.is_human_controlled or not d.can_tackle(victim) or victim.holds_off(d):
			continue
		if d.global_position.distance_to(victim.global_position) > TACKLE_REACH:
			continue
		var eagerness := TackleRules.AI_EAGERNESS / d.difficulty.tackle_time if victim.is_human_controlled else 1.0
		if _rng.randf() > Referee.AI_TACKLE_CHANCE * eagerness * _shot_pace.pace:   # which is for a whole step
			continue
		if victim.is_human_controlled:
			_windup_defender = d
			_windup_victim   = victim
			d.tackle_windup  = TackleRules.AI_WINDUP_TIME * d.difficulty.tackle_warning / d._tactics().tackle_bite + victim.input.lag
			if _break_hints > 0:
				_break_hints -= 1
				_hud.show_event("Dash to break the tackle!", d.tackle_windup)
		else:
			_ai_attempt_tackle(d, victim)
		return


## Count down an AI's tackle on a person. It lands only if they are still in reach and
## haven't sidestepped; otherwise the AI is left behind.
func _tick_windup(delta: float) -> void:
	var defender := _windup_defender
	var victim := _windup_victim
	if not victim.is_carrying or defender.is_human_controlled or defender._stun_timer > 0.0:
		_end_windup()
		return
	defender.tackle_windup -= delta
	if defender.tackle_windup > 0.0:
		return
	_end_windup()
	if victim._tackle_immunity > 0.0 \
			or defender.global_position.distance_to(victim.global_position) > TACKLE_REACH:
		defender.miss_tackle()
		_impacts.strike(MatchImpacts.Kind.STUMBLE, defender)
		_hud.show_event("Tackle broken!", 0.8)
	elif victim.holds_off(defender):
		victim.hold_off(defender)
		_impacts.strike(MatchImpacts.Kind.SHOULDER, victim, defender)
		_hud.show_event("Held off!", 0.8)
	else:
		_land_ai_tackle(defender, victim)


## An AI on the ball sees a person's tackle coming, and dashes clear or gets a pass away if the ring isn't full yet when they do.
## Once it is, the person has them.
func _ai_breaks(delta: float) -> void:
	for t in _all_players():
		(t as AIPlayer).is_caught = false
	var carrier := _current_carrier()
	if carrier == null or carrier.is_human_controlled or carrier == _lunge_victim:
		_break_in = INF
		return
	var is_coming := false
	var is_too_late := false
	for s in _humans_on(_other_team(carrier.team)):
		var player := (s as PlayerInput).controlled as AIPlayer
		if player == null or not player.is_ready_to_tackle():
			continue
		if player.tackle_chance() != TackleRules.Chance.NONE:
			carrier.is_caught = true
		if player._tackle_ring >= 1.0:
			is_too_late = true   # it only waits for them to be in reach
		is_coming = is_coming or (player._tackle_ring > 0.0
				and player.global_position.distance_to(carrier.global_position) <= TackleRules.HOLD_RANGE)
	if not is_coming or is_too_late:
		_break_in = INF
		return
	if _break_in == INF:
		_break_in = TackleRules.AI_NOTICE_TIME * carrier.difficulty.break_time
	_break_in -= delta
	if _break_in > 0.0:
		return
	if carrier.break_tackle():
		_break_in = INF
		_hud.show_event("They dashed clear!", 0.8)
	elif carrier.pass_out_of_tackle():
		_break_in = INF


## Tell a person who has run out of stamina why their shield is gone.
func _watch_shield() -> void:
	var carrier := _current_carrier()
	if carrier != null and carrier == _shielder and not carrier.is_shielding() and carrier.stamina <= 0.0:
		_hud.show_event("No strength left to shield!", 0.9)
	_shielder = carrier if carrier != null and carrier.is_shielding() else null


## An AI's tackle on a person lands. Where it came from says what it does, with no luck in it but the
## odd foul.
func _land_ai_tackle(defender: AIPlayer, victim: AIPlayer) -> void:
	if _rng.randf() < TackleRules.AI_FOUL_SHARE and _is_foul(defender, victim):
		_on_tackle_foul(defender, victim)
		return
	_audio.play(&"tackle", 0.7)
	_impacts.strike(MatchImpacts.Kind.TACKLE, victim, defender)
	if TackleRules.ai_chance(defender.tackle_degrees(victim)) == TackleRules.Chance.CLEAN:
		defender.steal_from(victim)
	else:
		defender.knock_loose(victim, TackleRules.spill_towards(defender.global_position, victim.global_position))


## An AI's tackle on an AI, by the odds in Referee.
func _ai_attempt_tackle(defender: AIPlayer, victim: AIPlayer) -> void:
	var roll := _rng.randf()
	# A tackler who is better than the carrier widens both success bands; evenly matched
	# players roll with the constants as they are.
	var skill := Referee.tackle_contest(defender.data, victim.data, defender.ability, victim.ability) \
			* defender._tactics().tackle_bite
	var perfect := Referee.AI_PERFECT_CHANCE * skill
	var success := minf(Referee.AI_SUCCESS_CHANCE * skill, 1.0)
	if roll < success:
		_audio.play(&"tackle", 0.7)
		_impacts.strike(MatchImpacts.Kind.TACKLE, victim, defender)
	if roll < perfect:
		defender.steal_from(victim)
	elif roll < success:
		defender.knock_loose(victim, TackleRules.spill_direction(
				defender.global_position, victim.global_position, _rng))
	else:
		# Failed tackle — usually just a missed challenge, only occasionally a foul
		# (and a little more often when coming from behind).
		if _is_foul(defender, victim):
			_on_tackle_foul(defender, victim)
		else:
			defender.miss_tackle()
			_impacts.strike(MatchImpacts.Kind.STUMBLE, defender)


## Roll for whether a failed tackle is a foul.
func _is_foul(defender: AIPlayer, victim: AIPlayer) -> bool:
	var is_behind := not defender.is_legal_tackle_angle(victim)
	# A person goes into tackles their own way, whatever the team is told.
	return _rng.randf() < (Discipline.foul_chance(is_behind, false, 1.0) if defender.is_human_controlled \
			else Discipline.foul_chance(is_behind, _is_through(victim), defender._tactics().tackle_bite))


## True if only the keeper is between somebody with the ball and the goal.
func _is_through(carrier: AIPlayer) -> bool:
	return Discipline.is_through(carrier.global_position, carrier._goal_centre, carrier.enemies.filter(
			func(e: AIPlayer) -> bool: return not e.is_keeper).map(func(e: AIPlayer) -> Vector2: return e.global_position))


# ── High balls ────────────────────────────────────────────────────────────────

## Run the contest for a ball in the air (see HighBall): give people the players who can get to
## it, let the AI go for it, and act on the result.
func _update_high_ball() -> void:
	if _high_ball == null:
		if _ball.ball_state != Ball.State.FLYING or _flight_judged:
			return
		_flight_judged = true
		_begin_high_ball()
		if _high_ball == null:
			return
	if _ball.ball_state == Ball.State.CARRIED:
		_end_high_ball()
		return
	var landed := _ball.ball_state == Ball.State.FREE
	if landed and _ball.global_position.distance_to(_high_ball.spot) > HighBall.CONTEST_RANGE:
		_end_high_ball()   # it was stopped on the way
		return
	_high_ball.follow(_ball.height, _ball.vertical_speed)
	if not landed and not _high_ball.is_open():
		return
	var players := _all_players()
	_high_ball.patience = 0.0
	for s in _slots:
		var going := (s as PlayerInput).controlled as AIPlayer
		if going != null and s not in _contest_pressed and _high_ball.in_reach(going.global_position):
			_high_ball.patience = maxf(_high_ball.patience, (s as PlayerInput).lag)
	var positions := PackedVector2Array()
	var able := PackedInt32Array()
	var ai_able := PackedInt32Array()
	for i in players.size():
		var ai := players[i] as AIPlayer
		positions.append(ai.global_position)
		var may_go := ai.is_human_controlled and not _high_ball.has_pressed(i)
		ai.catch_on = may_go and _high_ball.is_catch_on(i, ai.global_position) \
				and _high_ball.in_reach(ai.global_position)
		if may_go:
			ai.catch_left = _high_ball.time_until(i, ai.global_position)
		if ai.can_pick_up():
			able.append(i)
			if not ai.is_human_controlled:
				ai_able.append(i)
	for i in _high_ball.ai_presses(ai_able, positions):
		(players[i] as AIPlayer).leap(_high_ball.is_punch(i))
	_settle_high_ball(landed, _high_ball.settle(landed, able, positions, _rng), players, positions)


func _begin_high_ball() -> void:
	var teams := PackedInt32Array()
	var reaches := PackedFloat32Array()
	var spreads := PackedFloat32Array()
	for t in _all_players():
		teams.append((t as AIPlayer).team)
		spreads.append((t as AIPlayer).difficulty.catch_timing)
		reaches.append((t as AIPlayer).high_ball_reach())
	_high_ball = HighBall.begin(_ball.global_position, _ball.velocity, _ball.drift(), _ball.height,
			_ball.vertical_speed, teams, reaches, _rng, spreads)
	_contest_pressed.clear()
	if _high_ball == null:
		return
	var is_short := _kickout_pending and not KickoutRules.is_mark(_ball.last_touch_team, _high_ball.spot)
	for t in _all_players():
		var ai := t as AIPlayer
		ai.high_ball_spot = _high_ball.spot
		ai.goes_up = HighBall.goes_up(ai.global_position.distance_to(_high_ball.spot),
				AIPlayer.CHASE_SPEED * ai._pace_mult(), _high_ball.time_left, is_short)
	for team in [0, 1]:
		_send_human_to_high_ball(team)


## If nobody on `team` is controlling a player who can get to the ball in time, give one of
## them the player who can. After a pass it goes to someone other than the passer, if possible.
func _send_human_to_high_ball(team: int) -> void:
	var humans := _roaming_humans_on(team)
	if humans.is_empty():
		return
	for s in humans:
		var current := (s as PlayerInput).controlled as AIPlayer
		if current != null and _spare_at_high_ball(current) >= 0.0:
			return
	var best := _ball.intended_receiver as AIPlayer
	if best == null or best.team != team or best.is_keeper:
		best = null
		for t in (_team_a if team == 0 else _team_b):
			var ai := t as AIPlayer
			if not ai.is_keeper and (best == null or _spare_at_high_ball(ai) > _spare_at_high_ball(best)):
				best = ai
	if best == null or _spare_at_high_ball(best) < 0.0:
		return
	var slot: PlayerInput = null
	if _last_pass_passer != null and _last_pass_team == team:
		slot = _other_human(humans, _slot_controlling(_last_pass_passer))
	if slot == null:
		slot = _nearest_human(humans, _high_ball.spot)
	_assign(slot, best)
	best.run_onto_ball()


## Px to spare for `player` in reaching the high ball in time; negative if they can't.
func _spare_at_high_ball(player: AIPlayer) -> float:
	if not player.can_pick_up():
		return -INF
	return AIPlayer.CHASE_SPEED * player._pace_mult() * _high_ball.time_left + HighBall.REACH \
			- player.global_position.distance_to(_high_ball.spot)


## A seat goes for the high ball. One go each, whichever player they switch to.
func _on_contest_pressed(slot: PlayerInput, punch: bool) -> void:
	var player := slot.controlled as AIPlayer
	if player == null or not player.can_pick_up() or slot in _contest_pressed:
		return
	if _high_ball.press(_all_players().find(player), punch, player.global_position, slot.lag):
		_contest_pressed.append(slot)
		player.leap(punch)
		player.catch_on = false


## True while presses go to the high ball rather than to a tackle.
func _is_contest_open() -> bool:
	return _play_state == Play.LIVE and not _halftime_pause and _high_ball != null \
			and _ball.ball_state == Ball.State.FLYING and _high_ball.is_open()


func _settle_high_ball(landed: bool, result: Dictionary, players: Array,
		positions: PackedVector2Array) -> void:
	var outcome: HighBall.Outcome = result["outcome"]
	if outcome == HighBall.Outcome.NONE and not landed:
		return
	var contest := _high_ball
	_end_high_ball()
	_contest_grace = CONTEST_GRACE
	var index: int = result["player"]
	var winner: AIPlayer = players[index] if index != -1 else null
	# Missing costs you the ball only if there was somebody to lose it to.
	for i in players.size():
		var ai := players[i] as AIPlayer
		if ai != winner and contest.has_pressed(i) and contest.is_contested(ai.team, positions):
			ai.fumble(HighBall.FUMBLE_TIME)
			if outcome == HighBall.Outcome.CATCH and ai.team != winner.team and contest.in_reach(positions[i]):
				ai.apply_stun(HighBall.BEATEN_TIME)   # so a clean catch wins some space
	match outcome:
		HighBall.Outcome.CATCH:
			winner.stats.catches += 1
			winner.pick_up_ball()
			_crowd_sees_ball_won(winner)
		HighBall.Outcome.POSITION:
			winner.pick_up_ball()
		HighBall.Outcome.PUNCH:
			_kickout_pending = false   # only a catch can be a mark
			if winner.is_human_controlled:
				winner.punch_ball(winner.aim_dir.normalized(), BallPhysics.hand_pass_distance(1.0))
			else:
				var gap := contest.punch_target(index, winner._attack_dir, positions) - winner.global_position
				winner.punch_ball(gap.normalized(), gap.length())
			_flight_judged = true
		HighBall.Outcome.BREAK:
			_kickout_pending = false
			winner.break_ball(contest.break_direction(_rng))
			_audio.play(&"block", 0.5)
	_say_high_ball(contest, outcome, winner, players)


const _AIR_WORDS: Dictionary[HighBall.Outcome, String] = {HighBall.Outcome.CATCH: "High catch!",
		HighBall.Outcome.PUNCH: "Punched away!", HighBall.Outcome.BREAK: "Breaking ball!"}


## Tell people how the contest went: the result if they had a part in it, or what was wrong
## with their timing.
func _say_high_ball(contest: HighBall, outcome: HighBall.Outcome, winner: AIPlayer, players: Array) -> void:
	for slot in _contest_pressed:
		var i := players.find(slot.controlled)
		if slot.controlled != winner and i != -1 and contest.has_pressed(i) \
				and contest.grade(i) < HighBall.Grade.GOOD:
			_hud.show_event("Too late!" if contest.was_late(i) else "Too early!", 0.8)
			return
		if i != -1 and contest.has_pressed(i) and winner != null and winner.team != slot.team:
			_hud.show_event_to(slot.team, _why_beaten(contest, i, winner, players), _AIR_WORDS.get(outcome, ""), 1.2)
			return
	if _contest_pressed.is_empty() and (winner == null or not winner.is_human_controlled):
		return
	if winner != null and _humans_on(winner.team).is_empty() and outcome != HighBall.Outcome.BREAK:
		_hud.show_event("Beaten in the air!", 1.0)
		return
	if _AIR_WORDS.has(outcome):
		_hud.show_event(_AIR_WORDS[outcome], 1.0)


## Why a good press by `player` didn't win it.
func _why_beaten(contest: HighBall, player: int, winner: AIPlayer, players: Array) -> String:
	var positions := PackedVector2Array(players.map(func(p: AIPlayer) -> Vector2: return p.global_position))
	if not contest.in_reach(positions[player]):
		return "Too far from the ball!"
	var by := players.find(winner)
	match contest.why_lost(player, by, positions):
		HighBall.Reason.IN_FRONT: return "They were in front!"
		HighBall.Reason.NEARER:   return "They were nearer the spot!"
		HighBall.Reason.HIGHER:   return "They got up higher!"
	return "Their timing was perfect!" if contest.grade(by) == HighBall.Grade.PERFECT else "They timed it better!"


## Whether the people at this computer are better placed for the high ball: 1, or -1 for the other side.
## 0 if it is even, or they are on both teams.
func _high_ball_favour() -> int:
	var teams := {}
	for s in _slots:
		if GameManager.match_line == null or (s as PlayerInput).peer == GameManager.match_line.me:
			teams[(s as PlayerInput).team] = true
	if _high_ball == null or teams.size() != 1:
		return 0
	var better := _high_ball.favourite(PackedVector2Array(_all_players().map(
			func(p: AIPlayer) -> Vector2: return p.global_position)))
	return 0 if better == -1 else 1 if teams.has(better) else -1


func _end_high_ball() -> void:
	_high_ball = null
	for t in _all_players():
		var ai := t as AIPlayer
		ai.high_ball_spot = Vector2.INF
		ai.catch_on = false
		ai.catch_left = INF


## Any strike starts a new flight.
func _on_ball_struck(by: Node2D, kind: StringName, _direction: Vector2) -> void:
	if _play_state == Play.SHOOTOUT:
		return   # not part of anyone's match
	var player := by as AIPlayer
	_kicker = player
	_last_was_hand_pass = kind == Ball.HAND_PASS
	if by == _ball.shooter:
		_ball.is_two = _is_two_from(player)
		_recorder.shot(player.stats, player.global_position.distance_to(player._goal_centre))
	else:
		_recorder.passed(player.stats, kind != Ball.HAND_PASS)
	if kind == Ball.KICK and by != _ball.shooter and not player.is_set_piece_taker:
		_advanced_mark.kicked(player.team, player.global_position)
	else:
		_advanced_mark.cancel()
	_end_high_ball()
	_flight_judged = false


## What the last shot was struck from, for the commentary.
func _shot_from() -> Commentary.From:
	if not _ball.from_set_piece:
		return Commentary.From.PLAY
	return Commentary.From.PENALTY if _sp_label == PENALTY \
			else Commentary.From.FORTY_FIVE if _sp_label == FORTY_FIVE \
			else Commentary.From.FREE if _sp_is_foul else Commentary.From.PLAY


## True if a kick over the bar by `kicker`, from where they stand, is worth two.
func _is_two_from(kicker: AIPlayer) -> bool:
	return not _ball.is_45 and _ball.kickout_team == -1 and Referee.is_outside_arc(kicker.global_position, kicker._goal_centre)


# ── Pickups ───────────────────────────────────────────────────────────────────

## Let an opponent in the way of a flat pass cut it out (see PassCut).
func _check_pass_cut(delta: float) -> void:
	if not _ball.is_flat_pass() or _ball.last_touch_team == -1:
		return
	var passing := _ball.last_touch_team
	var opponents: Array[AIPlayer] = []
	var places := PackedVector2Array()
	var mates := PackedVector2Array()
	for t in _all_players():
		var ai := t as AIPlayer
		if not ai.can_pick_up():
			continue
		if ai.team == passing:
			mates.append(ai.global_position)
		else:
			opponents.append(ai)
			places.append(ai.global_position)
	var to := _ball.global_position
	var from := to - _ball.velocity * delta
	var by := PassCut.cut_by(places, mates, _ball.struck_from, from, to, _ball.is_kicked)
	if by == -1:
		return
	var cutter := opponents[by]
	if PassCut.is_caught(places[by], from, to):
		cutter.pick_up_ball()
	else:
		_ball.deflect(cutter.team)
		_advanced_mark.cancel()
		_audio.play(&"block", 0.6)
	_crowd_sees_ball_won(cutter)
	if not _slots.is_empty():
		_hud.show_event("Intercepted!" if cutter.is_carrying else "Pass knocked down!", 0.9)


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

var _presses: Array[TeamPress] = [TeamPress.new(), TeamPress.new()]   # one for each team


func _update_ball_chasers(delta: float) -> void:
	for team in 2:
		var is_held := _humans_on(team).any(func(s: PlayerInput) -> bool: return s.pressed("team_press"))
		if _presses[team].hold(is_held, delta):
			_hud.show_event("Out of breath!", 0.8)
	_assign_chaser(_team_a)
	_assign_chaser(_team_b)
	_assign_helper()


## Have the nearest free team-mate come for the ball while a person shields it. The same one all the time.
func _assign_helper() -> void:
	var carrier := _current_carrier()
	if carrier == null or carrier.shielded_for() < ShieldRules.HELP_AFTER:
		if _helper != null:
			_helper.is_helping = false
		_helper = null
		return
	if _helper != null and _helper in carrier.teammates and not _helper.is_human_controlled and not _helper.is_down():
		return
	if _helper != null:
		_helper.is_helping = false
	_helper = null
	var least := INF
	for t in carrier.teammates:
		var ai := t as AIPlayer
		var gap := ai.global_position.distance_to(carrier.global_position)
		if ai != carrier and not ai.is_keeper and not ai.is_human_controlled and not ai.is_down() and not ai.link.is_on() and gap < least:
			least = gap
			_helper = ai
	if _helper != null:
		_helper.is_helping = true


## Give one AI on `team` the job of going for the ball. Human-controlled players are never
## picked: they ignore the assignment, so the ball would be left for them.
func _assign_chaser(team: Array) -> void:
	# Clear both defensive assignments first.
	for t in team:
		var ai := t as AIPlayer
		ai.is_ball_chaser = false
		ai.is_press_support = false
		ai.is_sent_to_press = false

	# In possession the team stretches into its attacking shape. When defending a
	# carrier, assign a primary chaser plus one goalside cover defender; the rest keep
	# their marks and lanes so pressure stays compact rather than congested.
	for t in team:
		if (t as AIPlayer).is_carrying or (t as AIPlayer).running_onto_ball:
			_presses[(t as AIPlayer).team].call_off()
			return
	var enemy_carrier := _opponent_carrier_of((team[0] as AIPlayer).team)
	if enemy_carrier != null:
		_assign_press_pair(team, enemy_carrier)
		return
	_presses[(team[0] as AIPlayer).team].call_off()

	# Ball is loose — designate the closest eligible AI as chaser. The keeper is
	# never the chaser; it holds its line and only gathers balls that come to it.
	var chaser: AIPlayer = null
	var recovery_point := _ball.predicted_landing_point() if _ball.ball_state == Ball.State.FLYING else _ball.global_position
	var receiver := _ball.intended_receiver as AIPlayer
	if receiver != null and receiver in team and not receiver.is_human_controlled:
		receiver.is_ball_chaser = true
		return
	if receiver != null and receiver in team and receiver.is_own_player \
			and _ball.ball_state == Ball.State.FLYING:
		return   # it is theirs to take
	var best_dist := INF
	for t in team:
		var ai := t as AIPlayer
		if ai.is_human_controlled:
			continue
		if ai.is_keeper or ai.is_down():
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
		if ai.is_keeper or ai.is_human_controlled or ai.is_down():
			continue
		ranked.append(ai)
	ranked.sort_custom(func(a: AIPlayer, b: AIPlayer) -> bool:
		return a.global_position.distance_to(carrier.global_position) < b.global_position.distance_to(carrier.global_position))
	var press := _presses[_other_team(carrier.team)]
	var sent := press.send(ranked, carrier, Vector2(_defend_goal_x(_other_team(carrier.team)), 0.0))
	if sent != null:
		sent.is_sent_to_press = true
		ranked.erase(sent)
		ranked.push_front(sent)
	if not ranked.is_empty():
		ranked[0].is_ball_chaser = true
	if ranked.size() > 1:
		ranked[1].is_press_support = true


# ── Blocking kicks (charge-down) ─────────────────────────────────────────────────
# A kick goes past anybody who is only standing in front of it. See BlockRules.

var _blocks := BlockRules.new()
var _kicker: AIPlayer = null   # who struck the ball last

## AI players in front of somebody charging a kick go for a block, and people there see when to.
func _update_blocks(delta: float) -> void:
	for s in _slots:
		var player := (s as PlayerInput).controlled as AIPlayer
		if player != null:
			player.block_left = INF
	var kicker := _current_carrier()
	if kicker == null or not kicker.is_charging_kick():
		_blocks.forget()
		return
	var defenders: Array = _team_a if kicker.team == 1 else _team_b
	var able := PackedInt32Array()
	for i in defenders.size():
		var ai := defenders[i] as AIPlayer
		if ai == _windup_defender or not ai.can_block(kicker):
			continue
		if not ai.is_human_controlled:
			able.append(i)
		elif not kicker.is_human_controlled and ai.tackle_chance() == TackleRules.Chance.NONE:
			ai.block_left = kicker.time_to_kick() - ai.input.lag
	for i in _blocks.ai_goes(able, kicker.time_to_kick(), _difficulties[1 - kicker.team].catch_timing, _rng, delta,
			_difficulties[1 - kicker.team].block_rate):
		(defenders[i] as AIPlayer).go_for_block(kicker.global_position)


## A press of tackle in front of a kick is a block. Returns false if there is no kick to block.
func _tries_block(defender: AIPlayer) -> bool:
	var carrier := _current_carrier()
	if carrier != null:
		if not defender.can_block(carrier):
			return false
		defender.go_for_block(carrier.global_position)
		return true
	# Just gone. They might still get to it.
	if _kicker == null or _kicker.team == defender.team or _ball.ball_state != Ball.State.FLYING \
			or not _ball.is_kicked or _ball.air_time > BlockRules.AIR_TIME \
			or not BlockRules.is_placed(_ball.struck_from, _ball.velocity, defender.global_position):
		return false
	defender.go_for_block(_ball.struck_from)
	_hud.show_event("Too late!", 0.7)
	return true


func _check_shot_block(delta: float) -> void:
	if _ball.ball_state != Ball.State.FLYING or not _ball.is_kicked or _ball.kickout_team != -1 \
			or _ball.air_time > BlockRules.AIR_TIME:
		return
	var to := _ball.global_position
	var from := to - _ball.velocity * delta
	var blocker: AIPlayer = null
	for t in _all_players():
		var ai := t as AIPlayer
		if ai.block_time > 0.0 and ai.team != _ball.last_touch_team \
				and BlockRules.stops(ai.global_position, from, to, _ball.height, _ball.air_time) \
				and (blocker == null or ai.global_position.distance_to(from) < blocker.global_position.distance_to(from)):
			blocker = ai
	if blocker == null:
		return
	var was_shot := _ball.shooter != null
	_ball.charge_down(blocker.team, BlockRules.spill(_ball.velocity, _rng))
	_end_high_ball()
	_flight_judged = true
	_advanced_mark.cancel()
	blocker.end_block(true)
	_impacts.strike(MatchImpacts.Kind.BLOCK, blocker, _kicker, 1.0, _ball)
	if _kicker != null:
		_kicker.apply_stun(BlockRules.KICKER_STUN)
	blocker.stats.interceptions += 1
	_audio.play(&"block")
	if was_shot:
		_commentary.blocked(blocker.stats)
	_crowd_sees_ball_won(blocker)
	_camera.add_shake(FOUL_SHAKE)
	_hud.show_event("Blocked!", 1.0)


# ── Goalkeeper save ──────────────────────────────────────────────────────────────
# AIPlayer._go_for_shot sends the keeper after the ball. As it passes them, one seeded roll
# decides whether they stop it, and only if it is within their reach (see Goalkeeping).

var _save_rolled := false   # at most one save attempt per shot

# Previous-frame ball state, for a swept goal-line test so a score is registered
# even on the frame a fast (or just-landing) shot crosses the line.
var _prev_ball_pos    := Vector2.ZERO
var _prev_ball_height := 0.0

func _check_keeper_save() -> void:
	if _ball.ball_state != Ball.State.FLYING or _ball.shooter == null:
		_save_rolled = false
		return
	if _save_rolled:
		return
	var goal_x := signf(_ball.velocity.x) * HALF_LENGTH
	var keeper := (_team_a if goal_x < 0.0 else _team_b)[0] as AIPlayer
	if _play_state == Play.SHOOTOUT:   # both teams kick at the same goal
		keeper = _penalty_keeper()
	if keeper.team == (_ball.shooter as AIPlayer).team or not _is_ball_going_in(goal_x, false) \
			or not Goalkeeping.is_in_reach_up(_ball.height, _is_ball_going_in(goal_x, true)):
		return
	var gap := Goalkeeping.passing_gap(keeper.global_position, _prev_ball_pos, _ball.global_position)
	if gap == INF:
		return
	_save_rolled = true
	var skill := keeper.data.tackling * keeper.ability if keeper.data != null else 50.0
	var spent := keeper.down_time_spent() if keeper.is_diving() else -1.0
	var reach := Goalkeeping.hand_reach(skill, spent) + _late_dive(keeper) + Trademarks.reach(keeper.data) \
			if keeper.saves_by_hand() and keeper.is_diving() \
			else Goalkeeping.reach(skill, spent, Goalkeeping.is_behind(keeper.global_position, _prev_ball_pos, keeper.velocity))
	if gap > reach:
		return   # beaten — the ball runs on to _check_scoring for the goal
	if _play_state != Play.SHOOTOUT:
		keeper.stats.saves += 1
	var spot := _prev_ball_pos   # still in front of the line, whatever the ball's pace
	_audio.play(&"save")
	_impacts.strike(MatchImpacts.Kind.SAVE, keeper, null, 1.0, _ball)
	if _play_state != Play.SHOOTOUT:   # _judge_penalty has it
		_crowd_audio.react_save(keeper.team, keeper.is_diving())
		_commentary.saved(keeper.stats, keeper.is_diving(), _shot_from())
		_crowd.stir(keeper.team, 0.5 if keeper.is_diving() else 0.3)
	_camera.add_shake(FOUL_SHAKE)
	_ball.is_goal_attempt = false
	var why := Goalkeeping.why_saved(_ball.struck_from.distance_to(Vector2(goal_x, 0.0)), keeper.is_diving(), _ball.height)
	if Goalkeeping.is_held(gap, keeper.is_diving()):
		_hud.show_event_to(1 - keeper.team, why, "Great save!" if keeper.is_diving() else "Save!", 1.2)
		if keeper.is_diving():
			keeper.smother()
		else:
			keeper.pick_up_ball()
		return
	_hud.show_event_to(1 - keeper.team, why, "Tipped round the post!" if Goalkeeping.is_round_post(spot, keeper.is_diving())
			else "Saved! Loose ball!", 1.2)
	_ball.global_position = spot
	_ball.velocity        = Goalkeeping.parry(keeper.global_position, spot, goal_x, keeper.is_diving())
	_ball.shooter         = null
	_ball.last_touch_team = keeper.team
	_ball.height          = 0.0
	_ball.vertical_speed  = 0.0


## True if the shot in the air will cross the goal line at `goal_x` between the posts, and under the bar if
## `under_bar`.
func _is_ball_going_in(goal_x: float, under_bar: bool) -> bool:
	return Goalkeeping.is_on_target(_prev_ball_pos, _ball.velocity, _ball.height, _ball.vertical_speed,
			_ball.drift(), goal_x, under_bar)


## How much farther a keeper at another computer had got on their own screen. Only against a person's shot:
## before an AI's they are shown the side sooner instead (AIPlayer.has_to_save()).
func _late_dive(keeper: AIPlayer) -> float:
	return keeper.input.lag * Goalkeeping.HAND_SPEED if (_ball.shooter as AIPlayer).is_human_controlled else 0.0


# ── Scoring ────────────────────────────────────────────────────────────────────

## Register a score by sweeping the ball's path against each goal line. Using the
## crossing point (not the post-line position) keeps points that drift on the wind
## or land right at the line from being lost. Over the crossbar = point; under it, or
## rolling in = goal. Only a struck shot can score — a pass that drifts over cannot.
func _check_scoring() -> void:
	var cur := _ball.global_position
	var prev := _prev_ball_pos
	var prev_h := _prev_ball_height
	_prev_ball_pos    = cur
	_prev_ball_height = _ball.height

	if _ball.shooter == null:
		return   # not a shot — passes and clearances can't score

	# Did the ball's path cross a goal line on target this frame? The swept crossing
	# point and arc height are judged in Referee (pure rules); we just apply the verdict.
	var verdict := Referee.scoring_verdict(prev, prev_h, cur, _ball.height)
	if not verdict["scored"]:
		return   # no crossing, or wide — _check_out_of_bounds handles the restart

	var attacking: int = verdict["attacking"]
	var defending := _other_team(attacking)
	var is_goal: bool = verdict["is_goal"]   # under the bar = goal, over the bar = point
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
		_recorder.scored((_ball.shooter as AIPlayer).stats, true)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_celebrate_goal(1)   # away keeper restarts
	else:
		_home_points += 2 if _ball.is_two else 1
		_recorder.scored((_ball.shooter as AIPlayer).stats, false, _ball.is_two)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("%s  %s %d-%02d" % ["Two points!" if _ball.is_two else "Point!", _club_of(0).club_name, _home_goals, _home_points])
		_crowd_sees_score(0, false)
		_begin_settle(1)   # let it sail through before the away kickout


func _score_for_away(is_goal: bool) -> void:
	_crowd.cheer(1, is_goal)
	if is_goal:
		_away_goals += 1
		_recorder.scored((_ball.shooter as AIPlayer).stats, true)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_celebrate_goal(0)   # home keeper restarts
	else:
		_away_points += 2 if _ball.is_two else 1
		_recorder.scored((_ball.shooter as AIPlayer).stats, false, _ball.is_two)
		_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
		_hud.show_event("%s  %s %d-%02d" % ["Two points!" if _ball.is_two else "Point!", _club_of(1).club_name, _away_goals, _away_points])
		_crowd_sees_score(1, false)
		_begin_settle(0)   # let it sail through before the home kickout


## The crowd's part in a score that is on the board already.
func _crowd_sees_score(team: int, is_goal: bool) -> void:
	var worth := 3 if is_goal else 2 if _ball.is_two else 1
	var after := _lead() if team == 0 else -_lead()
	_crowd_audio.react_score(team, is_goal, worth == 2,
			CrowdMood.is_turning_point(after - worth, after, _crowd_audio.stakes))
	_commentary.scored(team, (_ball.shooter as AIPlayer).stats, worth, _shot_from(),
			_recorder.report.events[-1].other_name)
	_tell_crowd_stakes()


## `player` has won the ball from the other side, one way or another.
func _crowd_sees_ball_won(player: AIPlayer) -> void:
	if _play_state != Play.LIVE:
		return
	var depth := -player.global_position.x * player._attack_dir.x
	if _crowd_audio.react_won_ball(player.team, depth):
		_crowd.stir(player.team, 0.25)
		_commentary.won_ball(player.stats, depth >= CrowdMood.DANGER)


func _tell_crowd_stakes() -> void:
	_crowd_audio.set_stakes(CrowdMood.stakes(_lead(), _recorder.minute, _crowd_audio.passion))


## A new minute has begun.
func _stir_crowd() -> void:
	_tell_crowd_stakes()
	_commentary.minute_began(_recorder.minute)
	var team := CrowdMood.urged(_recorder.minute, _lead(), _crowd_audio.stakes, _crowd_audio.passion)
	if team != -1:
		_crowd_audio.clap_on(team)
		_crowd.stir(team, 0.35)


## A goal: jolt the camera, cheer the crowd, then roll the slow-motion replay.
## The ball is left to hit the net first. The kickout to `kickout_team` follows the replay.
func _celebrate_goal(kickout_team: int) -> void:
	_camera.add_shake(GOAL_SHAKE)
	var team := _other_team(kickout_team)
	_crowd_sees_score(team, true)
	_hud.show_goal(team, _scorer_line(team), "%s %s" % [_club_of(team).club_name, _scores()[team]])
	_ball.in_net = true
	_goal_age = 0.0
	_goal_skipped = false
	_is_celebrating = false
	_begin_settle(kickout_team, true)


## Who scored, and when: "Con O'Shea 34'". Nobody's name for a ball put in by the other side.
func _scorer_line(team: int) -> String:
	var scorer := _ball.shooter as AIPlayer
	if scorer == null or scorer.team != team or scorer.data == null:
		return ""
	return "%s %d'" % [scorer.data.display_name, _recorder.minute]


## Anybody playing can go straight on to the kickout. It happens a step later, so that the press isn't
## also the start of a kick.
func _check_goal_skip(delta: float) -> void:
	_goal_age += delta
	if _goal_skipped:
		_goal_skipped = false
		_end_goal()
	elif _goal_age > GOAL_SKIP_GUARD:
		_goal_skipped = _slots.any(func(seat: PlayerInput) -> bool: return seat.just_pressed("pass"))


## The scorer runs off and the others follow, until the replay.
func _celebrate() -> void:
	_is_celebrating = true
	_settle_timer = CELEBRATION_TIME
	_end_penalty()
	_ceremony.show_goal(_all_thirty().find(_ball.shooter))


func _stop_celebrating() -> void:
	if _is_celebrating:
		_is_celebrating = false
		_ceremony.end_goal()
	_hud.hide_goal()


## On to the kickout, from wherever the celebrations or the replay have got to.
func _end_goal() -> void:
	if _play_state == Play.REPLAY:
		_finish_replay()
	else:
		_stop_celebrating()
		_award_kickout(_settle_kickout_team)


# ── Score settle (post-point) ─────────────────────────────────────────────────--

## After a point — or a shot that drifts wide — hold the players and let the ball
## coast on for SCORE_SETTLE_TIME so you actually see it sail over the bar / past the
## post (the camera keeps following it), then award the kickout. The ball keeps flying
## under its own physics while we wait — we just stop awarding the restart instantly.
## A goal (`then_replay`) gets a shorter beat, then celebrations and the slow-motion replay.
func _begin_settle(kickout_team: int, then_replay: bool = false) -> void:
	_cancel_tackles()
	_play_state          = Play.SETTLE
	_settle_timer        = GOAL_SETTLE_TIME if then_replay else SCORE_SETTLE_TIME
	_settle_then_replay  = then_replay
	_settle_kickout_team = kickout_team
	_close_foul()                  # the score ends any running advantage
	_freeze_all(true)              # players hold; the (flying) ball is unaffected


func _tick_settle(delta: float) -> void:
	_settle_timer -= delta
	_update_hud_indicators()
	if _settle_then_replay:
		if _goal_age < REPLAY_AFTER:
			_goal_replay.record()
		_check_goal_skip(delta)
		if _play_state == Play.SETTLE and _settle_timer <= 0.0:
			if _is_celebrating:
				_stop_celebrating()
				_start_replay(_settle_kickout_team)
			else:
				_celebrate()
		return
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

	if Referee.is_out(bp) and _foul.is_open() and _ball.last_touch_team == _foul.team:
		_rule(_foul.lose_ball())   # the fouled team put it out: no advantage after all
		return

	# Sideline — thrown/kicked in by the team that did NOT put it out.
	if abs(bp.y) > HALF_WIDTH:
		var spot := Vector2(clampf(bp.x, -HALF_LENGTH, HALF_LENGTH), signf(bp.y) * HALF_WIDTH)
		_award_sideline(_other_team(_ball.last_touch_team), spot)
		return

	# Crossed an end line without scoring.
	if abs(bp.x) >= HALF_LENGTH:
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
			_hud.show_event("Wide!", 1.0)
			_crowd_audio.react_wide(bp.y, attacking)
			_commentary.wide((_ball.shooter as AIPlayer).stats, CrowdAudio.is_near_miss(bp.y), _shot_from())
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
	_recorder.ball_dead()
	_end_high_ball()
	_phase_possession_team = -1
	_phase_possession_age  = 0.0
	_set_restart_runs(null)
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
	_ball.clear_kick()
	_kickout_pending = false   # or whoever won the throw-in would have a mark
	_advanced_mark.cancel()
	_goal_replay.forget()
	_prev_ball_pos        = Vector2.ZERO
	_prev_ball_height     = 0.0


## Start a half: the ball goes up between one player from each team (see ThrowIn). Everyone keeps their
## place until it is won.
func _throw_in() -> void:
	for roster: Array in [_team_a, _team_b]:
		var homes := PackedVector2Array()
		for ai: AIPlayer in roster:
			homes.append(ai.home_position)
		var picked := ThrowIn.pick(homes)
		(roster[picked.x] as AIPlayer).global_position = ThrowIn.contest_spot(roster[0].team)
		(roster[picked.y] as AIPlayer).global_position = ThrowIn.wait_spot(roster[0].team)
	_ball.ball_state     = Ball.State.FLYING
	_ball.velocity       = ThrowIn.velocity(_ball.wind)
	_ball.height         = ThrowIn.HEIGHT
	_ball.vertical_speed = ThrowIn.SPEED
	_flight_judged       = false
	_throwing_in         = true
	for ai: AIPlayer in _all_players():
		ai.ordered_to = ai.global_position
	_audio.play(&"whistle_short")
	_crowd_audio.react_start()
	_commentary.started(_half)


func _end_throw_in() -> void:
	_throwing_in = false
	for ai: AIPlayer in _all_players():
		ai.ordered_to = Vector2.INF


# ── Match clock ────────────────────────────────────────────────────────────────

func _update_clock_display() -> void:
	var t    := minf(_match_time, MatchEnding.seconds(_half))
	var mins := int(t) / 60
	var secs := int(t) % 60
	_hud.set_clock("%s  %02d:%02d" % [MatchEnding.short_name(_half), mins, secs])


func _on_half_over() -> void:
	_clock_frozen = true
	_end_penalty()
	_match_time   = MatchEnding.seconds(_half)
	_update_clock_display()
	var next := MatchEnding.next_period(_half, _is_level(), _ending)
	if next != 0:
		_take_break(next)
	elif MatchEnding.needs_penalties(_is_level(), _ending):
		_take_penalties()
	else:
		_finish()


func _is_level() -> bool:
	return _lead() == 0


## Points the home team is ahead by.
func _lead() -> int:
	return _home_goals * 3 + _home_points - _away_goals * 3 - _away_points


## Stop play dead between two periods: end any tackle, freeze everyone, and kill the ball so a
## shot in flight can't sneak in during the break.
func _stop_play() -> void:
	_cancel_tackles()
	_close_foul()
	_halftime_pause = true
	_freeze_all(true)
	_ball.ball_state      = Ball.State.FREE
	_ball.carrier         = null
	_ball.velocity        = Vector2.ZERO
	_ball.global_position = Vector2.ZERO   # park it safely in-bounds for the break
	_ball.height          = 0.0
	_ball.vertical_speed  = 0.0
	_crowd_audio.react_break()


func _take_break(next: int) -> void:
	_stop_play()
	_audio.play(&"whistle_half")
	if _half == 1:
		for squad in _squads:
			squad.reach_half_time(_lead() if squad.team == 0 else -_lead(), _squads[1 - squad.team])
		_ceremony.show_half_time("Half time", _scores(), BreakBoard.details_of(_report()))
	elif _half == MatchEnding.FULL_TIME:
		_ceremony.show_huddles("Level at full time", _scores(), "Extra time: ten minutes each way")
	else:
		_ceremony.show_huddles("Half time in extra time", _scores(), "")
	if _half == MatchEnding.FULL_TIME:
		for squad in _squads:
			squad.start_extra_time()
	await _hold_break(HALF_TIME_LENGTH if _half == 1 else SHORT_BREAK)
	_half       = next
	_match_time = 0.0
	_make_changes()
	_reset_to_centre()
	# TODO: teams swap ends at half-time
	_freeze_all(false)
	_halftime_pause = false
	_clock_frozen = false
	_throw_in()


## Still level after extra time, and it must finish today.
func _take_penalties() -> void:
	_stop_play()
	_audio.play(&"whistle_half")
	_ceremony.show_huddles("Still level", _scores(), "Penalties will settle it")
	await _hold_break(SHORT_BREAK)
	_start_shootout()


# ── Breaks ─────────────────────────────────────────────────────────────────────
# MatchCeremony is all that is seen of one. Only the clock below is part of the match, so a break
# ends at the same step however it looks.

const PARADE_LENGTH    := 10.0  # before a final
const HALF_TIME_LENGTH := 9.0   # seconds; a press of pass ends any break early
const SHORT_BREAK      := 6.0   # before and during extra time, and before penalties
const FULL_TIME_LENGTH := 4.0   # celebrating before the report …
const FINAL_LENGTH     := 12.0  # … and when there is a cup to lift
const BREAK_GUARD      := 0.8   # a press this soon was meant for the match

signal _break_over

var _break_left := 0.0
var _break_age  := 0.0


## Wait for `seconds` of match time, or until somebody presses pass. Then play goes on.
func _hold_break(seconds: float) -> void:
	_break_left = seconds
	_break_age = 0.0
	await _break_over
	if not _full_time:
		_ceremony.go_on()


## Nobody moves until there has been a parade. It starts with the first step, when every computer
## is ready.
func _wait_for_parade(occasion: MatchOccasion) -> void:
	_parade_note = "%s. Attendance %s" % [WeatherRules.name_of(occasion), Occasions.with_commas(occasion.attendance)]
	_halftime_pause = true
	_clock_frozen = true
	_freeze_all(true)


func _hold_parade() -> void:
	_ceremony.show_parade(_parade_note)
	_parade_note = ""
	await _hold_break(PARADE_LENGTH)
	_freeze_all(false)
	_halftime_pause = false
	_clock_frozen = false
	_throw_in()
	_say_first_words()


func _tick_break(delta: float) -> void:
	if _break_left <= 0.0:
		return
	_break_age += delta
	if _break_age > BREAK_GUARD and _break_left > MatchCeremony.FADE and _slots.any(
			func(seat: PlayerInput) -> bool: return seat.just_pressed("pass")):
		_break_left = MatchCeremony.FADE + delta
	var was_bright := _break_left > MatchCeremony.FADE
	_break_left -= delta
	if was_bright and _break_left <= MatchCeremony.FADE and not _full_time:
		_ceremony.fade_out()
	if _break_left <= 0.0:
		_break_over.emit()


## The board and the celebrations at the end, before the report.
func _show_ending(winner: int, has_cup: bool) -> void:
	var note := "" if _penalties.is_empty() else "%s win %d-%d on penalties" % [
			_club_of(winner).club_name, _penalties.max(), _penalties.min()]
	if note == "" and _hud.commentary.level != GameSettings.Talk.OFF:
		note = _commentary.verdict(winner)
	_ceremony.show_ending("%s are the champions" % _club_of(winner).club_name if has_cup else "Full time",
			_scores(), note, winner, has_cup)
	if winner != -1:
		_crowd_audio.react_win(winner)


## The team that won, or -1 if nobody did.
func _winner() -> int:
	var margin := _home_goals * 3 + _home_points - _away_goals * 3 - _away_points
	if not _penalties.is_empty():
		margin = _penalties[0] - _penalties[1]
	return -1 if margin == 0 else 0 if margin > 0 else 1


## "1-08" for each team.
func _scores() -> Array:
	return ["%d-%02d" % [_home_goals, _home_points], "%d-%02d" % [_away_goals, _away_points]]


## How to go on, for the first seat at this computer.
func _break_prompt(what := "go on") -> String:
	for seat: PlayerInput in _slots:
		if not seat.is_away:
			var control := ControlNames.of("pass", seat.is_keyboard)
			return "%s%s to %s" % [control.left(1).to_upper(), control.substr(1), what]
	return ""


# ── Shoot-out ──────────────────────────────────────────────────────────────────
# Shootout keeps the score and says who is next. Everyone waits out the field but the taker and
# the keeper, who play it as they would any penalty.

const SHOOTOUT_END   := 1.0    # both teams kick at the goal at this end
const PENALTY_READY  := 1.2    # seconds before the taker may kick
const PENALTY_AI     := 2.0    # … and before an AI taker does
const PENALTY_FLIGHT := 2.5    # a kick that has come to nothing by now is a miss
const PENALTY_ZOOM   := 3.2    # close enough to see which way the taker turns
const PENALTY_VIEW   := -260.0 # the camera leans this far up the pitch, so the goal clears the words on screen
const PENALTY_AFTER  := 1.6    # seconds to take in what happened
const PENALTY_HOLD   := 0.45   # … when the keeper catches one during the match, and play goes on

var _shootout: Shootout = null
var _penalty_time := 0.0
var _penalty_held := 0.0       # seconds the keeper has had hold of one during the match
var _penalty_struck := false
var _penalty_judged := false
var _penalty_duel: PenaltyDuel = null   # when a person is in goal and the taker is an AI


func _start_shootout() -> void:
	var teams: Array[Array] = [_squads[0].players, _squads[1].players]
	_shootout = Shootout.between(teams, _rng, [_squads[0].empty_places(), _squads[1].empty_places()])
	_crowd_audio.set_stakes(1.0)
	_commentary.shootout_started()
	_halftime_pause = false
	_play_state = Play.SHOOTOUT
	_hud.set_clock("PENALTIES")
	_place_penalty()


func _penalty_keeper() -> AIPlayer:
	return (_team_b if _shootout.next_team() == 0 else _team_a)[0]


func _place_penalty() -> void:
	var taker := _everyone[_shootout.next_team()][_shootout.next_taker()] as AIPlayer
	var keeper := _penalty_keeper()
	for t in _all_players():
		var ai := t as AIPlayer
		var side := -1.0 if ai.team == 0 else 1.0
		ai.cancel_windup()
		ai.get_up()
		ai.attack_end(SHOOTOUT_END)
		ai.is_carrying        = false
		ai.is_ball_chaser     = false
		ai.is_set_piece_taker = false
		ai.goals_only         = false
		ai.keeps_line         = false
		ai.guards_penalty     = false
		ai.frozen             = ai != keeper
		ai.velocity           = Vector2.ZERO
		ai.global_position    = Vector2(SHOOTOUT_END * 230.0, side * (24.0 + 24.0 * ai.jersey))
	keeper.attack_end(-SHOOTOUT_END)
	_camera.move_in(PENALTY_ZOOM, SHOOTOUT_END * HALF_LENGTH, PENALTY_VIEW)
	_look_from_behind(taker, keeper)
	var spot := Vector2(SHOOTOUT_END * (HALF_LENGTH - Referee.PENALTY_DIST), 0.0)
	(_team_a if keeper.team == 1 else _team_b)[0].global_position = Vector2(
			SHOOTOUT_END * (HALF_LENGTH - 30.0), 330.0)   # the other keeper waits by the end line
	taker.global_position    = spot
	taker.is_set_piece_taker = true
	taker.set_piece_locked   = true
	taker.goals_only         = true
	_ball.dead = false
	_give_ball_to(taker, spot)
	_ball.on_ground = true
	taker.facing = Vector2(SHOOTOUT_END, 0.0)
	_set_set_piece_controller(taker)
	_man_the_goal(taker, keeper)
	keeper.global_position = Vector2(SHOOTOUT_END * (HALF_LENGTH - Goalkeeping.GUARD_MIN_X), 0.0)
	_save_rolled    = false
	_penalty_time   = 0.0
	_penalty_struck = false
	_penalty_judged = false
	_sp_label = "%s %d-%d %s%s\n%s to kick" % [_home_club.club_name, _shootout.goals[0], _shootout.goals[1],
			_away_club.club_name, ", sudden death" if _shootout.is_sudden_death() else "", taker.stats.player_name]
	if taker.is_human_controlled:
		_sp_label += ": aim, hold shoot and let go"
	if keeper.keeps_line:
		_sp_label += "\nIn goal: " + ControlNames.fill_in("left or right, and {tackle} to dive",
				keeper.input.is_keyboard, false)
	_hud.set_status(_sp_label)
	_crowd_audio.hold_breath(spot.x)


## Put somebody of `keeper`'s team in goal for a penalty by `taker`, if there is anybody to. They dive by hand, and an
## AI who kicks against them shows where first.
func _man_the_goal(taker: AIPlayer, keeper: AIPlayer) -> void:
	_set_set_piece_controller(keeper)
	keeper.keeps_line = keeper.is_human_controlled
	keeper.guards_penalty = not keeper.keeps_line
	_penalty_duel = PenaltyDuel.new(_rng, taker.difficulty, keeper.input.lag) \
			if keeper.keeps_line and not taker.is_human_controlled else null


## Show a penalty from behind `taker`.
func _look_from_behind(taker: AIPlayer, keeper: AIPlayer) -> void:
	for t in _all_players():
		(t as AIPlayer).aims_at_goal = t == taker
	var players := _all_thirty()
	_penalty_view.open(signf(taker._goal_centre.x), players.find(taker), players.find(keeper))


## Left and right are what they are on screen, while a penalty is seen from behind.
func _turn_controls() -> void:
	for slot: PlayerInput in _slots:
		slot.head_on = _penalty_view if _penalty_view.is_open else null


func _tick_shootout(delta: float) -> void:
	_penalty_time += delta
	if _penalty_judged:
		if _penalty_time >= PENALTY_AFTER:
			_next_penalty()
		return
	var taker := _everyone[_shootout.next_team()][_shootout.next_taker()] as AIPlayer
	if taker.is_carrying:
		if _penalty_time >= PENALTY_READY:
			taker.set_piece_locked = false
		if taker.is_human_controlled:
			_update_power_bar()
		elif _penalty_duel != null:
			_tick_penalty_duel(taker, _penalty_keeper())
		elif _penalty_time >= PENALTY_AI:
			taker.take_set_piece(true, false)
		return
	if not _penalty_struck:
		_penalty_struck = true
		_penalty_time   = 0.0
		_hud.hide_power()
	_check_keeper_save()
	var verdict := Referee.scoring_verdict(_prev_ball_pos, _prev_ball_height, _ball.global_position,
			_ball.height)
	_prev_ball_pos    = _ball.global_position
	_prev_ball_height = _ball.height
	if _ball.shooter != null and verdict["scored"]:
		_judge_penalty(verdict["is_goal"], "Over the bar!")
	elif _ball.shooter == null or _ball.carrier != null:
		_judge_penalty(false, "Saved!")
	elif absf(_ball.global_position.x) >= HALF_LENGTH or _penalty_time >= PENALTY_FLIGHT:
		_judge_penalty(false, "Wide!")


## An AI's run-up against a person in goal.
func _tick_penalty_duel(taker: AIPlayer, keeper: AIPlayer) -> void:
	var end := signf(taker._goal_centre.x)
	var dive := signf(keeper.velocity.y) if keeper.is_diving() else 0.0
	if _penalty_duel.turns(_penalty_time, keeper.global_position.y, dive):
		taker.facing = _penalty_duel.look(end)
	var charged := _penalty_time - _penalty_duel.kick_at + KickPower.charge_time(AIPlayer.AI_GOAL_POWER)
	if _penalty_time >= _penalty_duel.kick_at:
		taker.strike(_penalty_duel.target(end * HALF_LENGTH))
	elif charged > 0.0:
		taker.wind_up(charged)


func _judge_penalty(is_goal: bool, miss: String) -> void:
	var team := _shootout.next_team()
	var taker := _everyone[team][_shootout.next_taker()] as AIPlayer
	_commentary.shootout_kick(taker.stats, _penalty_keeper().stats, is_goal, miss == "Saved!")
	_shootout.record(is_goal)
	_penalty_judged = true
	_penalty_time   = 0.0
	_hud.show_event("GOAL!" if is_goal else miss, PENALTY_AFTER)
	_hud.set_status("%s %d-%d %s" % [_home_club.club_name, _shootout.goals[0], _shootout.goals[1],
			_away_club.club_name])
	if is_goal:
		_ball.in_net = true
		_crowd.cheer(team, true)
		_crowd_audio.react_score(team, true)
	elif miss == "Saved!":
		_crowd_audio.react_save(_other_team(team), true)
		_crowd.stir(_other_team(team), 0.7)
	else:
		_crowd_audio.react_wide(0.0, team)


func _next_penalty() -> void:
	if not _shootout.is_over():
		_place_penalty()
		return
	_hud.clear_status()
	_play_state = Play.LIVE
	_penalty_view.close()
	_camera.pull_back(_play_zoom())
	_penalties = _shootout.goals
	_finish()


func _finish() -> void:
	_full_time = true
	_set_speed(1)
	_audio.play(&"whistle_full")
	_crowd_audio.react_break()
	_crowd_audio.set_stakes(0.0)
	# Deliver the played result in MatchEngine's canonical shape, so career
	# systems treat a played and a simulated fixture identically. CareerManager
	# records it; in Quick Play nobody does.
	var result := _build_result()
	var report: MatchReport = result["report"]
	var winner := _winner()
	var has_cup := _is_final and winner != -1
	var celebration := FINAL_LENGTH if has_cup else FULL_TIME_LENGTH
	if _live != null:
		_live.tell_full_time(result, celebration)
	MatchEngine.report_play_result(result)
	_cancel_tackles()
	_halftime_pause = true
	_freeze_all(true)
	%WatchBar.visible = false
	_show_ending(winner, has_cup)
	await _hold_break(celebration)
	%BreakBoard.hide()
	_show_result(result, report)


## What is on screen once the celebrations are over, with the way out.
func _show_result(result: Dictionary, final_report: MatchReport) -> void:
	%MatchMenu.show_full_time(_score_line() + MatchEnding.text(result), final_report, _team_colors,
			-1 if _both_managed else _managed_team)


# ── HUD updates ────────────────────────────────────────────────────────────────

func _update_power_bar() -> void:
	# The centre power bar follows whichever seat is currently winding up a kick
	# (only one player ever charges at a time with a single ball).
	for s in _slots:
		var c := (s as PlayerInput).controlled as AIPlayer
		if c == null or (s as PlayerInput).is_away:
			continue
		var p := c.windup_power()
		if p >= 0.0:
			_hud.set_power(p, _foot_words(c), c.green_ends(), c.crosshair_power())
			return
	_hud.hide_power()


## What to say of the shot somebody is lining up, if it is going to curl.
func _foot_words(shooter: AIPlayer) -> String:
	var bend: float = shooter.next_kick()["bend"] if shooter.is_lining_up() else 0.0
	if absf(bend) < 0.25:
		return ""
	return "Curling, strong foot" if ShotRules.is_strong_foot(bend, Trademarks.foot(shooter.data)) else "Curling, weak foot"


## Remind whoever plays at this computer what they can press. With several people here there is no one
## answer, and the match menu lists the controls.
func _update_control_bar(delta: float) -> void:
	var here := _slots.filter(func(s: PlayerInput) -> bool: return not s.is_away)
	var settings := GameManager.settings
	if here.size() != 1 or settings.reminders == GameSettings.Reminders.OFF:
		_hud.control_bar.follow(ControlGuide.Moment.NONE, true, delta)
		return
	var seat := here[0] as PlayerInput
	var is_keyboard := _is_at_keyboard(seat)
	_hud.control_bar.watch(seat, settings.hints, is_keyboard, delta)
	var player := seat.controlled as AIPlayer
	var moment := _moment_of(player)
	if moment == ControlGuide.Moment.ON_BALL and player._nearest_enemy_distance() < MARKED:
		moment = ControlGuide.Moment.MARKED_ON_BALL
	_hud.control_bar.follow(moment, is_keyboard, delta,
			settings.hints if settings.reminders == GameSettings.Reminders.UNTIL_LEARNT else null)


func _is_at_keyboard(seat: PlayerInput) -> bool:
	return seat.is_keyboard


## What `player`, who a person controls, can do now.
func _moment_of(player: AIPlayer) -> ControlGuide.Moment:
	if player == null or _halftime_pause or _full_time or _play_state in [Play.REPLAY, Play.SETTLE, Play.WHISTLE]:
		return ControlGuide.Moment.NONE
	if player.goals_only and player.is_carrying:
		return ControlGuide.Moment.PENALTY
	if _penalty_view.is_open and player == _penalty_view.taker and player.is_carrying:
		return ControlGuide.Moment.PENALTY_IN_PLAY
	if _penalty_view.is_open and player == _penalty_view.keeper:
		return ControlGuide.Moment.PENALTY_AGAINST
	if _play_state == Play.SHOOTOUT:
		return ControlGuide.Moment.NONE
	if player.is_carrying and _play_state == Play.SET_PIECE:
		if player.crosshair_power() >= 0.0:
			return ControlGuide.Moment.PLACING
		return ControlGuide.Moment.KICKOUT if _ball.kickout_team != -1 \
				else ControlGuide.Moment.SOLO_FREE if _sp_is_free else ControlGuide.Moment.FREE
	if _play_state == Play.SET_PIECE and not player.is_own_player and _sp_taker != null and _sp_taker.team != player.team:
		return ControlGuide.Moment.RESTART_AGAINST
	if player.is_carrying and player.windup_power() >= 0.0:
		return ControlGuide.Moment.SHOOTING if player.is_shooting() else ControlGuide.Moment.KICKING
	if player.is_carrying:
		return ControlGuide.Moment.ON_BALL
	if _high_ball != null:
		return ControlGuide.Moment.HIGH_BALL
	if _is_shot_at(player) or player.has_to_save():
		return ControlGuide.Moment.IN_GOAL
	if player.is_own_player and player.is_keeper:
		return ControlGuide.Moment.KEEPER_WAITING if _can_hurry() else ControlGuide.Moment.KEEPER
	var carrier := _current_carrier()
	if carrier == null:
		return ControlGuide.Moment.OWN_LOOSE_BALL if player.is_own_player else ControlGuide.Moment.LOOSE_BALL
	if player.block_left < INF:
		return ControlGuide.Moment.BLOCKING
	if carrier.team == player.team:
		return ControlGuide.Moment.OWN_TEAM_BALL if player.is_own_player else ControlGuide.Moment.TEAM_BALL
	return ControlGuide.Moment.OWN_DEFENDING if player.is_own_player else ControlGuide.Moment.DEFENDING


## Show everybody here who plays as one player where they are needed.
func _update_place_guides(delta: float) -> void:
	var seats := _own_players_here()
	for i in seats.size():
		_update_place_guide(_place_guides[i], seats[i].controlled, delta)


func _update_place_guide(guide: PlaceGuide, own: AIPlayer, delta: float) -> void:
	var place := _place_wanted(own)
	if place.is_finite() and own.has_to_save():
		guide.show_now(own.drawn_spot(), place)
	elif place.is_finite():
		guide.show_place(own.drawn_spot(), place, own.marker_color, delta)
	else:
		guide.clear()


## Where somebody's own player is needed, or Vector2.INF.
func _place_wanted(own: AIPlayer) -> Vector2:
	return own.place_to_be() if own != null and _play_state == Play.LIVE \
			and not _halftime_pause and not Referee.is_out(_ball.global_position) else Vector2.INF


## Show where the ball is going: for a human carrier, the kick they would make now; for a
## ball in the air, where it comes down. The kick is forecast from the values that will
## launch it, so only its random aim error is left out, and that is drawn as a spread.
func _update_kick_preview() -> void:
	_camera.look_at_spot = Vector2.INF
	_camera.also_show = Vector2.INF
	_camera.is_hurried = false
	var on := _own_players_here().filter(func(s: PlayerInput) -> bool: return s.controlled != null)
	on = on.filter(func(s: PlayerInput) -> bool: return _is_near_play(s.controlled))
	if not on.is_empty():   # between them, if there are several
		_camera.look_at_spot = Vector2.ZERO
		for seat: PlayerInput in on:
			_camera.look_at_spot += (seat.controlled as AIPlayer).drawn_spot() / on.size()
	if _halftime_pause or _play_state not in [Play.LIVE, Play.SET_PIECE, Play.SHOOTOUT]:
		_kick_preview.clear()
		return
	var tick := 1.0 / PHYSICS_RATE
	if _ball.ball_state == Ball.State.FLYING:
		if Referee.is_out(_ball.global_position):
			return   # over the line but not judged until the next tick: keep the last marks
		var fall := KickForecast.run(_ball.global_position, _ball.velocity, _ball.height,
				_ball.vertical_speed, _ball.drift(), tick, _ball.shooter != null)
		_kick_preview.show_flight(fall, _high_ball != null, _ball.is_two, _high_ball_favour())
		if on.is_empty():
			_camera.look_at_spot = fall.landing
			_camera.is_hurried   = _high_ball != null
		return
	var kicker := _current_carrier()
	if kicker == null or not kicker.is_human_controlled:
		_kick_preview.clear()
		return
	var kick := kicker.next_kick()
	var kind: StringName = kick["kind"]
	var is_pass := kind == KickForecast.HAND_PASS or kind == KickForecast.KICK_PASS or kicker.is_taking_kickout()
	var launch := KickForecast.launch(kind, kick["dir"], kick["power"]) if is_pass \
			else ShotRules.launch(_ball.global_position, kick["dir"], kick["power"],
					kind == KickForecast.GOAL, kick["bend"])
	var drift: Vector2 = _ball.wind + launch.get("curl", Vector2.ZERO)
	var forecast := KickForecast.run(_ball.global_position, launch["velocity"], launch["height"],
			launch["vertical_speed"], drift, tick, not is_pass)
	var receiver: AIPlayer = null
	var lost := false
	if is_pass:
		receiver = _first_to_ball(forecast, kicker)
		lost = forecast.goes_out if receiver == null else receiver.team != kicker.team
	else:
		lost = forecast.result == KickForecast.WIDE
	kicker.forecast_receiver = null if lost else receiver
	if kicker.input.is_away:   # their aim is for their own screen
		_kick_preview.clear()
		return
	_kick_preview.show_kick(forecast, kicker.marker_color, null if lost else receiver, lost,
			kick["spread"], kick["committed"], _is_two_from(kicker), kicker)
	var is_placing := kicker.is_placing_kick() and not kicker.is_lining_up()
	_kick_preview.show_crosshair(kicker.crosshair_shown() if is_placing else Vector2.INF, kicker.is_on_crosshair())
	# A long kick lands off screen unless the camera looks ahead, from the charge until it lands.
	if is_placing:
		_camera.look_at_spot = kicker.crosshair_shown()
		_camera.is_hurried   = true   # or the spot under a mouse goes on sliding
	elif kicker.windup_power() >= 0.0:
		_camera.look_at_spot = forecast.landing
	if kicker.is_lining_up():
		_camera.look_at_spot = kicker._goal_centre
		_camera.also_show    = kicker._goal_centre


## Have the camera go closer near the goals and back out for kickouts and long balls.
func _update_view() -> void:
	var own: Array[AIPlayer] = []
	for seat: PlayerInput in _slots:
		if not seat.is_away and seat.controlled != null and _is_near_play(seat.controlled):
			own.append(seat.controlled)
	var landing := Vector2.INF
	if _high_ball != null:
		landing = _high_ball.spot
	elif own.any(func(p: AIPlayer) -> bool: return p.windup_power() >= 0.0 or p.is_placing_kick()):
		landing = _camera.look_at_spot
	PlayView.show(_camera, _ball, own, _play_state == Play.SET_PIECE and _ball.kickout_team != -1, landing,
			_play_state == Play.REPLAY)


## False for a person in goal while play is far away.
func _is_near_play(own: AIPlayer) -> bool:
	return not own.is_keeper or own.global_position.distance_to(_ball.global_position) < KEEPER_IN_VIEW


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

## Steps violation — free to the opposition. They didn't have the ball, so there is no
## advantage to play. If the carrier's own team was playing advantage, they get that free.
func _on_foul(pos: Vector2, team: int) -> void:
	if _foul.is_open() and _foul.team == team:
		_rule(_foul.lose_ball())
		return
	_blow_whistle("Steps! Free kick", FREE_KICK, _other_team(team), pos, Referee.Card.NONE)


## Illegal tackle. The carrier is knocked over, or rides it and keeps the ball. In the large
## square it is a penalty; anywhere else the referee looks for an advantage first.
func _on_tackle_foul(defender: AIPlayer, victim: AIPlayer) -> void:
	defender.stats.fouls += 1
	var spot := victim.global_position
	var from_behind := not defender.is_legal_tackle_angle(victim)
	var penalty := Referee.in_large_square(spot, signf(_attack_goal_x(victim.team)))
	_book(defender, from_behind, penalty or _is_through(victim))
	_crowd_audio.react_foul(victim.team)
	_audio.play(&"tackle", 0.9)
	if not penalty and not from_behind and _rng.randf() < Referee.stay_up_chance(defender.data, victim.data):
		defender.foul_ridden_by(victim)
		_impacts.strike(MatchImpacts.Kind.FOUL, victim, defender)
	else:
		_impacts.strike(MatchImpacts.Kind.KNOCKDOWN, victim, defender)
		defender.knock_down(victim, FOUL_SPILL_SPEED)   # heard when they land
		_camera.add_shake(FOUL_SHAKE)
	if penalty:
		_commentary.penalty_given(victim.team)
		_blow_whistle(PENALTY, PENALTY, victim.team, _penalty_spot(victim.team), _card)
		return
	_hud.show_event("Foul!", 0.9)
	_foul.open(victim.team, spot, _card)


## Decide on a card for `by`. It is shown with the free, or once there has been an advantage, and a player who
## has to go does so when the ball is next dead.
func _book(by: AIPlayer, from_behind: bool, stopped_chance: bool) -> void:
	_show_late_card()   # for a foul just before, or nobody would know who goes off for it
	var squad := _squads[by.team]
	var given := Discipline.card_for(from_behind, stopped_chance, squad.roll())
	_card = squad.book(by.jersey - 1, given, _recorder)
	_card_stats = by.stats
	if _card == Referee.Card.NONE:
		return
	var who := by.stats.player_name.get_slice(" ", 1) if by.data.id != 0 else by.stats.player_name
	_card_words = "%s: %s" % [Discipline.card_name(_card).capitalize(), who]
	match _card:
		Referee.Card.BLACK: _card_words += "\nTen minutes in the sin bin"
		Referee.Card.RED: _card_words += "\nSent off" if given == Referee.Card.RED else "\nA second card: sent off"


## Show the card for a foul that was played on from.
func _show_late_card() -> void:
	if _card == Referee.Card.NONE:
		return
	_official.signal_card(_card)
	_hud.show_event(_card_words, 2.2)
	_commentary.carded(_card_stats)
	_card = Referee.Card.NONE


# ── Advantage and the whistle ─────────────────────────────────────────────────--

func _tick_advantage(delta: float) -> void:
	var carrier := _current_carrier()
	_rule(_foul.update(delta, carrier.team if carrier != null else -1))


## Act on the referee's ruling about the open foul.
func _rule(ruling: FoulAdvantage.Ruling) -> void:
	match ruling:
		FoulAdvantage.Ruling.ADVANTAGE:
			_official.signal_advantage()
			_hud.set_status("Advantage — %s" % _club_of(_foul.team).club_name)
		FoulAdvantage.Ruling.OVER:
			_official.end_signal()
			_hud.clear_status()
			_show_late_card()
		FoulAdvantage.Ruling.FREE:
			_blow_whistle("Free kick!", FREE_KICK, _foul.team, _foul.spot, _foul.card)
		FoulAdvantage.Ruling.CALL_BACK:
			_blow_whistle("Called back! Free kick", FREE_KICK, _foul.team, _foul.spot, _foul.card)


## Forget any open foul, because a score or another restart has overtaken it.
func _close_foul() -> void:
	if _foul.is_open():
		_foul.close()
		_official.end_signal()
		_hud.clear_status()
		_show_late_card()


## Stop play for a foul. The referee signals and the taker walks to `spot`; then
## _tick_whistle hands over to the set piece called `label`.
func _blow_whistle(event: String, label: String, team: int, spot: Vector2, card: Referee.Card) -> void:
	_foul.close()
	if card == Referee.Card.NONE:
		card = _card   # for a foul before this one
	_card = Referee.Card.NONE
	_cancel_tackles()
	_kickout_pending = false
	_play_state    = Play.WHISTLE
	_whistle_timer = 0.0
	_whistle_go    = false
	_whistle_label = label
	_whistle_spot  = _clamp_to_pitch(spot)
	_audio.play(&"whistle_foul")
	_official.signal_free(team, card)
	_hud.clear_status()
	_hud.hide_power()
	if card == Referee.Card.NONE:
		_hud.show_event(event, 1.4)
	else:
		_hud.show_event("%s\n%s" % [event, _card_words], 2.4)
		if _card_stats != null:
			_commentary.carded(_card_stats)
	for t in _all_players():
		var ai := t as AIPlayer
		ai._drop_carry()
		ai.cancel_windup()
		ai.is_ball_chaser   = false
		ai.is_press_support = false
	if _ball.ball_state == Ball.State.CARRIED:
		_ball.ball_state = Ball.State.FREE
	_ball.carrier = null
	_ball.dead    = true
	_sp_taker = _nearest_player(team, _whistle_spot)
	_sp_taker.ordered_to = _whistle_spot
	_forget_switches()
	_camera.ball = _sp_taker   # the ball may be far from where the free is


func _tick_whistle(delta: float) -> void:
	_whistle_timer += delta
	for slot in _roaming_humans_on(_sp_taker.team):
		_whistle_go = _whistle_go or slot.just_pressed("solo")
	_update_hud_indicators()
	_push_opponents_back(_sp_taker.team, _whistle_spot, STAND_BACK_SPEED * delta)
	if _is_penalty():
		_clear_for_penalty(_sp_taker, STAND_BACK_SPEED * delta)
	var there := _sp_taker.global_position.distance_to(_whistle_spot) <= WHISTLE_ARRIVED
	var goes := _whistle_go and _whistle_label == FREE_KICK \
			and SoloAndGo.is_allowed(_sp_taker.team, _whistle_spot)
	if (there and (goes or _whistle_timer >= WHISTLE_TIME)) or _whistle_timer >= WHISTLE_MAX_TIME:
		_award_set_piece(_whistle_label, _whistle_spot, _sp_taker)
		_sp_taker.wants_to_go = goes


# ── The mark ──────────────────────────────────────────────────────────────────--

## Once a kickout is outside the arc, the team who took it can play it too.
func _check_kickout_out() -> void:
	if _ball.kickout_team != -1 and KickoutRules.is_out(_ball.kickout_team, _ball.global_position):
		_ball.kickout_team = -1


## Look for a mark of either kind once somebody has the ball.
func _check_mark() -> void:
	var catcher := _ball.carrier as AIPlayer if _ball.ball_state == Ball.State.CARRIED else null
	if catcher == null:
		_advanced_mark.advance(get_physics_process_delta_time(), _ball.ball_state == Ball.State.FREE)
	elif _advanced_mark.gathered(catcher.team, catcher.global_position) and not catcher.is_keeper:
		_hud.show_event("Mark!", 1.5)
		_award_free(catcher.team, catcher.global_position)
		_sp_is_mark = true
	else:
		_check_kickout_mark()


## Resolve a mark: the first player to gather a kickout. If it's the kicking team
## catching beyond the 45 m line, award them a free (mark); otherwise just play on.
func _check_kickout_mark() -> void:
	if not _kickout_pending:
		return
	if _ball.ball_state != Ball.State.CARRIED or _ball.carrier == null:
		return
	var catcher := _ball.carrier as AIPlayer
	_kickout_pending = false
	if catcher.team != _kickout_team or catcher.is_keeper:
		return   # opposition broke it up, or the keeper kept it short — no mark
	if KickoutRules.is_mark(_kickout_team, catcher.global_position):
		_hud.show_event("Mark!", 1.5)
		_award_free(catcher.team, catcher.global_position)


# ── Referee awards ───────────────────────────────────────────────────────────--

func _award_free(team: int, pos: Vector2) -> void:
	var spot := _clamp_to_pitch(pos)
	_award_set_piece(FREE_KICK, spot, _nearest_player(team, spot))


func _penalty_spot(team: int) -> Vector2:
	var goal_x := _attack_goal_x(team)
	return Vector2(goal_x - signf(goal_x) * Referee.PENALTY_DIST, 0.0)


func _award_45(team: int, end_sign: float, y: float) -> void:
	var spot := Vector2(end_sign * Referee.FORTY_FIVE_X, clampf(y, -HALF_WIDTH + 40.0, HALF_WIDTH - 40.0))
	_award_set_piece(FORTY_FIVE, spot, _nearest_player(team, spot))
	_ball.is_45 = true


func _award_sideline(team: int, spot: Vector2) -> void:
	_award_set_piece("Sideline ball", spot, _nearest_player(team, spot))


func _award_kickout(team: int) -> void:
	if _is_time_up():   # the shot was the last act of the half
		_play_state = Play.LIVE
		_on_half_over()
		return
	# The conceding/defending keeper restarts from the 20 m line (see KickoutRules).
	var keeper := _everyone[team][0] as AIPlayer
	_award_set_piece(KICKOUT, KickoutRules.spot(team), keeper, true)
	_ball.kickout_team = team
	# Arm the mark: the first clean catch beyond the 45 wins a free. Set after the
	# set-piece call, which clears any previous pending mark.
	_kickout_pending = true
	_kickout_team    = team
	_recorder.kickout(team)


func _award_square_ball(defending_team: int) -> void:
	# Free out to the defenders from the front of their large square (20 m line).
	var s    := signf(_defend_goal_x(defending_team))
	var spot := Vector2(s * KickoutRules.SPOT_X, 0.0)   # 20 m line
	_hud.show_event("Square ball!", 1.5)
	_award_set_piece(FREE_OUT, spot, _nearest_player(defending_team, spot))


# ── Set-piece framework ─────────────────────────────────────────────────────--

## Stop play, place the ball with `taker`, and force the opposition to stand
## back. Only the taker is frozen (holding the spot); everyone else is free to
## move and make runs, but no one can win the ball until the kick (chasers and
## tackles are off). The taker then holds the ball until they kick it:
##  • human's team → control is handed over and the kick is armed immediately, so
##    there is no enforced wait — aim & kick in your own time;
##  • opposition   → the AI waits AI_SET_PIECE_DELAY and a bit (so you get a beat to
##    react), then kicks as soon as somebody is free.
## Pass `reset_home` (kickouts) to snap both teams back to their formation spots
## first. Play resumes the moment the taker releases the ball.
func _award_set_piece(label: String, spot: Vector2, taker: AIPlayer, reset_home: bool = false) -> void:
	taker = _place_kicker_for(label, spot, taker)
	_sp_is_foul = _play_state == Play.WHISTLE
	if _play_state != Play.WHISTLE:   # already blown for a foul
		_audio.play(&"whistle_short")
	_recorder.ball_dead()
	_cancel_tackles()
	var was := taker.data
	_end_penalty()
	_make_changes()
	if taker.is_off or taker.data != was and not reset_home:
		taker = _nearest_player(taker.team, spot)
	# Any whistle ends a running advantage and clears a pending mark.
	_close_foul()
	_camera.ball     = _ball
	_kickout_pending = false
	_sp_is_mark = false
	_throwing_in = false
	_advanced_mark.cancel()
	_play_state   = Play.SET_PIECE
	_sp_timer     = 0.0
	# No countdown for a human taker; the AI waits a beat before kicking.
	var human_team := taker.is_own_player or not _roaming_humans_on(taker.team).is_empty()
	_sp_countdown = 0.0 if human_team \
			else AI_SET_PIECE_DELAY + _rng.randf_range(0.0, AI_SET_PIECE_VARIES)
	_sp_taker     = taker
	_sp_label     = label
	_sp_goes_long = _rng.randf() < (_tactics_a if taker.team == 0 else _tactics_b).long_kickouts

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
		ai.wants_to_go        = false
		ai.is_ball_chaser     = false
		ai.frozen             = false
		ai.ordered_to         = Vector2.INF

	# A kickout resets both teams to their formation starting spots, so play
	# restarts from a clean shape rather than wherever the last passage ended.
	if reset_home:
		_reset_to_home_positions()

	taker.global_position = spot
	_give_ball_to(taker, spot)
	_ball.on_ground = label in OFF_THE_GROUND
	if _ball.on_ground:
		taker.facing = Vector2(signf(_attack_goal_x(taker.team)), 0.0)
	_forget_switches()
	if reset_home:
		_official.take_position()
	taker.is_set_piece_taker = true
	taker.set_piece_locked   = true   # can aim during the countdown, but not yet kick
	taker.frozen             = true   # the taker holds the spot until they release it

	# Opposition must retreat the regulation distance from the ball.
	_push_opponents_back(taker.team, spot)
	if _is_penalty():
		_clear_for_penalty(taker)
	# Clear anyone (either team) overlapping the taker's new spot, so a player who
	# was standing where the ball is placed — e.g. whoever just gave away a steps
	# free — is nudged off instead of jittering against the taker's body.
	_separate_from_taker(taker)

	_sp_is_free = label in [FREE_KICK, FREE_OUT] and SoloAndGo.is_allowed(taker.team, spot)
	_sp_ai_goes = _sp_is_free and not human_team and not taker.is_keeper \
			and SoloAndGo.is_on(taker.team, spot, taker._enemy_positions()) and _rng.randf() < SoloAndGo.CHANCE
	if _sp_ai_goes:
		_sp_countdown = SoloAndGo.AI_WAIT
	if human_team:
		# A human team's restart — hand a seat control of the taker and arm it
		# immediately so there is no enforced wait before they can aim and kick.
		_set_set_piece_controller(taker)
		_arm_set_piece()
	else:
		_hud.set_status("%s — %d" % [label, int(ceil(_sp_countdown))])
	_hud.hide_power()
	if label == PENALTY:
		_start_penalty(taker)
	_goal_replay.forget()   # everybody has been moved
	_begin_restart_runs(reset_home)   # last, once it is known who the people control
	if label == PENALTY or (_crowd_audio.stakes >= CrowdMood.URGE_STAKES and not reset_home
			and spot.distance_to(Vector2(_attack_goal_x(taker.team), 0.0)) < CrowdMood.SHOT_RANGE):
		_crowd_audio.hold_breath(spot.x)


## Set up a penalty during the match, once everybody is where they should be. It is seen from behind the taker, and
## somebody on the other team goes in goal.
func _start_penalty(taker: AIPlayer) -> void:
	_save_rolled = false   # a shot just before it had its own chance
	var keeper := (_team_b if taker.team == 0 else _team_a)[0] as AIPlayer
	keeper.get_up()   # they may have dived just before it was given
	keeper.velocity = Vector2.ZERO
	_man_the_goal(taker, keeper)
	if keeper.keeps_line:
		keeper.global_position.y = 0.0
	_penalty_time = 0.0
	_penalty_held = 0.0
	if _penalty_duel != null:   # which has a wait of its own
		_arm_set_piece()
	_look_from_behind(taker, keeper)


## Go back to the usual view as soon as a penalty is no longer a shot on its way: knocked out, or passed. One that
## the keeper has hold of can be seen for a moment longer, as nobody can take it off them.
func _watch_penalty(delta: float) -> void:
	if not _penalty_view.is_open or _play_state != Play.LIVE:
		return
	_penalty_time += delta
	if _ball.carrier != null and _ball.carrier == _penalty_view.keeper:
		_penalty_held += delta
		if _penalty_held > PENALTY_HOLD:
			_end_penalty()
	elif _ball.shooter == null or _ball.carrier != null or _penalty_time > PENALTY_FLIGHT:
		_end_penalty()


## A penalty during the match is over, and whoever was in goal for it has an outfield player again, unless they
## have the ball.
func _end_penalty() -> void:
	if not _penalty_view.is_open or _play_state == Play.SHOOTOUT:
		return
	_penalty_view.close()
	_penalty_duel = null
	_camera.cut()
	var keeper := _penalty_view.keeper
	_penalty_view.taker.aims_at_goal = false
	keeper.keeps_line = false
	keeper.guards_penalty = false
	var slot := _slot_controlling(keeper)
	if slot != null and slot.player_id == 0 and not keeper.is_carrying and _play_state == Play.LIVE:
		slot.switch_timer = 0.0
		_switch_player(slot)


## `taker`, or a person in goal who takes this kind of kick for their team.
func _place_kicker_for(label: String, spot: Vector2, taker: AIPlayer) -> AIPlayer:
	if label not in [FORTY_FIVE, FREE_KICK]:
		return taker
	for seat in _own_player_seats():
		var own := seat.controlled as AIPlayer
		if own != null and own != taker and own.is_keeper and own.team == taker.team and own.data.shooting >= PLACE_KICKER \
				and ShotRules.is_for_place_kicker(spot, own._goal_centre, label == FORTY_FIVE):
			own.get_up()
			_hud.show_event("%s comes up to take it" % seat.label, 1.4)
			return own
	return taker


func _tick_set_piece(delta: float) -> void:
	_sp_timer += delta
	if _sp_taker == null:
		_resume_play()
		return

	# Keep the held ball glued to the taker (it normally tracks the carrier in
	# Ball._physics_process, which also runs, but this guards placement).
	if _sp_taker.is_carrying:
		_ball.global_position = _sp_taker.global_position

	_update_restart_runs(delta)
	_update_team_phases(delta)

	# The opposition may move and make runs, but never inside the regulation
	# distance — hold them out each frame so no one creeps onto the ball before
	# it is kicked (and the human can't park a defender on the taker).
	_push_opponents_back(_sp_taker.team, _sp_taker.global_position)
	if _is_penalty():
		_clear_for_penalty(_sp_taker)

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
		if _sp_is_free and (_sp_ai_goes or _sp_taker.wants_to_go):
			_sp_taker.solo_and_go()
			_hud.show_event("Solo and go!", 1.0)
			_resume_play()
		elif not _sp_taker.is_human_controlled and _sp_is_mark:
			_sp_taker.take_mark()
		elif _penalty_duel != null:
			_penalty_time += delta
			_tick_penalty_duel(_sp_taker, _penalty_view.keeper)
		elif not _sp_taker.is_human_controlled:
			_sp_taker.take_set_piece(_sp_timer >= AI_SET_PIECE_LIMIT, _sp_goes_long)
		else:
			_update_power_bar()          # human may be charging a shot
	else:
		# The taker has kicked/passed → play is live again.
		_penalty_time = 0.0
		_resume_play()


## Send both teams on the runs for the set piece `_sp_taker` is about to take, and have the
## other side pick them up.
func _begin_restart_runs(is_kickout: bool) -> void:
	var team := _sp_taker.team
	var tactics := _tactics_a if team == 0 else _tactics_b
	# A team with a set piece is settled in attack, and the other side settled in its marking.
	_phase_possession_team = team
	_phase_possession_age  = maxf(_tactics_a.counter_window, _tactics_b.counter_window)
	var positions: Array[Vector2] = []
	var busy: Array[int] = []
	for ai: AIPlayer in _everyone[team]:
		positions.append(ai.global_position)
		if ai == _sp_taker or ai.is_down() or ai.is_human_controlled or ai.is_off:
			busy.append(ai.jersey)
	_set_restart_runs(RestartRuns.begin(is_kickout, tactics, team, _sp_taker.global_position,
			positions, busy, _sp_taker.is_human_controlled))


## A press sends whoever the taker is aiming at, and everybody else if it is held. With nobody in line they all
## go at once.
func _poll_restart_runs(slot: PlayerInput) -> void:
	if slot.just_pressed("switch_player"):
		var runner := _aimed_runner()
		_call_restart_runs(runner)
		_runs_held = 0.0 if runner != null else INF
	elif not slot.pressed("switch_player"):
		_runs_held = INF
	elif _runs_held < HOLD_FOR_ALL:
		_runs_held += 1.0 / PHYSICS_RATE
		if _runs_held >= HOLD_FOR_ALL:
			_call_restart_runs()


## A person about to take a kickout, a free or the like sends `only` one on their run, or everybody who is waiting.
func _call_restart_runs(only: AIPlayer = null) -> bool:
	var is_on := _restart_runs != null \
			and (_restart_runs.call_runs() if only == null else _restart_runs.call_run(only.jersey))
	if is_on:
		_hud.show_event("Everybody go!" if only == null else "Go!", 0.6)
	return is_on


## The team-mate waiting to run whom the person taking a restart is aiming at, or null.
func _aimed_runner() -> AIPlayer:
	if _play_state != Play.SET_PIECE or _restart_runs == null or _sp_taker == null or not _sp_taker.is_human_controlled:
		return null
	var positions: Array[Vector2] = []
	for ai: AIPlayer in _everyone[_sp_taker.team]:
		positions.append(ai.global_position)
	var jersey := _restart_runs.aimed_at(_sp_taker.aim_dir, positions,
			_sp_taker.crosshair_shown() if _sp_taker.is_placing_kick() else Vector2.INF)
	return null if jersey == 0 else _everyone[_sp_taker.team][jersey - 1]


## Show a person here who is about to take a restart whom they would send, and where to.
func _update_run_guide() -> void:
	for slot: PlayerInput in _slots:
		var run := [] if slot.is_away else _run_picked_by(slot)
		if not run.is_empty():
			_run_guide.show_run((run[0] as AIPlayer).drawn_spot(), run[1])
			return
	_run_guide.clear()


## [who, where to] for the run that `slot` would send somebody on now, or nothing.
func _run_picked_by(slot: PlayerInput) -> Array:
	var runner := _aimed_runner() if slot.controlled != null and slot.controlled == _sp_taker else null
	return [] if runner == null else [runner, _restart_runs.end_of(runner.jersey)]


## Keep the runs going until somebody gathers the kick.
func _update_restart_runs(delta: float) -> void:
	if _restart_runs == null:
		return
	var in_hand := _play_state == Play.SET_PIECE
	if in_hand and _sp_taker != null and not _sp_taker.is_human_controlled:
		_restart_runs.stop_holding()   # whoever was to take it has left
	if (not in_hand and _ball.carrier != null) or not _restart_runs.advance(delta, in_hand):
		_set_restart_runs(null)


func _set_restart_runs(runs: RestartRuns) -> void:
	_restart_runs = runs
	for t in _all_players():
		(t as AIPlayer).restart_runs = runs


## End the countdown: free the taker to kick and update the on-screen prompt.
func _arm_set_piece() -> void:
	_sp_countdown = 0.0
	if _sp_taker == null:
		return
	_sp_taker.set_piece_locked = false
	if _sp_taker.is_human_controlled:
		_hud.set_status(("%s — aim & kick, or solo and go" if _sp_is_free else "%s — aim & kick") % _sp_label)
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
	_forget_switches()


## Hand a human seat on the taker's team control of the set-piece taker (the seat
## whose player is nearest, so it's the natural one). Other seats keep their
## players; a seat that loses its player is re-seated by _ensure_seats_assigned.
func _set_set_piece_controller(taker: AIPlayer) -> void:
	var humans := _roaming_humans_on(taker.team)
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
		ai.get_up()


func _is_penalty() -> bool:
	return (_whistle_label if _play_state == Play.WHISTLE else _sp_label) == PENALTY


## Move every opponent of `taker_team` out to Referee.SET_PIECE_RETREAT from the ball, by at
## most `step` px each.
func _push_opponents_back(taker_team: int, spot: Vector2, step: float = INF) -> void:
	var opp: Array = _team_b if taker_team == 0 else _team_a
	var retreat := Referee.SET_PIECE_RETREAT
	for t in opp:
		var ai := t as AIPlayer
		var off := ai.global_position - spot
		var d := off.length()
		if d < retreat and not ai.is_down() and not (ai.is_keeper and _is_penalty()):
			var dir := off.normalized() if d > 0.01 else Vector2.UP
			ai.global_position = _clamp_to_pitch(spot + dir * minf(retreat, d + step))


## Move everybody outside the 20 m line and the D, by at most `step` px each, but for `taker` and the goalkeeper
## facing them, who has to be on the goal line.
func _clear_for_penalty(taker: AIPlayer, step: float = INF) -> void:
	var end_sign := signf(_attack_goal_x(taker.team))
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		if ai == taker or ai.is_down():
			continue
		var out := Referee.clear_of_penalty(ai.global_position, end_sign)
		if ai.is_keeper and ai.team != taker.team:
			out = Vector2(end_sign * (HALF_LENGTH - Goalkeeping.GUARD_MIN_X),
					clampf(ai.global_position.y, -PitchGeometry.GOAL_HW, PitchGeometry.GOAL_HW))
		ai.global_position += (out - ai.global_position).limit_length(step)


## Push any player overlapping the taker out to a clear gap, so a teammate (or the
## fouler) standing on the set-piece spot doesn't fight the taker's collision body.
func _separate_from_taker(taker: AIPlayer) -> void:
	var min_d := AIPlayer.PLAYER_RADIUS * 2.4
	for t in _team_a + _team_b:
		var ai := t as AIPlayer
		if ai == taker or ai.is_down():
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
	_ball.pick_up(taker, true)
	# Re-anchor the swept-score tracker on the placed ball so the restart can't read
	# as a goal-line crossing.
	_prev_ball_pos    = spot
	_prev_ball_height = 0.0


# ── Referee geometry helpers ────────────────────────────────────────────────--
# Thin delegators to the node-free rules in systems/match/referee.gd (Referee), kept
# so the many in-scene call sites read unchanged while the logic lives in one reusable
# place. The squares/45/penalty geometry and the scoring are there.

func _other_team(team: int) -> int:
	return Referee.other_team(team)


## Goal x-coordinate the given team attacks.
func _attack_goal_x(team: int) -> float:
	return Referee.attack_goal_x(team)


## Goal x-coordinate the given team defends.
func _defend_goal_x(team: int) -> float:
	return Referee.defend_goal_x(team)


## True if a shot from a set piece found a team-mate of the taker already in the small square
## (a square ball, which disallows a goal). In open play anyone may be there.
func _square_ball(attacking_team: int) -> bool:
	if not _ball.from_set_piece:
		return false
	var s: float    = signf(_attack_goal_x(attacking_team))
	var roster: Array = _team_a if attacking_team == 0 else _team_b
	for t in roster:
		if t != _ball.shooter and Referee.in_small_square((t as AIPlayer).global_position, s):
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
		if ai.is_down():
			continue
		var d := ai.global_position.distance_to(spot)
		if d < best_dist:
			best_dist = d
			best      = ai
	return best


## Everybody on the pitch.
func _all_players() -> Array:
	return _team_a + _team_b


## The same with those who have gone off, each in the same place all match.
func _all_thirty() -> Array:
	return _everyone[0] + _everyone[1]


# ── Live HUD indicators (possession) ─────────────────────────────────--

func _update_hud_indicators() -> void:
	var carrier := _current_carrier()
	_hud.set_possession(carrier.team if carrier else -1)
	for i in _slots.size():
		var player := (_slots[i] as PlayerInput).controlled as AIPlayer
		_hud.set_style(i, player.style if player != null else PlayerStyle.Kind.NONE)
	_show_targets()


## How the people who play as one player are doing with what the manager asked of them.
func _show_targets() -> void:
	for i in _slots.size():
		var seat := _slots[i] as PlayerInput
		if seat.target == MatchTargets.Kind.NONE or seat.controlled == null:
			continue
		var done := _target_done(seat)
		_hud.set_target(i, "%s: %s" % [MatchTargets.text(seat.target, seat.target_amount),
				MatchTargets.progress(seat.target, seat.target_amount, done)],
				MatchTargets.is_won(seat.target, seat.target_amount, done))


func _target_done(seat: PlayerInput) -> int:
	return MatchTargets.done(seat.target, (seat.controlled as AIPlayer).stats)


# ── Slow-motion goal replay ──────────────────────────────────────────────────────

## Show the goal again, slowly and from close up.
func _start_replay(kickout_team: int) -> void:
	_pending_kickout_team = kickout_team
	if not _goal_replay.is_worth_showing():
		_award_kickout(kickout_team)   # straight to the kickout
		return
	_cancel_tackles()
	_close_foul()
	_play_state = Play.REPLAY
	_goal_replay.begin()
	_show_replay(true)


func _tick_replay(delta: float) -> void:
	if not _goal_replay.tick(delta):
		_finish_replay()


## Cut to the view of a replay, or back from it.
func _show_replay(on: bool) -> void:
	_goals.pace = GoalReplay.SLOW if on else 1.0
	_hud.set_replay(on, _break_prompt("skip"))
	_camera.cut()


func _finish_replay() -> void:
	_stop_celebrating()   # a test can come here early
	_goal_replay.finish()
	_show_replay(false)
	_award_kickout(_pending_kickout_team)


# ── Result ───────────────────────────────────────────────────────────────────────

## The played match result in MatchEngine's canonical shape (see
## MatchEngine._empty_result): goals and points per team, reported separately so the
## UI can show "1-12" lines. A simulated fixture returns the same shape, so leagues,
## stats and (later) multiplayer never care which path ran.
func _build_result() -> Dictionary:
	return MatchEnding.note({
		"home_score": {"goals": _home_goals, "points": _home_points},
		"away_score": {"goals": _away_goals, "points": _away_points},
		"report": _report(),
	}, _half, _penalties)


## The report up to now.
func _report() -> MatchReport:
	return _recorder.up_to_date(_home_goals * 3 + _home_points, _away_goals * 3 + _away_points,
			_squads)


## "Kerry 1-12 : 0-14 Galway"
func _score_line() -> String:
	return "%s %d-%02d : %d-%02d %s" % [_home_club.club_name, _home_goals, _home_points,
			_away_goals, _away_points, _away_club.club_name]


# ── For other computers ───────────────────────────────────────────────────────

## All that is on show at the end of this step, for MatchBroadcast to send.
func snapshot() -> MatchSnapshot:
	var out := MatchSnapshot.new()
	out.is_replay  = _play_state == Play.REPLAY
	out.is_live    = _play_state == Play.LIVE and not _halftime_pause
	out.half       = _half
	out.clock      = _match_time
	out.ball_position = _ball.global_position
	out.ball_height   = _ball.height
	out.ball_velocity = _ball.velocity
	out.ball_climb    = _ball.vertical_speed
	out.ball_curl     = _ball.curl
	out.pace          = _shot_pace.pace
	out.ball_state    = _ball.ball_state
	out.ball_held     = _ball.replay_held if _ball.replay_frozen else _ball.ball_state == Ball.State.CARRIED
	out.is_shot       = _ball.shooter != null
	out.last_touch    = _ball.last_touch_team
	out.is_two        = _ball.is_two
	out.is_45         = _ball.is_45
	out.is_kickout    = _ball.kickout_team != -1
	out.is_high_ball  = _high_ball != null
	out.official_position = _official.global_position
	out.official_pose     = _official.pack()
	var players := _all_thirty()
	for i in players.size():
		var ai := players[i] as AIPlayer
		if ai.is_carrying:
			out.carrier = i
			out.ring_fill = ai.ring_fill
			out.carrier_dash = ai.stamina if ai.shows_dash else -1.0
		out.positions.append(ai.global_position)
		out.facings.append(ai.facing.angle())
		out.poses.append(ai.recorded_pose())
		out.marks.append(ai.marks())
	for s: Variant in _all_seats:   # a seat somebody has left keeps its place in the list
		out.seats.append(_seat_snapshot(s as PlayerInput, players) if s != null else MatchSnapshot.Seat.new())
	return out


func _seat_snapshot(slot: PlayerInput, players: Array) -> MatchSnapshot.Seat:
	var out := MatchSnapshot.Seat.new()
	if slot is FrameInput:
		out.used = (slot as FrameInput).frame.seq
	var ai := slot.controlled as AIPlayer
	if ai == null:
		return out
	out.player     = players.find(ai)
	out.stamina    = ai.stamina
	out.steps      = ai.steps_taken
	out.is_steered = ai.is_steered() and not _halftime_pause and not ai.is_following_play()
	out.is_following = ai.is_steered() and not _halftime_pause and ai.is_following_play()
	out.is_taker   = ai.is_set_piece_taker
	out.can_kick   = not ai.set_piece_locked
	out.position   = ai.global_position
	out.velocity   = ai.velocity
	out.facing     = ai.facing
	out.dash_time  = ai._dash_time
	out.dash_wait  = ai._dash_cd
	out.dash_speed = ai._dash_speed
	out.dash_dir   = ai._dash_dir
	out.solo_slow  = ai._solo_slow
	out.block_left = ai.block_left
	out.crosshair  = ai.crosshair
	if slot.player_id != 0 and slot.is_away:
		out.place = _place_wanted(ai)
		out.is_shot_at  = _is_shot_at(ai)
		out.has_to_save = ai.has_to_save() and _play_state == Play.LIVE
	var run := _run_picked_by(slot) if slot.is_away else []
	if not run.is_empty():
		out.runner = players.find(run[0])
		out.run_to = run[1]
	if slot.target != MatchTargets.Kind.NONE:
		out.target_done = _target_done(slot)
	return out
