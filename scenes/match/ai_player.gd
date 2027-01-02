class_name AIPlayer
extends CharacterBody2D
## AIPlayer — unified player node for both teams.
##
## team 0 = home (attacks +x toward x=+700).
## team 1 = away (attacks −x toward x=−700).
##
## States: Idle (hold team shape), MoveToBall (dribble), Chase (press the ball).
## When is_human_controlled: reads input instead of running the state machine.
## match_scene sets is_ball_chaser on exactly one AI per team each frame.

signal foul_committed(position: Vector2, team: int)
## Emitted when this player completes a pass (hand or kick) to a teammate — not a
## shot. The match scene uses it to hand control of the receiver to another human
## on the team (the turn-based give-and-go when two humans share a side).
signal passed(by: AIPlayer)
## Won the ball off `victim`, or knocked it loose.
signal tackled(by: AIPlayer, victim: AIPlayer)

enum State { IDLE, MOVE_TO_BALL, CHASE }

# Movement / carry.
const WALK_SPEED    := 143.0   # normal running speed (humans & AI carriers)
const CHASE_SPEED   := 182.0   # AI sprint when chasing a LOOSE ball (a race for it)
const PRESS_SPEED   := 129.0   # AI speed when pressing an opponent CARRIER. A
							   # little under WALK_SPEED, so a carrier running into space gets
							   # away. Rises to WALK_SPEED near goal (AIBrain.danger).
const ACCEL         := 14.0
const DECEL         := 10.0
const PICK_RADIUS   := 32.0
const PLAYER_RADIUS := 9.0
const MAX_STEPS     := 4.0     # steps allowed; starting to finish one more is the foul
const STEP_DISTANCE := 55.0   # px of carry per "step" — lower = counter fills faster

# Steps are only counted when properly running with the ball (see steps_covered).
const STEP_MIN_SPEED := WALK_SPEED * 0.6   # jogging, turning and the check of a solo are free
const STEP_GRACE     := 0.5                # seconds after getting the ball before they count

# One button plays the ball back to yourself: first a hop, then a solo, and so on in turn. A hop
# costs nothing. A solo (toe-to-hand) momentarily checks your stride, dropping you to a slow speed
# for a split second.
const AI_SOLO_STEPS      := 3.0   # an AI plays the ball to itself after this many steps
const SOLO_SLOW_DURATION := 0.20
const SOLO_SLOW_SPEED    := 72.0

# Pitch half-extents — single source of truth in PitchGeometry. Used so AI carriers
# steer away from the touchline instead of dribbling out of bounds.
const PITCH_HALF_LENGTH := PitchGeometry.HALF_LENGTH
const PITCH_HALF_WIDTH  := PitchGeometry.HALF_WIDTH

# Tackling — resolved in match_scene. These tune reach, recovery and the stun applied on
# each outcome. A person's reach and timing are in TackleRules.
# Engagement dwell — before an AI defender can tackle, it must first close
# to within TACKLE_ENGAGE_RADIUS of the carrier and *stay* there for
# TACKLE_ENGAGE_TIME. This stops "touch-and-steal". It gates only the AI's tackle (can_tackle) —
# charging down a kick is separate (see BlockRules).
#
# The charge radius is kept a touch *below* match_scene.TACKLE_REACH (the distance
# at which a tackle can actually be struck). Keep this invariant
# (TACKLE_ENGAGE_RADIUS < match_scene.TACKLE_REACH) if you retune either value.
const TACKLE_ENGAGE_RADIUS := 38.0   # px the defender must be within to build engagement
const TACKLE_ENGAGE_TIME   := 0.38   # seconds of close pressure needed before a tackle
const TACKLE_IMMUNITY  := 0.55   # enough time to turn or dash out of fresh pressure
const TACKLE_COOLDOWN  := 1.6    # seconds before a defender can tackle again
const TACKLE_CD_MISS   := 2.2    # longer cooldown after a mistimed (failed) tackle
const STUN_LOSE_BALL   := 1.0    # carrier stun after a clean steal
const STUN_KNOCK_LOOSE := 0.6    # carrier stun after the ball is knocked loose
const STUN_MISS        := 1.0    # tackler stun after a failed tackle
const LEAP_TIME        := 0.35   # going up for a high ball
const STUN_FOUL        := 0.8    # fouler stun, so they can't gain from the foul
const DOWN_TIME        := 1.7    # how long a fouled player is on the ground, getting up included
const KNOCK_DOWN_SPEED := 165.0  # how hard they go down …
const DOWN_DRAG        := 5.0    # … and how quickly they slide to a stop
const BODY_LAYER       := 1      # physics layer players are on, except while on the ground

# Team shape / spacing — keeps players in distinct lanes instead of clumping. The
# off-ball spacing nudge (SEP_RADIUS / SEP_PUSH_MAX) and the zonal block's slide toward
# the ball (SHIFT_X/Y_MAX) live in AIBrain (separation / tactical_position).

# Steering / avoidance — players arc around bodies in their path instead of
# jamming into them. A general lateral nudge handles off-ball movers and chasers;
# the carrier gets the richer context-steering below. Scaled by the team's
# `tactics.avoidance_strength` (0 = barge straight through).
const AVOID_RADIUS   := 32.0   # a body within this, ahead of our heading, is steered around
const AVOID_STRENGTH := 1.3    # base lateral weight (× tactics.avoidance_strength)
# Carrier context-steering (the candidate-lane fan, lookahead and lane width) now lives
# in AIBrain.carry_steer_dir — see systems/match/ai_brain.gd.

# Man-marking & off-the-ball movement (Group A). Backs/mids track their man when
# defending, which pulls them out of the goalmouth when a forward roams; forwards
# make runs / hold a supporting shape when attacking, giving the carrier a runner to
# find. The tunables for this — mark tightness, support push, pass lead, runner
# count, attacking width — now live on TacticsData and are read via _tactics().
# A full-power hand pass lands at about 147 px (see BallPhysics), so longer AI
# options must be kicked rather than falling well short of their target.
const HAND_PASS_RANGE := 145.0
const CALL_TIME       := 2.5     # seconds a call for the ball lasts
const LEFT_ALONE_TIME := 0.6     # …and without steering before a person's own player follows the play
const CALLED_FOR      := 400.0   # pass score that calling for it is worth
const OWN_PLAYER_BONUS := 150.0   # …and that being the person's own player is, so they stay involved
const _INSIDE := Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH) - Vector2(30.0, 30.0)
const GAVE_IT_TIME := 4.0        # seconds after a person's player passes in which …
const RETURN_AHEAD := 40.0       # … they get it back only this far ahead of the ball: a one-two
const BACK_PASS    := 60.0       # otherwise a call brings it back this far at most
const KEEPER_BACK_PASS := 260.0  # … and to a person's goalkeeper, who is always behind the play
const RECEIVE_RANGE := 200.0   # a team-mate this close to where a human's pass lands goes to meet it
# Off-the-ball runs — holding positions, whose turn it is to run and where to all live
# in TeamPlanner (attack_target).
# Sidestep — dashing while carrying beats a close defender: a lateral kink around
# them plus a brief window where their tackle can't land (DashRules.SHIELD).
const SIDESTEP_RANGE    := 42.0

# AI decision timing
const SHOOT_RANGE    := 200.0   # px from goal centre — comfortable goal range
const EASY_POINT_RANGE := 360.0 # a straightforward point; run on from here only with a clear goal lane
const DECISION_DELAY := 0.175   # seconds after pickup before pass/shoot decision

# Carrier decision-making — the AI backs itself to carry and commits to a run;
# it only looks for a pass when it is actually pressured (or grinding to a halt),
# and never fires two passes in quick succession. This is what gives a defender a
# carrier to chase down and tackle, instead of the ball being offloaded the
# instant you close in.
const PASS_COOLDOWN    := 0.8     # min seconds between AI passes (no ping-pong)
const POINT_RANGE      := 430.0   # will take a point from out to here (GAA long range)

# Goalkeeper — positioning, dives and saves are in Goalkeeping.
const KEEPER_CLAIM_DIST := 120.0   # rush out to gather a loose ball this close
const STUCK_WINDOW     := 0.6     # window over which carry progress is measured
const STUCK_DISTANCE   := 18.0    # less ground than this made in the window = stuck
const KICKOUT_SPREAD     := 0.35   # radians either side a long kickout is aimed
const KICKOUT_POWER_MIN  := 0.62   # long kickouts vary from this, which drops just past halfway …
const KICKOUT_POWER_MAX  := 0.84   # … to this

# Jockey / contain — a defender (without the ball) holds `jockey` to shadow the
# carrier at a controlled, slower speed, staying square to them to line up a clean
# tackle. Defending becomes positioning, not out-and-out pace.
const JOCKEY_SPEED := 116.0

# Human input timing
const TAP_THRESHOLD := 0.18  # seconds pass is held before it is a kick and not a hand pass
# The goal and tackle controls share a button on a controller, so it does nothing this soon after
# getting the ball: somebody still trying to win it must not kick it away.
const GOAL_WAIT     := 0.4

# Lining up a shot. While a person holds a shot button near enough to goal, they run on the way they
# were going, a little slower, and the stick slides their aim along the goal line.
const LINE_UP_RANGE := 650.0   # px from the end line, 50 m
const LINE_UP_SPEED := 0.75    # times their usual speed with the ball
const AIM_SPEED     := 170.0   # px/s along the goal line
const AIM_REACH     := PitchGeometry.GOAL_HW + 24.0   # … and this far from the middle of it
const AIM_WAIT      := 0.15    # seconds before the stick stops meaning the way they were running

# How far a shot can stray is in ShotRules, and what charging past the green adds in KickPower.
const AI_GOAL_POWER    := KickPower.RISKY_FROM   # an AI's goal attempt: all the green allows
# Power a human kick is given at the least, however short the hold. Read both when the kick
# is made and when it is previewed.
const HAND_PASS_POWER      := 1.0   # a tap has no hold to charge it; less to a near team-mate
const KICK_PASS_MIN_POWER  := 0.2
const POINT_MIN_POWER      := 0.4
const FIRST_TIME_POWER     := 0.85
const GOAL_MIN_POWER       := 0.3
const FISTED_POWER         := 0.5   # a hand pass at goal from close in
const FIST_RANGE       := 150.0  # within this, a hand pass at goal is a fisted finish
const FIRST_TIME_RANGE := 46.0   # strike a loose / incoming ball first-time within this

# Visual — only the selection-marker default colour lives here now. The 2.5D
# billboard rendering (sprite, facing chevron, stamina bar, tackle rings, aim arrow, step
# dots, stun) is in the child PlayerVisual node (see _render). This colour stays
# because marker_color defaults to it and match_scene reads AIPlayer.C_MARKER when a
# player reverts to AI control.
const C_MARKER := Color(1.0, 0.88, 0.1)   # yellow selection triangle

# Attribute scaling (Group: PlayerData). Each PlayerData attribute (0–100) maps to a
# multiplier centred on its midpoint via _attr_mult, where 50 → exactly 1.0 so a
# default/placeholder squad reproduces the pre-attribute feel. These spreads set how
# far the multiplier swings at the extremes (attribute 0 / 100). Kept deliberately
# modest so player quality is felt without making weak players unplayable.
const PACE_SPREAD          := 0.28   # ±28% running/chase/carry speed at the extremes
const PASS_ACCURACY_SPREAD  := 0.30  # better passers stray less when they overcharge
const SHOOT_ACCURACY_SPREAD := 0.5  # better shooters spray less; worse ones more
const TACKLE_SKILL_SPREAD  := 0.30   # widens/narrows tackle success odds (read in match_scene)
const STAMINA_SPREAD       := 0.50   # higher = the stamina bar refills faster

# ── Configuration (set by match_scene before add_child) ──────────────────────

## 0 = home (attacks +x).  1 = away (red, attacks −x).
var team: int = 1

## Wired by match_scene after instantiation.
var ball: Ball   = null
var teammates: Array = []  # all players on this team (including self)
var enemies:   Array = []  # all players on the opposing team
var opponent: AIPlayer = null   # who they line out against, or null while that player is off
## Off the pitch for a card: at the line for the sin bin, or gone for good.
var is_off := false
var is_off_for_good := false
## They have got hurt, and limp until somebody can come on for them.
var is_hurt := false
const SIN_BIN := PitchGeometry.HALF_WIDTH + 24.0   # px from the middle of the pitch to where they stand
const OUT_OF_SIGHT := 3000.0                       # … and to where those sent off are kept

## This team's behaviour profile (press, marking, runs, steering). Set by
## match_scene on spawn; every tactical decision reads from it instead of a baked
## constant, so a club's tactics can vary behaviour without touching this script.
## Falls back to baseline values when null (see _tactics).
var tactics: TacticsData = null

## How sharply this match's AI reacts. Set by match_scene on spawn, the same for both teams.
var difficulty := Difficulty.new()

## This player's persistent attributes (pace, shooting, tackling, stamina, …). Set by
## match_scene on spawn from the team's squad. Every attribute is 0–100 with 50 as the
## neutral midpoint: the attribute→behaviour mapping (see _attr_mult) is centred so a
## squad of all-50 players plays *identically* to the pre-attribute build. Quality only
## changes the match once a career supplies real, varied squads. null = treat as 50.
var data: PlayerData = null
## What they are known for among those playing, for the badge over them.
var style := PlayerStyle.Kind.NONE
## What they have done in this match so far (see MatchRecorder).
var stats: PlayerMatchStats = null

## What their attributes are multiplied by now, for tiredness, form and mood (see MatchSquad).
var ability := 1.0

## This match's deterministic seed (see MatchConfig.match_seed), mixed into this
## player's shot-spread RNG so a fixture is reproducible across peers while differing
## from match to match. 0 (Quick Play) leaves the original per-player seed unchanged.
var match_seed: int = 0

## Formation position to drift back to when idle/supporting.
var home_position := Vector2.ZERO
## What their place in the team asks of them, set by match_scene (see Formation).
var brief := PlayerBrief.new()

## Set by match_scene each frame — true for exactly one AI per team.
var is_ball_chaser      := false
## The second defender in a coordinated press. They hold a goalside escape lane
## rather than converging on the carrier, so pressure creates decisions not a swarm.
var is_press_support    := false
## The ball chaser goes straight in, because a person on their team holds `team_press` (see TeamPress).
var is_sent_to_press    := false
## They come to offer a hand pass to a person on their team who is shielding the ball.
var is_helping          := false
## Assigned centrally by MatchScene from TeamPlanner. The phase turns a formation
## into a starting shape: players can counter or recover together after a turnover.
var team_phase := TeamPlanner.Phase.SETTLED_DEFENCE
## Seconds since the ball last changed hands between the teams. Set with team_phase; it
## is the shared clock that staggers the forwards' runs.
var possession_age := 0.0
## The runs for the kickout or free being taken, or null. Set by match_scene for everyone.
var restart_runs: RestartRuns = null
var is_human_controlled := false
## In a Player Career: the person's own player, who is all they control. Team-mates pass to them,
## and they find their own place when left alone (see _follow_play). Set by match_scene.
var is_own_player := false
var _finds_own_way := false   # nobody steers them just now, so they follow the play
## >0 while they call for the ball.
var calling := 0.0
## A team-mate has the ball and could find them with it now, so a call would bring it.
var is_open := false
var _only_asking := false   # working out where to be, without acting on it (see place_to_be)
var _gave_it := 0.0       # >0 just after they passed it on
var _left_alone := 0.0   # seconds since the person last steered them
var is_selected         := false  # draw the selection marker
## Colour of this player's selection marker — set per human seat so two players on
## one team can be told apart. Defaults to the classic yellow for AI / unassigned.
var marker_color: Color = C_MARKER

## The input source driving this player when human-controlled — one per human
## seat, routed to a single device (see PlayerInput). null for AI players. Set by
## match_scene alongside is_human_controlled; all human input reads go through it
## instead of the global Input singleton, so each seat drives only its own player.
var input: PlayerInput = null

## Set by match_scene to hold a player still: the taker of a set piece (holding the
## ball on the spot until they kick) and everyone at half-time. Other
## players are left unfrozen during a set piece so they can move and make runs.
var frozen := false

## Set by match_scene during the slow-motion goal replay — the player suspends all
## of its own logic and is positioned frame-by-frame from the recorded buffer.
var replay := false

## Only shown here: the match is run at another computer, and GuestMatch puts them where they
## are there. They decide nothing and strike nothing.
var is_puppet := false
## For a puppet that a person here has in goal: has_to_save(), as the computer that runs the match sees it.
var told_to_save := false
## A puppet that is moved every step from what the person at this computer presses.
var is_steered_here := false

## Set by match_scene during the pre-set-piece countdown. While true the taker may
## aim but not yet kick; cleared when the countdown ends and play resumes.
var set_piece_locked := false

## Their place in the line-up, from 1 to 15. It stays with the place when a substitute comes on.
var jersey := 0
## The number on their back.
var shirt := 0

## What they look like and wear, for PlayerVisual only. Set on spawn.
var look := LookData.new()
var kit := KitData.new()

## True for the goalkeeper (roster index 0). The keeper holds its goal line and
## makes saves instead of chasing upfield (see _run_keeper and the keeper save
## roll in match_scene). Set by match_scene before add_child so _ready sees it.
var is_keeper := false

## The opponent this player man-marks when defending (set by match_scene). Backs
## and midfielders mark; forwards and the keeper leave this null and hold a zone,
## so the attacking unit stays high to stretch the defence.
var mark_target: AIPlayer = null

## 0..1 stamina bar, spent by dashing (see DashRules).
var stamina := 1.0
## What the bar would hold if only people used it. Team-mates dash by themselves too, and somebody taken over
## shouldn't be short of a dash that the person never asked for. See refill_dash().
var _rested := 1.0
## The physics frame in which a person last asked for a dash they didn't have, for the bar to flash.
var dash_refused_at := -1000

## Set by match_scene on the player taking a free/45/sideline/kickout. While
## frozen, this player may still aim and pass/shoot (human) or be told to take
## the kick (AI) — but cannot run until play resumes.
var is_set_piece_taker := false:
	set(value):
		is_set_piece_taker = value
		if not value:
			crosshair = Vector2.INF
## Where a person taking a free or a kickout wants a kick pass to land (see PlacedKick), or Vector2.INF.
var crosshair := Vector2.INF
## The half this player has to be in (see HalfwayRule): 1 the other side's, -1 their own, 0 either.
var half_order := 0
## A person taking a set piece has pressed solo, to run on with the ball. match_scene says if they can.
var wants_to_go := false
## Taking a penalty in a shoot-out: every kick is for a goal, and there is no pass.
var goals_only := false
## Taking a penalty, when a stick moves a spot along the goal line and doesn't turn them. Set by match_scene.
var aims_at_goal := false
## A person in goal for a penalty in a shoot-out: they keep to the line and dive when told to,
## where any other keeper goes for a shot by themselves.
var keeps_line := false
## An AI in goal for a penalty: they wait on the line, and guess which way to go as it is struck.
var guards_penalty := false
## A person who dives for every shot themselves, as whoever plays as a goalkeeper does (see saves_by_hand).
var learns_saving := false

## Set by match_scene while a human holds the ball: the team-mate the kick preview says will
## gather the pass, or null.
var forecast_receiver: AIPlayer = null

# ── Runtime state ─────────────────────────────────────────────────────────────

var state   := State.IDLE
var facing  := Vector2.LEFT
var aim_dir := Vector2.LEFT   # updated in _update_aim when human-controlled

var is_carrying := false
var steps_taken := 0.0
var has_bounced := false   # the last play to themselves was a hop, so a solo is next
var _carry_timer := 0.0
var _weighed_long := false  # … and about kicking it in on top of the target man
var _weighed_two := false   # this AI carrier has made up their mind about going for two points
var _pressured_for := 0.0   # seconds this AI carrier has been under pressure
var _solo_slow  := 0.0   # >0 for the split-second stride check just after a solo

# Carrier decision state.
var _pass_cd      := 0.0           # >0 just after a pass (blocks rapid re-passing)
var _stuck_timer  := 0.0           # accumulates toward STUCK_WINDOW while carrying
var _stuck_anchor := Vector2.ZERO  # position at the last stuck check

# Human defender is holding the contain (jockey) button this frame.
var _jockeying := false

# A person with the ball is holding the same button to shield it (see ShieldRules), and for how long they have.
var _shielding := false
var _shield_time := 0.0

# Tackle / stun timers — counted down each frame.
var _stun_timer      := 0.0  # >0 while stunned (can't move, act, pick up or tackle)
var _tackle_cd       := 0.0  # >0 while this player can't start another tackle
var _tackle_immunity := 0.0  # >0 while this carrier can't be tackled
var _engage_time     := 0.0  # seconds spent within engage radius of the enemy carrier
var _ring_degrees    := 0.0  # where it is judged from, settled once it is full
var _tackle_ring     := 0.0  # how far this defender's ring on the enemy carrier has got (TackleRules.advance)
var _lunge_time      := 0.0  # >0 while lunging into a tackle
var _lunge_target: AIPlayer = null
var _down_time       := 0.0  # >0 while on the ground after being fouled, or diving for a shot
var _down_total      := DOWN_TIME   # what _down_time started at
var _diving          := false       # down because of a dive
var _dives_high      := false       # … for a ball well off the ground
var _dive_side       := 1           # … to their left (1) or right (-1)
var _shot_seen       := 0.0  # keeper: seconds the current shot on target has been in flight
var _penalty_guess   := 0.0  # keeper: the side they go for a penalty, or 0 to wait and see

## Which way this player went down: true onto their face, false onto their back.
var fell_forward := true

## Where match_scene has told this player to go, whoever controls them: the taker of a free,
## jogging to the ball. Vector2.INF for nowhere.
var ordered_to := Vector2.INF

## Where a high ball in the air will land, or Vector2.INF. Set by match_scene.
var high_ball_spot := Vector2.INF
## Whether they go up for it although an opponent is nearer (HighBall.goes_up).
var goes_up := false
## True while a person's player runs onto a high ball by themselves, until the person steers.
var running_onto_ball := false
var _steer_at_switch := Vector2.ZERO   # what the person was holding when they got this player

## A person could catch the high ball cleanly by pressing now. Set by match_scene.
var catch_on := false
## Seconds until the perfect moment for them to go for the high ball, below 0 once it has gone, for the
## ring PlayerVisual draws. It stays as it was when they press. INF = no ring.
var catch_left := INF
var leap_left := 0.0        # >0 while in the air for a high ball
var is_leap_punch := false  # … with a fist rather than two hands
## Seconds their arms stay up to block a kick, and 0 when they aren't blocking (see BlockRules).
var block_time := 0.0
## Seconds until the kick they are placed to block, for the ring PlayerVisual draws on a person's
## player. INF = no ring. Set by match_scene.
var block_left := INF
var _fumble_time := 0.0     # >0 after a failed go at a high ball: can't gather it

## Seconds until this AI's tackle on a person lands; 0 when it isn't making one. Set by
## match_scene, and shown as a warning.
var tackle_windup := 0.0

## The ring to draw on this carrier, and how full it is (0..1). Set by match_scene.
var ring_phase := TackleRules.Phase.NONE
var ring_fill := 0.0
## An AI on the ball with a person's tackle on: too late to dash or pass. Set by match_scene.
var is_caught := false
## Their stamina is drawn, for a person to see whether they can dash out of a tackle. Set by match_scene.
var shows_dash := false

# Wind-up for human pass / shoot
var _pass_held_t  := 0.0
var _shoot_held_t := 0.0

var _pass_held    := false   # pass was pressed with the ball, and is still down
var _shot: StringName = &""  # the action being held to charge a shot, empty for none
var _lined_up_at  := 0.0     # _shoot_held_t when they started to line up
var _run_line     := Vector2.INF   # the way they run while lining up a shot, INF when they aren't
var _aim_y        := 0.0     # where on the goal line a stick aims that shot
var _had_ball_t   := 0.0     # seconds a person has had the ball (see GOAL_WAIT)

# The kick an AI carrier is charging: its kind (see KickForecast), empty for none, who a pass
# is for, the power it is charging to and the seconds spent on it so far.
var _ai_kick: StringName = &""
var _in_close := false            # they have weighed that up since getting the ball
var _ai_shoots_through := false   # going low whoever is in the way (AIBrain.shoots_through)
var _ai_kick_target: AIPlayer = null
var _ai_kick_power := 0.0
var _ai_kick_t     := 0.0
var _bold          := -1.0    # this run's roll for goes_for_goal(), below 0 until it is needed
var _snatched := 1.0          # times the power of a shot got away early (see snatch_shot)
var _ai_is_through := false   # they began it with only the keeper to beat (see _go_through)

# Dash timers — counted down each frame.
var _dash_time := 0.0   # >0 while the dash burst is active
var _dash_cd   := 0.0   # >0 for DashRules.GAP after a dash starts: an AI waits that long for another
var _dash_speed := 0.0  # speed of the current dash
var _broke_tackle := false      # …or got clear of a tackle with a dash, as an AI
var _dash_dir  := Vector2.RIGHT   # locked direction for the current dash

## The run they are on with a team-mate: a one-two, or one they were sent on.
var link := LinkPlay.new()
var _call_wait := 0.0       # seconds until this AI's team may call for another run
var _shows_run := false     # for a puppet, what run_is_shown() is at the host's

# Team-derived values — computed in _ready.
var _goal_centre: Vector2
var _attack_dir:  Vector2

# Per-player shot RNG, seeded from team+jersey so shot spread is deterministic and
# reproducible rather than using global randf() (see CLAUDE.md determinism rules).
var _shot_rng := RandomNumberGenerator.new()

## The child node that renders this player (billboard, indicators, status rings). The
## player node itself no longer draws — it asks this to refresh via redraw().
var _render: PlayerVisual = null


func _ready() -> void:
	# Top-down movement. The default (grounded) mode treats bodies below as floor and
	# above as ceiling, so contact played out differently depending on its direction.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	attack_end(1.0 if team == 0 else -1.0)
	# Mix the match seed in so shot spread differs match-to-match yet reproduces for a
	# given seed; XOR with 0 (Quick Play) keeps the original per-player sequence.
	_shot_rng.seed = hash(Vector2i(team, jersey)) ^ match_seed

	# The billboard renderer is a child node (presentation split out of this script).
	_render = PlayerVisual.new()
	_render._p = self
	add_child(_render)


## Play towards the goal at one end of the pitch (1 or -1), as each team does for the whole match
## until a shoot-out.
func attack_end(end: float) -> void:
	_goal_centre = Vector2(PITCH_HALF_LENGTH * end, 0.0)
	_attack_dir  = Vector2(end, 0.0)
	aim_dir      = _attack_dir
	facing       = _attack_dir


## Somebody else takes over this place in the team: a substitute, or a team-mate switching. The
## node, and whoever controls it, carries on as them.
func become(player: PlayerData, their_stats: PlayerMatchStats, number: int) -> void:
	data  = player
	stats = their_stats
	shirt = number
	look  = Appearance.look_of(player)
	refill_dash()
	_render.dress()


## Go off for a card, for ten minutes or `for_good`. match_scene takes them out of the teams.
func leave_pitch(for_good: bool) -> void:
	is_off = true
	is_off_for_good = for_good
	_drop_carry()
	reset_for_restart(global_position)
	is_ball_chaser = false
	is_set_piece_taker = false
	frozen = false
	collision_layer = 0
	collision_mask  = 0


func come_back() -> void:
	is_off = false
	is_off_for_good = false
	reset_for_restart(global_position)


## To the nearer sideline, and to stand there or be gone.
func _walk_off(delta: float) -> void:
	if absf(global_position.y) >= OUT_OF_SIGHT:
		return
	var spot := Vector2(clampf(global_position.x, -SIN_BIN, SIN_BIN), SIN_BIN * (1.0 if global_position.y >= 0.0 else -1.0))
	var gap := spot - global_position
	if gap.length() > 4.0:
		velocity = velocity.lerp(gap.normalized() * WALK_SPEED, minf(ACCEL * delta, 1.0)).limit_length(gap.length() / delta)
		facing = gap.normalized()
		global_position += velocity * delta
	else:
		velocity = Vector2.ZERO
		facing = Vector2(0.0, -signf(spot.y))
		if is_off_for_good:
			global_position.y = OUT_OF_SIGHT * signf(spot.y)
	redraw()


## Shared fallback profile so the node is runnable even if match_scene never wired
## one (isolated scene, tests). Construct lazily — every default plays as the old
## hand-tuned constants did.
static var _default_tactics: TacticsData = null

## The active tactics profile (the team's, or the shared baseline default).
func _tactics() -> TacticsData:
	if tactics != null:
		return tactics
	if _default_tactics == null:
		_default_tactics = TacticsData.new()
	return _default_tactics


# ── Attribute scaling ─────────────────────────────────────────────────────────--

## Map a 0–100 attribute to a multiplier centred on 1.0: value 50 → 1.0 (so a default
## squad is unchanged), 100 → 1 + spread, 0 → 1 − spread. A negative `spread` inverts
## the sense (used where a *higher* attribute should mean a *smaller* number, e.g.
## shot spread). The one place attributes turn into behaviour, so it is consistent.
func _attr_mult(value: float, spread: float) -> float:
	return 1.0 + (clampf(value, 0.0, 100.0) - 50.0) / 50.0 * spread


## Pace multiplier on running/chase/carry speed (1.0 for an average or null player).
func _pace_mult() -> float:
	return _attr_mult(data.pace * ability if data != null else 50.0, PACE_SPREAD) * (Discipline.LIMP if is_hurt else 1.0)


## The same for a dash, where a light build helps too.
func _dash_mult() -> float:
	return _pace_mult() * DashRules.build_speed(PlayerStyle.strength_of(look))


## Walking/off-ball running speed, scaled by pace.
func _run_speed() -> float:
	return WALK_SPEED * _pace_mult()


## Tackle-skill multiplier (>1 = better) for how long a person's clean
## chance lasts. AI tackles use Referee.tackle_contest() instead.
func tackle_skill() -> float:
	return _attr_mult((data.tackling + Trademarks.tackling(data)) * ability if data != null else 50.0, TACKLE_SKILL_SPREAD)


func _physics_process(delta: float) -> void:
	if replay:
		# Goal replay — match_scene drives our position/facing from the recorded
		# buffer; we do nothing but redraw at whatever pose we've been placed in.
		redraw()
		return
	if is_puppet:
		return
	if is_off:
		_walk_off(delta)
		return
	_update_stamina(delta)
	if frozen:
		# Set-piece — stand still (a carried ball follows us in place). The taker
		# may still aim and kick; everyone else just holds position. During the
		# pre-kick countdown (set_piece_locked) the taker can aim but not yet kick.
		# No move_and_slide(): even standing still it lets a body on the spot shove them off it.
		velocity = Vector2.ZERO
		if is_set_piece_taker and is_human_controlled:
			_aim_in_place(delta)
			_update_aim()
			if not set_piece_locked:
				_process_human_actions(delta)
		redraw()
		return
	_tackle_immunity = maxf(0.0, _tackle_immunity - delta)
	if _tackle_immunity <= 0.0:
		_broke_tackle = false
	_tackle_cd       = maxf(0.0, _tackle_cd - delta)
	_stun_timer      = maxf(0.0, _stun_timer - delta)
	_dash_cd         = maxf(0.0, _dash_cd - delta)
	_dash_time       = maxf(0.0, _dash_time - delta)
	_pass_cd         = maxf(0.0, _pass_cd - delta)
	_solo_slow       = maxf(0.0, _solo_slow - delta)
	leap_left        = maxf(0.0, leap_left - delta)
	_fumble_time     = maxf(0.0, _fumble_time - delta)
	_call_wait       = maxf(0.0, _call_wait - delta)
	_tick_link(delta)

	# Lunging into a tackle — committed until match_scene lands it.
	if _lunge_time > 0.0:
		_lunge_time -= delta
		var gap := _lunge_target.global_position - global_position
		facing   = gap.normalized() if gap.length() > 0.01 else facing
		velocity = facing * TackleRules.LUNGE_SPEED if gap.length() > PLAYER_RADIUS * 2.2 else Vector2.ZERO
		_slide()
		redraw()
		return

	# Arms up in front of a kick. match_scene ends it early if the ball hits them.
	if block_time > 0.0:
		block_time -= delta
		velocity = velocity.lerp(Vector2.ZERO, DOWN_DRAG * delta)
		_slide()
		if block_time <= 0.0:
			end_block(false)
		redraw()
		return

	# On the ground after a foul.
	if _down_time > 0.0:
		_down_time -= delta
		velocity = velocity.lerp(Vector2.ZERO, (Goalkeeping.DIVE_DRAG if _diving else DOWN_DRAG) * delta)
		_slide()
		if _down_time <= 0.0:
			get_up()
		redraw()
		return

	# Stunned — frozen in place for a moment (after losing the ball or a missed
	# tackle). No movement, no actions; a carried ball would already be gone.
	if _stun_timer > 0.0:
		velocity = velocity.lerp(Vector2.ZERO, DECEL * delta)
		_slide()
		redraw()
		return

	if ordered_to.is_finite():
		_move_toward(ordered_to, CHASE_SPEED * _pace_mult(), delta)
		_slide()
		redraw()
		return

	if keeps_line and is_human_controlled:
		_keep_line()
	elif saves_by_hand():
		if not _dive_by_hand():
			_be_steered(delta)
	elif is_keeper and not is_carrying and _go_for_shot(delta):
		pass   # a keeper goes for a shot by themselves, even if a person has them
	elif is_human_controlled:
		_be_steered(delta)
	else:
		if is_keeper and not is_carrying:
			_run_keeper(delta)
		else:
			_update_state()
			_run_state(delta)
		if is_carrying:
			_process_carry(delta)
	_update_tackle_engagement(delta)
	_slide()
	redraw()


## True while a person moves this player and nothing else does, or could if they pressed something
## (is_following_play()), so that their own computer can work out where they are going without waiting to be told.
func is_steered() -> bool:
	return is_human_controlled and not frozen and not replay and not keeps_line and not is_down() and _stun_timer <= 0.0 \
			and block_time <= 0.0 and _lunge_time <= 0.0 and not ordered_to.is_finite() and not running_onto_ball \
			and (not is_keeper or saves_by_hand())


## True while a person's own player does as the team needs, as they let go of the stick a while ago.
func is_following_play() -> bool:
	return is_own_player and _finds_own_way


func _be_steered(delta: float) -> void:
	_update_aim()
	if not _follow_play(delta):
		_process_human_movement(delta)
	_process_human_actions(delta)
	if is_carrying:
		_process_carry(delta)


## For a puppet that is steered from this computer: move on by `delta` as _physics_process()
## will at the other end.
func foretell(delta: float) -> void:
	_solo_slow = maxf(0.0, _solo_slow - delta)
	_dash_time = maxf(0.0, _dash_time - delta)
	_update_stamina(delta)
	_update_aim()
	_process_human_movement(delta)
	_slide()


## For a puppet steered from this computer: follow the person's kick, for the preview and the power
## bar. It is struck at the other end.
func follow_kick(delta: float) -> void:
	_process_pass(delta)
	_process_shoot(delta)


## Build up "engagement" while shadowing the enemy carrier: the timer climbs only
## while within TACKLE_ENGAGE_RADIUS of them and resets the moment they break away
## (or we win the ball). An AI can only start a tackle once it has reached
## TACKLE_ENGAGE_TIME (see can_tackle). The ring for tackles involving a person fills here too.
func _update_tackle_engagement(delta: float) -> void:
	if is_carrying:
		_engage_time = 0.0
		_tackle_ring  = 0.0
		return
	var carrier := _current_enemy_carrier()
	if carrier != null and not carrier.is_shielded() and _tackle_cd <= 0.0:
		var distance := global_position.distance_to(carrier.global_position)
		var is_behind := TackleRules.is_from_behind(tackle_degrees(carrier))   # who can't see the leg go back
		var rate := (1.0 if is_behind else carrier.tackle_rate()) * Referee.tackle_speed(data, carrier.data, ability, carrier.ability)
		if _tackle_ring <= 1.0:
			_ring_degrees = tackle_degrees(carrier)
		if _tackle_ring <= 1.0 and carrier.holds_off(self):   # white is a promise, so it stays
			_tackle_ring = 0.0
		elif is_human_controlled:
			_tackle_ring = TackleRules.advance(_tackle_ring, delta, distance, _ring_degrees, tackle_skill(), rate)
		else:
			_tackle_ring = TackleRules.advance_ai(_tackle_ring, delta, distance,
					tackle_degrees(carrier), difficulty.tackle_time, rate)
	else:
		_tackle_ring = 0.0
	if carrier != null \
			and global_position.distance_to(carrier.global_position) <= TACKLE_ENGAGE_RADIUS:
		_engage_time += delta * carrier.tackle_rate() \
				* AIBrain.swarm_rate(_tactics().double_up)
	else:
		_engage_time = 0.0


## Refill the stamina bar, which never stops but to shield the ball. Fitter players refill faster.
func _update_stamina(delta: float) -> void:
	var refill := _attr_mult(data.stamina * ability if data != null else 50.0, STAMINA_SPREAD) * Trademarks.refill(data)
	if is_shielding():
		stamina = maxf(0.0, stamina - ShieldRules.drain(PlayerStyle.strength_of(look)) * delta)
	else:
		stamina = DashRules.refill(stamina, delta, refill)
	_rested = stamina if is_human_controlled else DashRules.refill(_rested, delta, refill)


# ── Tackling outcomes ───────────────────────────────────────────────────────--
# Tackles are *initiated* and *resolved* by match_scene (a timed press for a
# person, a seeded roll for AI). These methods just apply the agreed outcome
# so both paths share one implementation.

## True if this AI defender may start a tackle right now: not carrying, not stunned,
## off cooldown, and having spent enough time pressing the carrier up close (see
## _update_tackle_engagement). The proximity dwell is what stops instant steals.
func can_tackle(victim: AIPlayer) -> bool:
	return not is_carrying and not is_down() and _stun_timer <= 0.0 and _tackle_cd <= 0.0 and block_time <= 0.0 \
			and (_tackle_ring >= 1.0 if victim.is_human_controlled else _engage_time >= TACKLE_ENGAGE_TIME)


## The tackle open to a person controlling this defender.
func tackle_chance() -> TackleRules.Chance:
	return TackleRules.chance(tackle_phase()) if is_ready_to_tackle() else TackleRules.Chance.NONE


## What this defender's ring on the carrier shows.
func tackle_phase() -> TackleRules.Phase:
	return TackleRules.phase(_tackle_ring, _ring_degrees, tackle_skill())


## Degrees this defender is off dead ahead of `carrier`.
func tackle_degrees(carrier: AIPlayer) -> float:
	return TackleRules.degrees_off(carrier.facing, global_position - carrier.global_position)


## True if a person controlling this player could tackle, were a chance on.
func is_ready_to_tackle() -> bool:
	return not is_carrying and not frozen and not is_down() and _stun_timer <= 0.0 \
			and _tackle_cd <= 0.0 and _lunge_time <= 0.0 and block_time <= 0.0


## True while this carrier can't be tackled: just after breaking a tackle with a dash or, for
## a person, just after winning the ball too. People need time to react, so an AI gets no
## protection for only winning it.
func is_shielded() -> bool:
	return _tackle_immunity > 0.0 and (is_human_controlled or _broke_tackle)


## True while they shield the ball. is_shielded() is something else: a moment when nobody can tackle them at all.
func is_shielding() -> bool:
	return _shielding and is_carrying


## Whether their back is between `tackler` and the ball, so that no tackle from there can land.
func holds_off(tackler: AIPlayer) -> bool:
	return is_shielding() and ShieldRules.covers(tackler.tackle_degrees(self))


## A tackle by `tackler` that was already coming has met the shield.
func hold_off(tackler: AIPlayer) -> void:
	stamina = maxf(0.0, stamina - ShieldRules.HOLD_OFF_COST)
	tackler.begin_tackle_cooldown(ShieldRules.HOLD_OFF_WAIT)


## Seconds they have been shielding the ball for, 0 when they aren't.
func shielded_for() -> float:
	return _shield_time if is_shielding() else 0.0


## An AI carrier's answer to a person's ring filling: drop what they were doing and dash clear, just
## as a person would. Returns false if they can't, for want of a full dash or because they are
## committed to a shot.
func break_tackle() -> bool:
	if not is_carrying or frozen or ordered_to.is_finite() or _stun_timer > 0.0 or _solo_slow > 0.0 \
			or _ai_kick == KickForecast.POINT or _ai_kick == KickForecast.GOAL \
			or _dash_time > 0.0 or _dash_cd > 0.0 or not DashRules.has_dash(stamina):
		return false
	_ai_kick = &""
	_start_dash(_carry_steer_dir())
	_apply_sidestep()
	_broke_tackle = true
	return true


## … or, with no dash to do it with, get the ball away to the best team-mate there is. False if there is nobody.
func pass_out_of_tackle() -> bool:
	if not is_carrying or frozen or ordered_to.is_finite() or _stun_timer > 0.0 or _solo_slow > 0.0 \
			or _ai_kick == KickForecast.POINT or _ai_kick == KickForecast.GOAL or _pass_cd > 0.0 or _carry_timer < AIBrain.settle_time(INF, difficulty.settle):
		return false
	var target := _best_pass_target()
	if target == null or global_position.distance_to(_pass_spot(target)) > HAND_PASS_RANGE:
		target = _hurried_pass_target()
	if target == null or global_position.distance_to(_pass_spot(target)) > HAND_PASS_RANGE:
		return false   # a kick takes too long
	_ai_kick = &""
	_begin_ai_pass(target)
	return true


## … or, in the middle of a shot, get it away sooner, with a little less on it. False if it isn't ready.
func snatch_shot() -> bool:
	if (_ai_kick != KickForecast.POINT and _ai_kick != KickForecast.GOAL) or is_set_piece_taker \
			or _ai_kick_t < KickPower.charge_time(_ai_kick_power) * AIBrain.SNATCHED:
		return false
	_ai_kick_t = KickPower.charge_time(_ai_kick_power)
	_snatched = AIBrain.SNATCHED
	return true


## Commit to a tackle on `victim`: dart at them until match_scene lands it.
func lunge_at(victim: AIPlayer) -> void:
	_lunge_target = victim
	_lunge_time   = TackleRules.LUNGE_TIME


func end_lunge() -> void:
	_lunge_target = null
	_lunge_time   = 0.0


## True if this player is free, and in the right place, to block a kick that `kicker` is charging.
func can_block(kicker: AIPlayer) -> bool:
	return is_ready_to_tackle() and not is_keeper and kicker.team != team and kicker.is_charging_kick() \
			and BlockRules.is_placed(kicker.global_position, kicker.kick_direction(), global_position)


## Throw up the arms in front of a kick from `spot`.
func go_for_block(spot: Vector2) -> void:
	facing     = global_position.direction_to(spot)
	velocity   = facing * BlockRules.LUNGE
	block_time = BlockRules.ACTIVE
	_dash_time = 0.0
	_jockeying = false


## The arms come down: they stopped the ball, or are off balance for a moment.
func end_block(stopped_it: bool) -> void:
	block_time = 0.0
	if not stopped_it:
		apply_stun(BlockRules.RECOVERY)
		begin_tackle_cooldown(BlockRules.COOLDOWN)


## The way a kick being charged will go, as far as anybody can see.
func kick_direction() -> Vector2:
	if is_human_controlled:
		return aim_dir
	if _ai_kick == KickForecast.KICK_PASS and _ai_kick_target != null:
		return global_position.direction_to(_ai_kick_target.global_position)
	return global_position.direction_to(_goal_centre)


## Seconds until the kick being charged is struck. A person lets go when they like, so for them it is
## what an opponent would guess.
func time_to_kick() -> float:
	if _ai_kick != &"":
		return KickPower.charge_time(_ai_kick_power) - _ai_kick_t
	return KickPower.charge_time(BlockRules.AI_GUESS) - (_shoot_held_t if _shot != &"" else _pass_held_t)


## Start the count for a tackle chance afresh. Called when a person takes this player over,
## so they see the whole chance and not the tail of one the AI had earned.
func reset_tackle_chance() -> void:
	_tackle_ring = 0.0


## True when a defender meets the carrier from the front or side. A tackle from
## behind (relative to the carrier's facing) is illegal — a foul.
func is_legal_tackle_angle(victim: AIPlayer) -> bool:
	return not TackleRules.is_from_behind(tackle_degrees(victim))


## Stun this player in place for `t` seconds (clears any carry/wind-up).
func apply_stun(t: float) -> void:
	_stun_timer = maxf(_stun_timer, t)
	_pass_held   = false
	_end_shot()
	_ai_kick     = &""


func begin_tackle_cooldown(t: float) -> void:
	_tackle_cd = t


## Called when a player comes under human control. Dashes they made by themselves are forgotten, and there is always
## one in the bar, because it is a person's reliable way out of pressure after a win or a pass.
func refill_dash() -> void:
	stamina    = maxf(_rested, DashRules.COST)
	_dash_cd   = 0.0
	_dash_time = 0.0


## Outcome: clean steal. The victim loses the ball and is stunned; this defender
## takes possession.
func steal_from(victim: AIPlayer) -> void:
	tackled.emit(self, victim)
	victim._drop_carry()
	victim.apply_stun(STUN_LOSE_BALL)
	pick_up_ball()
	begin_tackle_cooldown(TACKLE_COOLDOWN)


## Outcome: knocked loose. The victim loses the ball (stunned briefly) and the
## ball skids away in `dir`. This defender is off balance for a moment too, so it is a race.
func knock_loose(victim: AIPlayer, dir: Vector2) -> void:
	tackled.emit(self, victim)
	victim._drop_carry()
	victim.apply_stun(STUN_KNOCK_LOOSE)
	if ball:
		ball.carrier    = null
		ball.ball_state = Ball.State.FREE
		ball.velocity   = dir * TackleRules.SPILL_SPEED
		ball.height     = 0.0
		ball.vertical_speed = 0.0
		ball.skid_time  = TackleRules.SKID_TIME
	apply_stun(TackleRules.OFF_BALANCE_TIME)
	begin_tackle_cooldown(TACKLE_COOLDOWN)


## Outcome: a foul that puts the carrier on the ground. The ball spills ahead of them.
func knock_down(victim: AIPlayer, ball_speed: float) -> void:
	var push := victim.global_position - global_position
	push = push.normalized() if push.length() > 0.01 else victim.facing
	victim._drop_carry()
	victim.fall(push)
	if ball:
		ball.carrier    = null
		ball.ball_state = Ball.State.FREE
		ball.velocity   = push * ball_speed
		ball.height     = 0.0
		ball.vertical_speed = 0.0
	_foul_recovery()


## Outcome: a foul the carrier stays on their feet through, still holding the ball.
func foul_ridden_by(victim: AIPlayer) -> void:
	victim._solo_slow = SOLO_SLOW_DURATION
	victim._tackle_immunity = maxf(victim._tackle_immunity, TACKLE_IMMUNITY)
	_foul_recovery()


func _foul_recovery() -> void:
	apply_stun(STUN_FOUL)
	begin_tackle_cooldown(TACKLE_COOLDOWN)
	_tackle_ring = 0.0


## Go to ground, pushed along `push`. Others can run over a player who is down, so the body
## can't block the free.
func fall(push: Vector2) -> void:
	fell_forward = facing.dot(push) >= 0.0
	facing       = push if fell_forward else -push
	velocity     = push * KNOCK_DOWN_SPEED
	_go_down(DOWN_TIME)


## Dive sideways for a shot at `dive_velocity`, still facing the play. `high` is for one well off the
## ground.
func dive(dive_velocity: Vector2, high := false) -> void:
	var way := dive_velocity.normalized()
	# Drawn going out to meet the ball a little: straight across the goal is straight away from the
	# camera, where a dive would hardly show.
	way = (way + _attack_dir * absf(way.y)).normalized()
	_dive_side   = 1 if way.cross(_attack_dir) > 0.0 or (way.y == 0.0 and _dive_side == 1) else -1
	facing       = way.orthogonal() * -_dive_side
	velocity     = dive_velocity
	_go_down(Goalkeeping.DIVE_DOWN)
	_diving      = true
	_dives_high  = high


## Keep hold of a ball saved in a dive: they lie on it for a moment, when nobody can touch them.
func smother() -> void:
	_down_time = Goalkeeping.HOLD_DOWN
	_down_total = maxf(_down_total, _down_time)
	velocity = Vector2.ZERO
	pick_up_ball()
	_tackle_immunity = Goalkeeping.HOLD_DOWN + TACKLE_IMMUNITY
	_broke_tackle    = true   # from people too


func _go_down(seconds: float) -> void:
	_diving      = false
	block_time   = 0.0
	_down_time   = seconds
	_down_total  = seconds
	_stun_timer  = 0.0
	_dash_time   = 0.0
	cancel_windup()
	collision_layer = 0
	collision_mask  = 0


func get_up() -> void:
	_down_time = 0.0
	_diving    = false
	collision_layer = BODY_LAYER
	collision_mask  = BODY_LAYER


func is_down() -> bool:
	return _down_time > 0.0


## True while on the ground because of a dive for a shot.
func is_diving() -> bool:
	return _diving


## Which of the dive animations shows it.
func dive_animation() -> StringName:
	if _dives_high:
		return &"dive_high_left" if _dive_side > 0 else &"dive_high_right"
	return &"dive_left" if _dive_side > 0 else &"dive_right"


## Seconds since going to ground.
func down_time_spent() -> float:
	return _down_total - _down_time


## Seconds left on the ground.
func down_time_left() -> float:
	return _down_time


## Outcome: missed tackle. This defender is stunned and put on a long cooldown.
func miss_tackle() -> void:
	apply_stun(STUN_MISS)
	begin_tackle_cooldown(TACKLE_CD_MISS)


## Outcome: a person pressed with no chance on. A stumble, shorter than an AI's miss.
func mistime_tackle() -> void:
	apply_stun(TackleRules.MISTIME_STUN)
	begin_tackle_cooldown(TackleRules.MISTIME_COOLDOWN)
	_tackle_ring = 0.0


## Drop possession without any award (used by the tackle outcomes above).
func _drop_carry() -> void:
	is_carrying  = false
	_carry_timer = 0.0
	steps_taken  = 0.0
	_pass_held   = false
	_end_shot()
	_ai_kick     = &""


# ── AI state selection ────────────────────────────────────────────────────────

func _update_state() -> void:
	# Carrier dribbles; the one designated chaser presses the ball; everyone
	# else holds their position in the team shape (see _tactical_position).
	# match_scene assigns exactly one chaser per team, so only one player ever
	# converges on the ball — the rest stay spread across the pitch.
	if is_carrying:
		state = State.MOVE_TO_BALL
	elif is_ball_chaser:
		state = State.CHASE
	else:
		state = State.IDLE


# ── AI state execution ────────────────────────────────────────────────────────

func _run_state(delta: float) -> void:
	var cut := _cut_out_spot()
	if cut.is_finite():
		_maybe_dash(cut - global_position)
		_move_toward(cut, CHASE_SPEED * _pace_mult(), delta)
		return
	match state:
		State.IDLE:
			_move_toward(_off_ball_target(), _run_speed(), delta)
		State.MOVE_TO_BALL:
			if is_carrying:
				_run_with_ball(delta)
			else:
				_maybe_ai_dash()
				_move_toward(_ball_recovery_target(), _chase_speed(), delta)
		State.CHASE:
			_maybe_ai_dash()
			_move_toward(_ball_recovery_target(), _chase_speed(), delta)


## Goalkeeper movement: gather a loose ball that comes close, otherwise close the angle.
func _run_keeper(delta: float) -> void:
	if ball.ball_state == Ball.State.FREE \
			and global_position.distance_to(ball.global_position) < KEEPER_CLAIM_DIST:
		_move_toward(ball.global_position, CHASE_SPEED, delta)
		return
	var spot := _guard_spot()
	_move_toward(spot, Goalkeeping.guard_speed(global_position.distance_to(spot)), delta)


## Where a keeper stands for the ball as it is now.
func _guard_spot() -> Vector2:
	if guards_penalty:   # on the line, as the rules say
		return Vector2(-_goal_centre.x + signf(_goal_centre.x) * Goalkeeping.GUARD_MIN_X, 0.0)
	return Goalkeeping.guard_spot(ball.global_position, -_goal_centre.x)


## Where this keeper can best meet the shot that is coming (see Goalkeeping.meeting_point).
func _meet_shot() -> Vector3:
	return Goalkeeping.meeting_point(global_position, ball.global_position, ball.velocity, ball.height,
			ball.vertical_speed, ball.drift(), -_goal_centre.x)


## True while a shot by the other team is on its way into the goal this keeper minds, or just past a post.
func is_shot_coming() -> bool:
	var shooter := ball.shooter as AIPlayer
	return shooter != null and (shooter.team != team or is_puppet) and ball.ball_state == Ball.State.FLYING \
			and Goalkeeping.is_on_target(ball.global_position, ball.velocity, ball.height,
					ball.vertical_speed, ball.drift(), -_goal_centre.x, true, Goalkeeping.DIVE_WIDE)


## True for a person's goalkeeper who never dives by themselves.
func saves_by_hand() -> bool:
	return is_keeper and is_human_controlled and input != null and (is_own_player or learns_saving)


## True while a person in goal can see where a shot is going, or is about to. Somebody at another computer
## sees everything late, and is heard late, so they are shown that much sooner.
func has_to_save() -> bool:
	if is_puppet:
		return told_to_save
	var shooter := ball.carrier as AIPlayer
	return saves_by_hand() and not is_down() and (is_shot_coming() or (shooter != null and shooter.team != team \
			and shooter.shows_side(shooter.difficulty.tackle_warning, input.lag + Trademarks.tell(data))))


## Dive the way a person is steering, once a shot is on its way. Holding the button first and then choosing
## a side works too, as it does for a penalty.
func _dive_by_hand() -> bool:
	if is_carrying or not input.pressed("tackle") or not is_shot_coming():
		return false
	var way := Goalkeeping.dive_by_hand(global_position, ball.global_position, input.move_vector())
	if way == Vector2.ZERO:
		return false
	var meeting := _meet_shot()
	dive(way, Goalkeeping.is_high(ball.height, ball.vertical_speed, maxf(meeting.z, 0.0)))
	return true


## Go for a shot that is on its way into this keeper's goal: react, run for its line, then
## dive. Returns false if there isn't one. match_scene decides whether they stop it.
func _go_for_shot(delta: float) -> bool:
	if not is_shot_coming():
		_shot_seen = 0.0
		return false
	if _shot_seen == 0.0 and guards_penalty:
		_penalty_guess = Goalkeeping.guess(_shot_rng)
	_shot_seen += delta
	if guards_penalty and _penalty_guess != 0.0:
		if _shot_seen >= Goalkeeping.GUESS_TIME:
			dive(Vector2(0.0, _penalty_guess * Goalkeeping.DIVE_SPEED))
		return true
	if _shot_seen < Goalkeeping.REACTION * difficulty.keeper_reaction:
		_move_dir(Vector2.ZERO, 0.0, delta)
		return true
	var meeting := _meet_shot()
	var dive_velocity := Goalkeeping.dive(global_position, meeting)
	if dive_velocity != Vector2.ZERO:
		dive(dive_velocity, Goalkeeping.is_high(ball.height, ball.vertical_speed, meeting.z))
	elif meeting.z > 0.0:
		_move_toward(Vector2(meeting.x, meeting.y), Goalkeeping.SPEED, delta)
	return true


## A person facing a penalty: edge along the line, or dive the way they are steering. Holding the
## button first and then choosing a side works too.
func _keep_line() -> void:
	var across := input.move_vector().y if input != null else 0.0
	if absf(across) > 0.3 and input.pressed("tackle"):
		dive(Vector2(0.0, signf(across) * Goalkeeping.DIVE_SPEED))
		return
	facing   = _attack_dir
	velocity = Vector2(0.0, across * Goalkeeping.LINE_SPEED)
	if absf(global_position.y) >= Goalkeeping.GUARD_MAX_Y and velocity.y * global_position.y > 0.0:
		velocity = Vector2.ZERO


## Draw the leg back for a shot, `seconds` into charging it. For a taker whose kick is timed by
## somebody else: call it every frame, then strike().
func wind_up(seconds: float) -> void:
	_ai_kick       = KickForecast.GOAL
	_ai_kick_power = AI_GOAL_POWER
	_ai_kick_t     = seconds


## Shoot for goal at `spot`.
func strike(spot: Vector2) -> void:
	_ai_kick     = &""
	is_carrying  = false
	_carry_timer = 0.0
	_shoot_ball(global_position.direction_to(spot), _ai_shot_power(true), true, 0.0)


## Pursuit speed: a full sprint for a loose ball (a 50/50 race), but only a gentle
## press when the ball is held by an opponent — otherwise the carrier can never
## make ground and gets reeled in every time.
func _chase_speed() -> float:
	if ball != null and ball.ball_state == Ball.State.CARRIED and ball.carrier != null:
		var c := ball.carrier as AIPlayer
		if c != null and c.team != team and is_sent_to_press:
			return TeamPress.SPEED * _pace_mult()
		if c != null and c.team != team:
			return lerpf(PRESS_SPEED, WALK_SPEED, AIBrain.danger(c.global_position,
					Vector2(-_goal_centre.x, 0.0))) * _pace_mult()
	return loose_ball_speed()


## Speed this player goes for a ball nobody holds: a human runs, the AI sprints, and the
## keeper waits for it to come.
func loose_ball_speed() -> float:
	if is_human_controlled:
		return _run_speed()
	return 0.0 if is_keeper else CHASE_SPEED * _pace_mult()


## Chase the place an airborne ball will come down, not its already-passed current
## position. A named receiver gets first claim on its own pass; everyone else still
## races fairly to the same projected landing point.
func _ball_recovery_target() -> Vector2:
	if ball != null and ball.ball_state == Ball.State.FLYING:
		var landing := ball.predicted_landing_point()
		if _is_beaten_to_pass(landing):
			return AIBrain.marking_position(landing, Vector2(-_goal_centre.x, 0.0),
					_tactics().contain_distance)
		return landing
	var carrier := _current_enemy_carrier()
	if carrier != null and is_sent_to_press:
		return TeamPress.meeting_point(global_position, carrier.global_position, carrier.velocity)
	if carrier != null:
		return AIBrain.press_target(carrier.global_position, Vector2(-_goal_centre.x, 0.0),
				ball.carried_for, _tactics().press_patience, _tactics().contain_distance)
	return ball.global_position if ball != null else global_position


## Where this player can get to an opponent's pass before it comes down, or Vector2.INF.
func _cut_out_spot() -> Vector2:
	if ball == null or not ball.is_flat_pass() or ball.last_touch_team == team or not can_pick_up():
		return Vector2.INF
	return PassCut.meeting_point(global_position, CHASE_SPEED * _pace_mult(), ball.global_position, ball.velocity,
			BallPhysics.time_of_flight(ball.height, ball.vertical_speed),
			PassCut.READ_TIME * difficulty.pass_reading - ball.air_time)


## True when the ball is on its way to an opponent who will get there first, and it isn't one to fight for in the air.
func _is_beaten_to_pass(landing: Vector2) -> bool:
	if high_ball_spot.is_finite() and goes_up:
		return false
	var receiver := ball.intended_receiver as AIPlayer
	return receiver != null and receiver.team != team \
			and receiver.global_position.distance_to(landing) < global_position.distance_to(landing)


## Carrier running speed — full pace normally, dropping to a crawl for the brief
## window right after a solo (see _solo_slow). Used by both human and AI carriers.
func _carry_speed() -> float:
	return (SOLO_SLOW_SPEED if _solo_slow > 0.0 else WALK_SPEED) * _pace_mult()


## Trigger an AI's dash burst toward `dir` if there is one in the bar (not mid-solo). Never for somebody a person has,
## even while they find their own way: those dashes are the person's. Deterministic — no RNG — so the sim stays reproducible.
## The burst itself is applied in _move_toward while _dash_time > 0.
func _maybe_dash(dir: Vector2) -> void:
	if _only_asking or is_human_controlled or _dash_cd > 0.0 or _dash_time > 0.0 or _solo_slow > 0.0:
		return
	if not DashRules.has_dash(stamina) or dir.length() < 0.01:
		return
	_start_dash(dir)


## Dash toward `dir`, for a block of the stamina bar.
func _start_dash(dir: Vector2) -> void:
	_dash_time  = DashRules.DURATION
	_dash_speed = DashRules.SPEED * _dash_mult()
	_dash_cd    = DashRules.GAP
	_dash_dir   = dir.normalized()
	stamina     = DashRules.spend(stamina)


## Off-ball dash decisions: explode onto a loose ball that's a short sprint away
## (winning the race), or lunge to close the last gap on an enemy carrier so a
## tackle can land despite the gentle press speed.
func _maybe_ai_dash() -> void:
	if ball == null:
		return
	if ball.ball_state == Ball.State.FREE or ball.ball_state == Ball.State.FLYING:
		var target := _ball_recovery_target()
		var d := global_position.distance_to(target)
		if d >= 50.0 and d <= 240.0 and not _is_beaten_to_pass(ball.predicted_landing_point()):
			_maybe_dash(target - global_position)
	elif ball.ball_state == Ball.State.CARRIED and ball.carrier != null:
		var c := ball.carrier as AIPlayer
		if c.team != team and (is_sent_to_press or ball.carried_for >= AIBrain.patience_at(
				c.global_position, Vector2(-_goal_centre.x, 0.0), _tactics().press_patience)):
			var d := global_position.distance_to(c.global_position)
			if d >= 21.0 and d <= 91.0:
				_maybe_dash(c.global_position - global_position)


func _run_with_ball(delta: float) -> void:
	_carry_timer += delta
	if _ai_kick != &"":
		if _ai_kick == KickForecast.KICK_PASS and is_caught:
			_move_dir(_carry_steer_dir(), _carry_speed(), delta)   # it waits
			return
		if _ai_kick == KickForecast.KICK_PASS and not _ai_kick_target.link.is_asked and _give_it_back(delta):
			_ai_kick = &""   # the return is better than the kick they had in mind
			return
		_charge_ai_kick(delta)
		return

	if is_caught:
		_move_dir(_carry_steer_dir(), _carry_speed(), delta)
		return

	if _give_it_back(delta):
		return

	var dist_goal := global_position.distance_to(_goal_centre)
	if _carry_timer >= DECISION_DELAY * difficulty.settle and _is_through():
		_go_through(delta)
		return

	if _carry_timer >= DECISION_DELAY * difficulty.settle and _pass_cd <= 0.0 and not is_keeper and _set_somebody_up():
		return

	# Settle on the ball briefly before deciding anything.
	if _carry_timer < AIBrain.settle_time(dist_goal, difficulty.settle):
		_in_close = false
		_move_dir(_carry_steer_dir(), _carry_speed(), delta)
		return

	var caller := _caller()
	if caller != null and _pass_cd <= 0.0 and dist_goal > SHOOT_RANGE:
		_begin_ai_pass(caller)
		return

	# In close — go for goal if the keeper can be beaten, get closer if there is room to, and otherwise take the
	# point, which clears the bar and can't be charged down.
	if dist_goal < SHOOT_RANGE:
		if not _in_close:
			_ai_shoots_through = AIBrain.shoots_through(_shot_rng.randf(), _tactics().goal_appetite)
		_in_close = true
		var choice := _finish()
		if choice != AIBrain.Choice.RUN_ON:
			_begin_ai_shot(choice == AIBrain.Choice.GOAL)
			return
	# A little further out, tap the point over unless the way to goal is open.
	if dist_goal < AIBrain.easy_point_range(_tactics()) and not _goal_lane_clear():
		_begin_ai_shot(false)
		return

	if LateGame.is_keeping(_tactics(), possession_age, dist_goal):
		_keep_ball(delta)
		return

	if _goes_for_two():
		_begin_ai_shot(false)
		return

	# A person's tackle can't be escaped once it is on, so they look to pass sooner.
	var is_person := _nearest_enemy_node() != null and _nearest_enemy_node().is_human_controlled
	var pressured := _nearest_enemy_distance() < AIBrain.pressure_range(dist_goal, POINT_RANGE,
			_tactics().press_trigger_distance) * (AIBrain.PERSON_WARY if is_person else 1.0)
	_pressured_for = _pressured_for + delta if pressured else 0.0
	var stuck := _carry_is_stuck(delta)

	if _play_long_to_runner() or _play_long_ball():
		return

	# Only offload when actually pressured (or grinding to a halt). Otherwise back
	# yourself to carry — this is what leaves a defender a carrier to engage.
	if (_pressured_for >= AIBrain.composure_at(dist_goal, _tactics().composure * (AIBrain.PERSON_COMPOSURE if is_person else 1.0)) or stuck) and _pass_cd <= 0.0:
		var target := _best_pass_target()
		if target and not AIBrain.should_wait_to_pass(global_position, _pass_spot(target), _enemy_positions(),
				_tactics().kick_bias, PassCut.EXPECTED_READ * difficulty.pass_reading) \
				and AIBrain.is_worth_passing(global_position, _pass_spot(target), _goal_centre, _nearest_enemy_distance(),
				AIBrain.IN_TROUBLE * AIBrain.PERSON_REACH if _faces_person() else AIBrain.IN_TROUBLE):
			_begin_ai_pass(target)
			return
		# No pass on, but in range — take the point on rather than running into the
		# tackle / grinding into traffic in front of goal.
		if dist_goal < AIBrain.hurried_point_range(_tactics()):
			_begin_ai_shot(false)
			return
		var hurried := _hurried_pass_target()
		if hurried != null:
			_begin_ai_pass(hurried)
			return

	if _ai_solo():
		return

	# Burst away from a close presser, bursting along the open lane (not blindly
	# downfield) so the dash carries the carrier around the defender, not into them.
	var steer := _carry_steer_dir()
	if (pressured and not _nearest_enemy_node().is_human_controlled) \
			or AIBrain.drives_on(_tactics(), possession_age, stamina, global_position, steer, _enemy_positions()):
		_maybe_dash(steer)   # against a person they keep one to break the tackle
	_move_dir(steer, _carry_speed(), delta)


## Pass to a team-mate it would put clean through. Returns true if there is one.
func _set_somebody_up() -> bool:
	if global_position.distance_to(_goal_centre) > AIBrain.THROUGH_RANGE + AIBrain.SET_UP_LONGEST:
		return false
	var opponents := _outfield_enemy_positions()
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_keeper or tm.is_down() or (tm.is_human_controlled and not tm.is_own_player):
			continue
		if AIBrain.sets_up(global_position, _pass_spot(tm), _goal_centre, opponents, PassCut.EXPECTED_READ * difficulty.pass_reading):
			_begin_ai_pass(tm)
			return true
	return false


## Nobody between them and the keeper.
func _is_through() -> bool:
	return AIBrain.is_through(global_position, _goal_centre, _outfield_enemy_positions())


## Clean through: run at goal, away from whoever is chasing, and go for it.
func _go_through(delta: float) -> void:
	_in_close = false
	_pressured_for = 0.0
	if _bold < 0.0:
		_bold = _shot_rng.randf()
	if not AIBrain.goes_for_goal(_bold, _tactics(), difficulty.ambition) \
			and global_position.distance_to(_goal_centre) < AIBrain.sure_point_from(_carry_speed()):
		_begin_ai_shot(false)
		return
	var way := AIBrain.way_through(global_position, _goal_centre)
	var strike_at := global_position + way * _carry_speed() * KickPower.charge_time(AI_GOAL_POWER)
	if _dash_time <= 0.0 and AIBrain.is_time_to_strike(strike_at, _goal_centre):
		var is_on := AIBrain.look_from(strike_at, _goal_centre) >= AIBrain.LAST_LOOK
		if is_on or _nearest_enemy_distance() < AIBrain.LAST_MOMENT \
				or global_position.distance_to(_goal_centre) < AIBrain.CLOSE_IN:
			_begin_ai_shot(is_on)
			_ai_is_through = true
			return
	if _ai_solo():
		return
	if _nearest_enemy_distance() < AIBrain.CHASED and global_position.distance_to(_goal_centre) > AIBrain.BEST_LOOK * 2.0:
		_maybe_dash(way)
	_move_dir(way, _carry_speed(), delta)


## Ahead near the end: take it slowly, and give the ball to somebody free when an opponent comes.
func _keep_ball(delta: float) -> void:
	if _nearest_enemy_distance() < _tactics().press_trigger_distance * LateGame.KEEP_WARY and _pass_cd <= 0.0:
		var best: AIPlayer = null
		var best_score := -INF
		var enemy_pos := _enemy_positions()
		for t in teammates:
			var tm := t as AIPlayer
			if tm == self or tm.is_keeper or (tm.is_human_controlled and not tm.is_own_player):
				continue
			var score := LateGame.keep_pass_score(_pass_spot(tm), global_position, _attack_dir, enemy_pos,
					PassCut.EXPECTED_READ * difficulty.pass_reading)
			if tm.is_own_player and tm.calling > 0.0 and score > -INF:
				score += CALLED_FOR
			if score > best_score:
				best_score = score
				best = tm
		if best == null:
			best = _hurried_pass_target()
		if best != null:
			_begin_ai_pass(best)
			return
	if not _ai_solo():
		_move_dir(_carry_steer_dir(), _carry_speed() * LateGame.KEEP_PACE, delta)


## Whether to have a go for two points from here. They make up their mind once in each run with the ball.
func _goes_for_two() -> bool:
	if _weighed_two or not ShotRules.is_two_on(global_position, _goal_centre, _nearest_enemy_distance()):
		return false
	_weighed_two = true
	return _shot_rng.randf() < ShotRules.two_chance(global_position, _goal_centre, _nearest_enemy_distance(),
			_shot_accuracy(), _tactics())


## Hop or solo if it is due, as a person would.
func _ai_solo() -> bool:
	if steps_taken <= AI_SOLO_STEPS:
		return false
	_hop_or_solo(0.5)
	return true


## Pass to `target`: a hand pass goes at once, a kick has to be charged first, as a person's
## does, which gives a defender their chance.
func _begin_ai_pass(target: AIPlayer) -> void:
	var dist := global_position.distance_to(_pass_spot(target))
	if dist <= HAND_PASS_RANGE:
		_ai_pass_to(target)
		run_on_after_pass(target)
		return
	_ai_kick_target = target
	_begin_ai_kick(KickForecast.KICK_PASS, BallPhysics.kick_pass_power_for_distance(dist))


func _begin_ai_shot(go_for_goal: bool) -> void:
	_begin_ai_kick(KickForecast.GOAL if go_for_goal else KickForecast.POINT, _ai_shot_power(go_for_goal))


func _begin_ai_kick(kind: StringName, power: float) -> void:
	_ai_kick       = kind
	_ai_kick_power = power
	_ai_kick_t     = 0.0
	_ai_is_through = false
	_snatched      = 1.0


## Run on while charging a kick, then make it, aimed afresh from where that leaves them.
func _charge_ai_kick(delta: float) -> void:
	_ai_kick_t += delta
	if _ai_kick_t < KickPower.charge_time(_ai_kick_power):
		_ai_solo()
		_move_dir(_way_to_strike(), _carry_speed(), delta)
		return
	var kind := _ai_kick
	_ai_kick = &""
	if kind == KickForecast.KICK_PASS:
		var target := _look_again(_ai_kick_target)
		if target == null:
			_pass_cd = AIBrain.LOOK_AGAIN
			return
		_ai_pass_to(target)
	else:
		_ai_shoot(kind == KickForecast.GOAL and _still_on())   # else tap it over


## Where somebody charging a kick runs meanwhile. They never stop for it: a shot for two goes across the front of the
## arc, on the foot they like, which keeps them outside it.
func _way_to_strike() -> Vector2:
	if _ai_kick == KickForecast.POINT and Referee.is_outside_arc(global_position, _goal_centre):
		return AIBrain.way_across(global_position, _goal_centre, Trademarks.foot(data))
	if _ai_is_through:
		return AIBrain.way_through(global_position, _goal_centre)
	return _carry_steer_dir()


## Whether a goal attempt is still worth it as they strike it.
func _still_on() -> bool:
	var spare := AIBrain.goal_chance(global_position, _goal_aim_point(), _enemy_keeper_spot())
	if _ai_is_through:
		return spare >= AIBrain.LAST_LOOK and _goal_lane_clear()
	return _finish() == AIBrain.Choice.GOAL


## Who a charged kick goes to in the end. Defenders move while it is charged, so if one can now cut it
## out this is somebody else who is free, or null to keep the ball, unless a tackler forces the kick. A
## team-mate on a run for the ball, or a person who called for it, still gets it.
func _look_again(planned: AIPlayer) -> AIPlayer:
	var enemy_pos := _enemy_positions()
	var spot := _pass_spot(planned)
	var read := PassCut.EXPECTED_READ * difficulty.pass_reading
	if planned.link.is_on() or planned.is_own_player \
			or (_is_target_man(planned) and global_position.distance_to(spot) > LongBall.SHORTEST) or AIBrain.is_lane_safe(global_position, spot, enemy_pos, read):
		return planned
	var other := _best_pass_target()
	if other != null and AIBrain.can_change_to(global_position, _pass_spot(other), spot, _attack_dir, enemy_pos, read):
		return other
	return null if _nearest_enemy_distance() > AIBrain.LAST_RESORT_RANGE * difficulty.haste else planned


## Closest opponent distance — used to decide if the carrier is under pressure.
func _nearest_enemy_distance() -> float:
	return AIBrain.nearest_distance(global_position, _enemy_positions())


## Positions of every opponent — the perception the node-free AIBrain reads.
func _enemy_positions() -> Array:
	var out: Array = []
	for e in enemies:
		out.append((e as AIPlayer).global_position)
	return out


## True if the carrier has made almost no ground over the last STUCK_WINDOW — e.g.
## bottled up against the keeper/defenders near the posts. Resets each check.
func _carry_is_stuck(delta: float) -> bool:
	_stuck_timer += delta
	if _stuck_timer < STUCK_WINDOW:
		return false
	var moved := global_position.distance_to(_stuck_anchor)
	_stuck_anchor = global_position
	_stuck_timer  = 0.0
	return moved < STUCK_DISTANCE


## The opposing carrier, if any — used by the human jockey to face who they contain.
func _current_enemy_carrier() -> AIPlayer:
	for e in enemies:
		var a := e as AIPlayer
		if a.is_carrying:
			return a
	return null


## The carrier's context-steered heading — toward the goal mouth in range, else
## downfield and arced around defenders into open ground. The geometry lives in
## AIBrain (node-free, so the sim can drive a carrier the same way); this gathers the
## perception (our position + opponent positions) and delegates.
func _carry_steer_dir() -> Vector2:
	return AIBrain.carry_steer_dir(global_position, _goal_centre, _attack_dir,
			_enemy_positions(), _tactics().avoidance_strength)


# ── Team shape ───────────────────────────────────────────────────────────────

## Off-the-ball destination: man-mark when defending, push up to support when our
## team is attacking, otherwise hold the zonal block. This is what pulls defenders
## out of the goalmouth (they follow their man) and gives the carrier a runner.
func _off_ball_target() -> Vector2:
	return HalfwayRule.keep(_free_off_ball_target(), half_order, signf(_goal_centre.x))


func _free_off_ball_target() -> Vector2:
	if is_press_support:
		return _pressure_cover_target()
	if is_helping and ball.carrier != null:
		var carrier := ball.carrier as AIPlayer
		return ShieldRules.help_spot(carrier.global_position, carrier.facing, global_position, _enemy_positions())
	if link.is_on() and _is_team_attacking():
		return _link_target()
	if restart_runs != null and not is_keeper:
		if restart_runs.has_run(team, jersey):
			return _restart_run_target()
		if opponent != null and restart_runs.should_follow(team, brief.opponent):
			return AIBrain.marking_position(opponent.global_position,
					Vector2(-_goal_centre.x, 0.0), _tactics().mark_goalside) + _separation()
	if team_phase == TeamPlanner.Phase.RECOVERY and _is_defending():
		return _recovery_target()
	if _should_mark():
		return _marking_position()
	if _is_team_attacking() and not is_keeper and not is_carrying:
		return _attack_off_ball_target()
	return _tactical_position()


## The second defender shades goalside and slightly to the carrier's open side.
## This blocks the straight escape/through-ball while the primary chaser earns the
## tackle, producing a compact 2v1 without pulling the entire team into the ball.
func _pressure_cover_target() -> Vector2:
	var carrier := _current_enemy_carrier()
	if carrier == null:
		return _tactical_position()
	if carrier.shielded_for() > ShieldRules.SECOND_MAN_AFTER:
		return carrier.global_position + carrier.facing * ShieldRules.SECOND_MAN_AT   # there is no way through their back
	var own_goal := Vector2(-_goal_centre.x, 0.0)
	# Leaves room for the carrier to choose a line and spend their dash. This defender closes
	# the exit after that move; it should not be a second instant tackle.
	var side := signf(global_position.y - carrier.global_position.y)
	if side == 0.0:
		side = 1.0 if jersey % 2 == 0 else -1.0
	return AIBrain.cover_position(carrier.global_position, own_goal, side, _tactics().double_up)


## True while our side has the ball, including while one of our passes is in the air, so
## runs carry on through a pass instead of breaking off each time the ball is released.
func _is_team_attacking() -> bool:
	if _team_in_possession() == team:
		return true
	return ball != null and ball.ball_state == Ball.State.FLYING \
			and ball.intended_receiver != null \
			and (ball.intended_receiver as AIPlayer).team == team


## Which team currently holds the ball (carrier's team), or -1 if it's loose.
func _team_in_possession() -> int:
	if ball != null and ball.carrier != null:
		return (ball.carrier as AIPlayer).team
	return -1


## True when this player's team is defending — an opponent has the ball, or it is
## loose in our defensive half.
func _is_defending() -> bool:
	var poss := _team_in_possession()
	if poss == team:
		return false
	if poss != -1:
		return true
	var own_goal_x := -_goal_centre.x
	return ball != null and ball.global_position.x * own_goal_x > 0.0


## Backs and midfielders man-mark when defending; forwards and the keeper don't.
func _should_mark() -> bool:
	return mark_target != null and not is_keeper and _is_defending()


## Stand goalside of the marked man — between him and our goal — so he has to beat
## us to get a clean shot or receive in space.
func _marking_position() -> Vector2:
	return AIBrain.marking_position(mark_target.global_position, Vector2(-_goal_centre.x, 0.0),
			AIBrain.mark_gap(mark_target.global_position, ball.global_position,
			Vector2(-_goal_centre.x, 0.0),
			_tactics().mark_goalside, _tactics().mark_goalside_far)) + _separation()


## Where this player runs, or waits to run, during a kickout or free.
func _restart_run_target() -> Vector2:
	var target := restart_runs.target(jersey)
	if restart_runs.should_burst(jersey, global_position):
		_maybe_dash(target - global_position)
	return target + _separation()


## Off-the-ball destination when our team has the ball: forwards hold width outside the
## scoring area and take turns to make a run (see TeamPlanner.attack_target); everyone
## else keeps a supporting shape as a recycle outlet.
func _attack_off_ball_target() -> Vector2:
	if team_phase == TeamPlanner.Phase.COUNTER_ATTACK:
		return _counter_attack_target()
	if _is_attacker():
		var target := TeamPlanner.attack_target(ball.global_position, _goal_centre,
				_attack_dir, brief, possession_age, _tactics())
		if TeamPlanner.should_burst(brief, possession_age, _tactics().runner_count,
				global_position, target):
			_maybe_dash(target - global_position)
		return target + _separation()
	return _tactical_position(_tactics().attacking_width, brief.attack_home)


## A short coordinated wave after a turnover: three remain as rest-defence, the
## inside line stays high, and everyone else offers a line-breaking angle.
func _counter_attack_target() -> Vector2:
	return TeamPlanner.counter_target(global_position, ball.global_position,
			_goal_centre, _attack_dir, brief, _tactics().attacking_width) + _separation()


## The losing side initially recovers through the central corridor before returning
## to its normal marks. This is what gives a turnover a brief counterattack window.
func _recovery_target() -> Vector2:
	return TeamPlanner.recovery_target(home_position, ball.global_position,
			Vector2(-_goal_centre.x, 0.0)) + _separation()


## A player who plays high when their team attacks, and makes off-the-ball runs. (The others
## mark or hold the team's shape.)
func _is_attacker() -> bool:
	return brief.is_forward()


## The zonal slot, with the whole team sliding toward the ball as one block so each
## player keeps their formation lane instead of converging on the ball (this is what
## stops the "everyone in one pile" behaviour). `width` scales the lane's spread off
## centre — the attacking shape widens it (see _attack_off_ball_target); defaults to
## 1.0 so every other caller is unchanged.
func _tactical_position(width: float = 1.0, home: Vector2 = brief.defend_home) -> Vector2:
	return AIBrain.tactical_position(home, ball.global_position, width) + _separation()


func _separation() -> Vector2:
	return AIBrain.separation(global_position, _teammate_positions())


## Positions of every team-mate (including self, which separation skips by distance) —
## the perception the node-free AIBrain off-ball spacing reads.
func _teammate_positions() -> Array:
	var out: Array = []
	for t in teammates:
		out.append((t as AIPlayer).global_position)
	return out


# ── AI actions ────────────────────────────────────────────────────────────────

## Shoot at goal. `go_for_goal` true = drive for a goal (flat, powerful); false =
## a point attempt over the bar, with power scaled to the range. `into_corner` is a goal attempt meant exactly for it.
func _ai_shoot(go_for_goal: bool, into_corner := false) -> void:
	# A goal attempt is placed to the corner away from the keeper; a point is aimed
	# at the centre of the posts (height, not placement, clears the bar).
	var aim := _goal_aim_point() if go_for_goal else _goal_centre
	if go_for_goal and not is_set_piece_taker and not into_corner:
		aim = AIBrain.placed(aim, AIBrain.goal_chance(global_position, aim, _enemy_keeper_spot()), _shot_rng, difficulty.placing)
	var dir := (aim - global_position).normalized()
	is_carrying  = false
	_carry_timer = 0.0
	# A point keeps enough to clear the bar: what it loses is accuracy.
	var power := _ai_shot_power(go_for_goal)
	_shoot_ball(dir, power * _snatched if go_for_goal else power, go_for_goal, _bend(dir), power * _snatched)
	_snatched = 1.0


func _ai_shot_power(go_for_goal: bool) -> float:
	return AI_GOAL_POWER if go_for_goal else ShotRules.point_power(global_position, _goal_centre)


## Release a shot in `dir`, straying by its aim error and curled by `bend` (see ShotRules). Shared by AI
## and human shots and first-time strikes. `effort` is what it was charged to, if not its power.
func _shoot_ball(dir: Vector2, power: float, is_goal: bool, bend: float, effort := 1.0) -> void:
	ball.shooter         = self
	ball.last_touch_team = team
	var spread := _shot_spread(dir, power, bend, is_goal, effort)
	var aimed := dir.rotated(_shot_rng.randf_range(-spread, spread))
	ball.release_kick(aimed.normalized(), power, is_goal, bend)


## How much a shot along `dir` curls, for the way this player is running.
func _bend(dir: Vector2) -> float:
	return ShotRules.curl(velocity, dir) if _is_in_shooting_range() and dir.dot(_attack_dir) > 0.1 else 0.0


## The aim error in radians of a shot along `dir`.
func _shot_spread(dir: Vector2, power: float, bend: float, is_goal: bool, effort := 1.0) -> float:
	var error := ShotRules.error(_goal_centre - global_position, dir, _nearest_enemy_distance(), bend,
			Trademarks.foot(data), effort, is_set_piece_taker, Trademarks.far(data))
	return (error + KickPower.spread(power, _kicking(true))) * _shot_accuracy() * (ShotRules.LOW_SHOT if is_goal else 1.0)


## Multiplier on this player's aim error: a better shooter sprays less.
func _shot_accuracy() -> float:
	return _attr_mult(_kicking(true), -SHOOT_ACCURACY_SPREAD)


## How good they are now at a shot, or at a kick pass (0–100).
func _kicking(is_shot: bool) -> float:
	if data == null:
		return 50.0
	return Trademarks.kicking(data, is_shot) * ability


## The power at which the kick a person is charging starts to stray.
func green_ends() -> float:
	return KickPower.risky_from(_kicking(_shot != &"" and not _is_long_kick()))


## Near enough to the end line for a shot to be lined up, and not only launched.
func _is_in_shooting_range() -> bool:
	return absf(_goal_centre.x - global_position.x) < LINE_UP_RANGE


## Aim error (radians) for a kick pass: none unless it is charged past the green.
func _pass_spread(power: float) -> float:
	return KickPower.spread(power, _kicking(false)) * _attr_mult(_kicking(false), -PASS_ACCURACY_SPREAD)


## Release a kick pass in `dir`, straying by its aim error. Shared by AI and human passes.
func _kick_pass_ball(dir: Vector2, power: float, receiver: AIPlayer) -> void:
	var spread := _pass_spread(power)
	if spread > 0.0:
		dir = dir.rotated(_shot_rng.randf_range(-spread, spread))
	ball.release_kick_pass(dir, power, receiver)


## The opposing goalkeeper, if any — used to place goal shots away from them.
func _enemy_keeper() -> AIPlayer:
	for e in enemies:
		var a := e as AIPlayer
		if a.is_keeper:
			return a
	return null


## Aim point inside the goal for a goal attempt: a spot near the post on the side
## away from the keeper, so a well-placed shot beats their reach (see Goalkeeping).
func _goal_aim_point() -> Vector2:
	return AIBrain.goal_aim_point(global_position, _goal_centre, _enemy_keeper_spot())


func _enemy_keeper_spot() -> Vector2:
	var keeper := _enemy_keeper()
	return keeper.global_position if keeper != null else Vector2.INF


## What to do with a chance from here (see AIBrain.finish).
func _finish() -> AIBrain.Choice:
	if _tactics().wants_point:
		return AIBrain.Choice.POINT
	return AIBrain.finish(AIBrain.goal_chance(global_position, _goal_aim_point(), _enemy_keeper_spot()),
			global_position.distance_to(_goal_centre), _ai_shoots_through or _goal_lane_clear(), _nearest_enemy_distance(),
			_tactics().goal_appetite >= 1.0)


## True if the lane from here to the goal aim point is clear enough to drive a goal
## shot through — no outfield opponent sits across its first stretch. The keeper is
## ignored (they save what they can reach). A blocked lane → take the point.
func _goal_lane_clear() -> bool:
	return AIBrain.goal_lane_clear(global_position, _goal_aim_point(), _outfield_enemy_positions())


## Positions of every outfield opponent (keeper excluded) — perception for the shot-lane
## check, which ignores the keeper (they save what they can reach).
func _outfield_enemy_positions() -> Array:
	var out: Array = []
	for e in enemies:
		var a := e as AIPlayer
		if a.is_keeper:
			continue
		out.append(a.global_position)
	return out


func _ai_pass_to(target: AIPlayer) -> void:
	# Lead a forward making a run slightly toward goal, so the ball is played into
	# space ahead of them rather than to their feet (a through ball).
	var spot := _pass_spot(target)
	var dir := (spot - global_position).normalized()
	is_carrying  = false
	_carry_timer = 0.0
	_pass_cd     = PASS_COOLDOWN
	# Match launch power to the actual landing distance. The old AI always threw a
	# full-power hand pass, even when its selected target was far beyond its arc.
	var dist := global_position.distance_to(spot)
	if dist > HAND_PASS_RANGE or ball.on_ground:
		_kick_pass_ball(dir, BallPhysics.kick_pass_power_for_distance(dist), target)
	else:
		ball.release_hand_pass(dir, BallPhysics.hand_pass_power_for_distance(dist), target)


## The place an AI pass is actually aimed. Evaluate and launch to this same point,
## so a forward's run is not judged as open at their old position then passed into
## a defender at their led position.
func _pass_spot(target: AIPlayer) -> Vector2:
	if restart_runs != null and restart_runs.has_run(target.team, target.jersey):
		return restart_runs.meeting_point(target.jersey, target.global_position, target._run_speed())
	if target.link.kind == LinkPlay.Kind.CALLED:
		return LinkPlay.meeting_point(global_position, target.global_position, target.link.spot, target._run_speed())
	var spot := target.global_position
	if target.link.is_one_two_with(jersey):   # as they run, dash or no dash
		spot += target.velocity.limit_length(target._run_speed()) * BallPhysics.pass_time(global_position.distance_to(spot))
		return spot.clamp(-_INSIDE, _INSIDE)
	if target.is_own_player:   # a person runs where they like, so meet them there
		spot += target.velocity * BallPhysics.pass_time(global_position.distance_to(spot))
		return spot.clamp(-_INSIDE, _INSIDE)
	if _is_target_man(target) and global_position.distance_to(spot) > LongBall.SHORTEST:
		return spot + spot.direction_to(_goal_centre) * LongBall.LEAD
	if target._is_attacker():
		var to_goal := _goal_centre - target.global_position
		if to_goal.length() > AIBrain.GOAL_MOUTH_RANGE:
			spot += to_goal.normalized() * _tactics().pass_lead
	return spot


## Take a set-piece kick (free, 45, sideline, kickout). Called by match_scene
## for an AI taker once the opposition has stood back. Shoots if in range,
## otherwise finds a forward pass, else drives the ball downfield. With nobody free it waits
## for a run to open something up, unless `must_kick`. A kickout that `goes_long`
## is driven to midfield whoever is free.
func take_set_piece(must_kick: bool, goes_long: bool) -> void:
	if is_keeper:
		_take_kickout(must_kick, goes_long)
		return
	if global_position.distance_to(_goal_centre) < SHOOT_RANGE:
		_ai_shoot_free()
		return
	if not ball.is_45 and ShotRules.is_placed_two_on(global_position, _goal_centre, _shot_accuracy()):
		_ai_shoot(false)
		return
	var target := _best_pass_target()
	if target:
		_ai_pass_to(target)
		return
	if not must_kick:
		return
	is_carrying  = false
	_carry_timer = 0.0
	ball.release_kick(_attack_dir, 0.7, false)


## A free close in goes over the bar unless the keeper has left enough open. A penalty is always for a goal.
func _ai_shoot_free() -> void:
	_ai_shoots_through = false
	_ai_shoot(aims_at_goal or goals_only or _finish() == AIBrain.Choice.GOAL)


## Put an advanced mark over the bar.
func take_mark() -> void:
	_ai_shoot(false)


## Keeper kickout strategy: find a runner who has got free (keeps possession), otherwise
## drive it long into the midfield contest.
func _take_kickout(must_kick: bool, goes_long: bool) -> void:
	var target: AIPlayer = null if goes_long else _free_kickout_target()
	if target != null:
		_ai_pass_to(target)
		return
	if not (must_kick or goes_long):
		return
	is_carrying  = false
	_carry_timer = 0.0
	# Long and contestable. Placement varies, or identical restarts replay the same passage.
	var dir := _attack_dir.rotated(_shot_rng.randf_range(-KICKOUT_SPREAD, KICKOUT_SPREAD))
	ball.release_kick(dir, _shot_rng.randf_range(KICKOUT_POWER_MIN, KICKOUT_POWER_MAX), false)


## A team-mate to kick out to, or null if nobody is clearly free. Any free one will do: kickouts
## all start from the same places, so always taking the best would make them all the same.
func _free_kickout_target() -> AIPlayer:
	var free: Array[AIPlayer] = []
	var enemy_pos := _enemy_positions()
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self:
			continue
		var to := _pass_spot(tm)
		if (not is_taking_kickout() or KickoutRules.is_out(team, to)) \
				and AIBrain.is_kickout_option(to, global_position, enemy_pos):
			free.append(tm)
	return null if free.is_empty() else free[_shot_rng.randi_range(0, free.size() - 1)]


## Pick a teammate to pass to. Only considers options whose passing lane is clear
## (so the ball isn't fired straight to an opponent — the classic "pass to the
## other team" bug) and rewards both forward progress and an open receiver, so a
## carrier pinned in its own half can find a safe outlet rather than a marked man.
## Returns null when there is no safe pass — the carrier then keeps it or clears.
func _best_pass_target() -> AIPlayer:
	var crowded := AIBrain.CROWDED_RANGE * _wariness()
	var best: AIPlayer = null
	var best_score := -INF
	var enemy_pos := _enemy_positions()
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_carrying or (tm.is_human_controlled and not tm.is_own_player):
			continue   # node-state eligibility stays here; the geometry is in AIBrain
		var score := AIBrain.pass_target_score(_pass_spot(tm), global_position,
				_goal_centre, _attack_dir, enemy_pos, _tactics().kick_bias,
				PassCut.EXPECTED_READ * difficulty.pass_reading, crowded)
		if tm.is_own_player and tm.calling > 0.0:
			score += CALLED_FOR
		elif tm.is_own_player and not tm.is_keeper:   # who would otherwise be played back to all day
			score += OWN_PLAYER_BONUS
		if score > best_score:
			best_score = score
			best       = tm
	return best


## How much farther off than usual an opponent puts them off a kick.
func _wariness() -> float:
	return AIBrain.PERSON_REACH * difficulty.awareness if _faces_person() else 1.0


func _faces_person() -> bool:
	return enemies.any(func(e: AIPlayer) -> bool: return e.is_human_controlled)


## Who to throw a hand pass to in hope, with a tackler on top of them and no better pass on, or null.
func _hurried_pass_target() -> AIPlayer:
	if _nearest_enemy_distance() > AIBrain.HURRY_RANGE:
		return null
	var best: AIPlayer = null
	var best_score := -INF
	var enemy_pos := _enemy_positions()
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_keeper or tm.is_human_controlled:
			continue
		var score := AIBrain.hurried_pass_score(_pass_spot(tm), global_position, _attack_dir, enemy_pos)
		if score > best_score:
			best_score = score
			best       = tm
	return best


## The team-mate calling for the ball, if a pass would reach them. Null if nobody is.
func _caller() -> AIPlayer:
	for t in teammates:
		var tm := t as AIPlayer
		if tm.calling > 0.0 and tm != self and _can_find(tm):
			return tm
	return null


## True if a pass would get to a person's own player: they are near enough and not behind the play,
## and nobody is in the way where the ball is low. A kick goes over heads until it drops. How
## closely they are marked is their own business. To get it straight back they have to run on.
func _can_find(target: AIPlayer) -> bool:
	if target.is_down():
		return false
	var spot := _pass_spot(target)
	var dist := global_position.distance_to(spot)
	var ahead := (spot - global_position).dot(_attack_dir)
	if dist > AIBrain.LONGEST_PASS \
			or ahead < (RETURN_AHEAD if target._gave_it > 0.0 else -KEEPER_BACK_PASS if target.is_keeper else -BACK_PASS):
		return false
	var low_from := global_position if dist <= HAND_PASS_RANGE else global_position.lerp(spot, LinkPlay.DROPS_FROM)
	return not _pass_lane_blocked(low_from, spot)


## True if an opponent stands close enough to the line from→to to intercept a pass.
func _pass_lane_blocked(from: Vector2, to: Vector2) -> bool:
	return AIBrain.pass_lane_blocked(from, to, _enemy_positions())


## Distance from `pos` to the nearest opponent — a read on how open a spot is.
func _nearest_enemy_to(pos: Vector2) -> float:
	return AIBrain.nearest_distance(pos, _enemy_positions())


# ── Working with a team-mate (see LinkPlay) ───────────────────────────────────

## A run together is over once the ball is lost, or somebody else on the team has it.
func _tick_link(delta: float) -> void:
	if not link.is_on():
		return
	link.tick(delta)
	var carrier := ball.carrier as AIPlayer
	if is_carrying or is_down() or _stun_timer > 0.0 \
			or (carrier != null and (carrier.team != team or carrier.jersey != link.mate)):
		link.stop()


## Keep going after a hand pass to `receiver`, for the return, if it would leave an opponent behind.
func run_on_after_pass(receiver: AIPlayer) -> void:
	if _tactics().link_play > 0.0 and not is_keeper and not receiver.is_keeper \
			and not link.is_on() and LinkPlay.runs_on(global_position, receiver.global_position,
			_goal_centre, _attack_dir, _enemy_positions()):
		link.start_one_two(receiver.jersey, false)


## Give the ball back to whoever passed it and ran on, if they are free. Returns true if this
## carrier has nothing else to decide now: it went, or a person is waiting for it.
func _give_it_back(delta: float) -> bool:
	for t in teammates:
		var passer := t as AIPlayer
		if passer == self or not passer.link.is_one_two_with(jersey):
			continue
		var asked := passer.link.is_asked
		if _carry_timer >= LinkPlay.RETURN_DELAY and LinkPlay.is_return_on(global_position, _pass_spot(passer),
				_goal_centre, _enemy_positions(), asked):
			if asked:
				_begin_ai_pass(passer)   # which may be a kick
			else:
				_ai_pass_to(passer)
			return true
		if not asked:
			return false
		_ai_solo()   # and wait for them to get ahead
		_move_dir(_carry_steer_dir(), _carry_speed() * LinkPlay.HOLD_UP, delta)
		return true
	return false


## Kick it in on top of the target man, for a team that plays that way. Returns true if it kicks. They make up
## their mind once in each run with the ball.
func _play_long_ball() -> bool:
	var tactics := _tactics()
	if tactics.long_ball <= 0.0 or _weighed_long or is_keeper or _pass_cd > 0.0:
		return false
	for t in teammates:
		var target := t as AIPlayer
		if target == self or not _is_target_man(target):
			continue
		if target.is_down() or target.is_human_controlled or not LongBall.is_on(global_position, _pass_spot(target),
				_attack_dir, _nearest_enemy_distance(), _enemy_positions()):
			return false
		_weighed_long = true
		if _shot_rng.randf() >= tactics.long_ball:
			return false
		_begin_ai_pass(target)
		return true
	return false


func _is_target_man(mate: AIPlayer) -> bool:
	return mate.jersey == _tactics().target_man


## Kick to the runner this AI sent, once the ball is on, or send one. Returns true if it kicks.
func _play_long_to_runner() -> bool:
	if _tactics().link_play <= 0.0 or is_keeper or _pass_cd > 0.0:
		return false
	for t in teammates:
		var runner := t as AIPlayer
		if not runner.link.is_called_by(jersey):
			continue
		var charging := LinkPlay.charge_time(global_position, _pass_spot(runner))
		var spot := LinkPlay.meeting_point(global_position, runner.global_position, runner.link.spot,
				runner._run_speed(), charging)
		if _nearest_enemy_distance() > LinkPlay.CLOSING_IN \
				or not LinkPlay.is_ball_on(global_position, spot, _enemy_positions()):
			return false
		_begin_ai_pass(runner)
		return true
	if _call_wait <= 0.0 and _carry_timer >= LinkPlay.CALL_AFTER \
			and global_position.distance_to(_goal_centre) > LinkPlay.CALL_FROM and \
			LinkPlay.is_time_to_call(_nearest_enemy_distance()):
		send_runner(Vector2.ZERO)
	return false


## Send a team-mate on a run for a long ball: whoever `aim` points at, or for an AI (zero) the
## forward with the most space. Returns them, or null if there is nobody to send.
func send_runner(aim: Vector2) -> AIPlayer:
	var best: AIPlayer = null
	var best_score := -INF
	var best_spot := Vector2.INF
	var enemy_pos := _enemy_positions()
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_keeper or tm.is_down() or tm.is_human_controlled \
				or tm.link.kind == LinkPlay.Kind.CALLED \
				or (aim == Vector2.ZERO and (tm.link.is_on() or not tm._is_attacker())):
			continue
		var spot := LinkPlay.run_into_space(tm.global_position, _goal_centre, _attack_dir, enemy_pos)
		var score := LinkPlay.call_score(global_position, tm.global_position, spot, _goal_centre, enemy_pos, aim)
		if score > best_score:
			best_score = score
			best       = tm
			best_spot  = spot
	for t in teammates:
		(t as AIPlayer)._call_wait = LinkPlay.wait_after_call(_tactics())
	if best != null:
		best.link.start_called(jersey, best_spot,
				LinkPlay.AI_CALLED_TIME if aim == Vector2.ZERO else LinkPlay.CALLED_TIME)
	return best


## Where a run with a team-mate takes this player now.
func _link_target() -> Vector2:
	var target := link.spot
	if link.kind == LinkPlay.Kind.ONE_TWO:
		var receiver := _receiver_of_one_two()
		if receiver == null:
			return global_position
		target = LinkPlay.return_run(global_position, receiver.global_position, _goal_centre)
	if global_position.distance_to(target) > TeamPlanner.BURST_MIN_DISTANCE:
		_maybe_dash(target - global_position)
	return target


func _receiver_of_one_two() -> AIPlayer:
	for t in teammates:
		if link.is_one_two_with((t as AIPlayer).jersey):
			return t
	return null


## Whether to mark this player as running for the ball: for a person on their team who has it, or who has sent
## them to win it.
func run_is_shown() -> bool:
	if is_puppet:
		return _shows_run
	var carrier := ball.carrier as AIPlayer
	if is_helping or (is_sent_to_press and is_ball_chaser):
		return true
	if restart_runs != null and restart_runs.is_called(team, jersey):
		return true
	return link.is_on() and carrier != null and carrier.team == team and carrier.is_human_controlled


# ── Human-controlled input ────────────────────────────────────────────────────

func _update_aim() -> void:
	# Joypad seat: the ball goes the way the player is facing (per the design doc), or to the spot
	# on the goal line that a shot is being lined up with.
	if input != null and not input.is_keyboard and is_lining_up():
		aim_dir = global_position.direction_to(Vector2(_goal_centre.x, _aim_y))
		return
	if is_placing_kick() and not is_lining_up():
		if global_position.distance_to(crosshair) > 1.0:
			aim_dir = global_position.direction_to(crosshair)
		return
	if input != null and not input.is_keyboard and is_shielding():   # the stick aims, as their back is to somebody
		if input.move_vector() != Vector2.ZERO:
			aim_dir = input.move_vector().normalized()
		return
	if input == null or not input.is_keyboard:
		aim_dir = facing
		return
	# Keyboard + mouse seat: aim toward the mouse cursor.
	var to_mouse := input.aim_spot(self) - global_position
	if to_mouse.length() > 12.0:
		aim_dir = to_mouse.normalized()
	else:
		aim_dir = facing


## A frozen set-piece taker can't run, but moves the crosshair for a kick pass, with a stick or the mouse, and
## with a stick turns to face it. At a penalty there is none, and the stick moves the aim along the goal line.
func _aim_in_place(delta: float) -> void:
	if input == null:
		return
	if not aims_at_goal and not goals_only:
		_move_crosshair(delta)
		return
	if input.is_keyboard or is_lining_up():
		return
	var dir := input.move_vector()
	if aims_at_goal:
		var line := _goal_centre.x - global_position.x
		var from := global_position.y + facing.y / facing.x * line if facing.dot(_attack_dir) > 0.1 else 0.0
		facing = global_position.direction_to(Vector2(_goal_centre.x,
				clampf(from + dir.y * AIM_SPEED * delta, -AIM_REACH, AIM_REACH)))
		return
	if dir != Vector2.ZERO:
		facing = dir.normalized()


## It stays where it is while a kick is held, which also lets the camera move without taking it along. This
## follows from the input alone, so that a guest's computer can foretell it.
func _move_crosshair(delta: float) -> void:
	if not crosshair.is_finite():
		crosshair = PlacedKick.start(global_position, _goal_centre)
	if not (input.pressed("pass") or input.pressed("shoot") or input.pressed("goal")):
		if input.is_keyboard:
			crosshair = input.aim_spot(self)
		else:
			crosshair = PlacedKick.move(crosshair, input.move_vector(), delta)
		var gap := crosshair - global_position
		if gap.length() > PlacedKick.longest():
			crosshair = global_position + gap.normalized() * PlacedKick.longest()
	if not input.is_keyboard and not is_lining_up() and global_position.distance_to(crosshair) > 1.0:
		facing = global_position.direction_to(crosshair)


## True for a person about to take a free or a kickout, who has a crosshair for a kick pass.
func is_placing_kick() -> bool:
	return crosshair.is_finite() and is_carrying and is_human_controlled


## Where the crosshair is shown. A kickout can't go back, or stay inside the arc.
func crosshair_shown() -> Vector2:
	return global_position + _placed_way() * _crosshair_reach() if is_taking_kickout() else crosshair


## True while the kick being held would come down on the crosshair.
func is_on_crosshair() -> bool:
	return is_placing_kick() and _is_charging_placed() and _placed_reach() == _crosshair_reach()


## The power it takes to reach the crosshair, for the power bar, or -1.
func crosshair_power() -> float:
	return _placed(_crosshair_reach())["power"] if is_placing_kick() and _is_charging_placed() else -1.0


func _is_charging_placed() -> bool:
	return _is_charging_pass() or _is_long_kick()


func _placed_way() -> Vector2:
	return KickoutRules.aim(team, aim_dir) if is_taking_kickout() else aim_dir.normalized()


func _least_reach() -> float:
	return BallPhysics.kick_pass_distance(_kickout_power(0.0)) if is_taking_kickout() else PlacedKick.shortest()


func _crosshair_reach() -> float:
	return clampf(global_position.distance_to(crosshair), _least_reach(), PlacedKick.longest())


## How far the kick being held goes by now.
func _placed_reach() -> float:
	var held := _pass_held_t if _is_charging_pass() else _shoot_held_t
	return PlacedKick.reach(held - TAP_THRESHOLD, _least_reach(), _crosshair_reach())


func _placed(reach: float) -> Dictionary:
	return PlacedKick.to_land(_placed_way(), reach, ball.wind)


## In a Player Career, somebody on the pitch who isn't on the ball has nothing to do for much
## of the match. So when the person lets go for a moment, their player keeps their place in the
## team and makes their runs as the AI would, and meets a pass meant for them. They never tackle
## or go for a loose ball by themselves. Returns false when the person is steering.
func _follow_play(delta: float) -> bool:
	_finds_own_way = _follow_by_themselves(delta)
	return _finds_own_way


func _follow_by_themselves(delta: float) -> bool:
	calling = maxf(0.0, calling - delta)
	_gave_it = maxf(0.0, _gave_it - delta)
	is_open = false
	if not is_own_player or input == null:
		return false
	var carrier := ball.carrier as AIPlayer
	is_open = not is_carrying and carrier != null and carrier.team == team and carrier._can_find(self)
	if is_carrying:
		calling = 0.0
		_gave_it = GAVE_IT_TIME
	elif input.just_pressed("pass") and carrier != null and carrier.team == team:
		calling = CALL_TIME
	var is_steered := input.move_vector() != Vector2.ZERO or input.pressed("jockey") \
			or input.just_pressed("sprint") or _dash_time > 0.0 or is_carrying
	_left_alone = 0.0 if is_steered else _left_alone + delta
	if ball.ball_state == Ball.State.FLYING and ball.intended_receiver == self and not is_steered:
		_jockeying = false
		_move_toward(_ball_recovery_target(), loose_ball_speed(), delta)
		return true
	if _left_alone < LEFT_ALONE_TIME:
		return false
	_jockeying = false
	if is_keeper:
		_run_keeper(delta)
	else:
		_move_toward(_off_ball_target(), _run_speed(), delta)
	return true


## Where a person's own player is needed, for them to see. Vector2.INF when that is no help:
## they are there because they were left alone, or have the ball or one on its way.
func place_to_be() -> Vector2:
	if has_to_save() and is_shot_coming():   # where to be to stop it
		var meeting := _meet_shot()
		return Vector2(meeting.x, meeting.y) if meeting.z > 0.0 else Vector2.INF
	if has_to_save():
		var shooter := ball.carrier as AIPlayer
		return Geometry2D.get_closest_point_to_segment(global_position, shooter.global_position, shooter._goal_aim_point())
	if is_carrying or is_down() or _left_alone >= LEFT_ALONE_TIME \
			or (ball.ball_state == Ball.State.FLYING and ball.intended_receiver == self):
		return Vector2.INF
	if is_keeper:
		return _guard_spot()
	_only_asking = true
	var spot := _off_ball_target()
	_only_asking = false
	return spot


func _process_human_movement(delta: float) -> void:
	var dir := _steer_onto_ball(input.move_vector() if input != null else Vector2.ZERO)

	# Any controlled player can dash with a whole block in the bar at their feet, with or without the ball. A second
	# dash can follow the first at once.
	if input != null and input.just_pressed("sprint") and _dash_time <= 0.0:
		if DashRules.has_dash(stamina):
			_start_dash(dir if dir != Vector2.ZERO else facing)
			if is_carrying:
				_apply_sidestep()   # a dash with the ball is a beat-your-man sidestep
		else:
			dash_refused_at = Engine.get_physics_frames()

	# Jockey / contain — hold to shadow the carrier at a controlled (slower) speed
	# without the ball, keeping square to them so the next tackle commits from the
	# front. Defending is then about positioning, not raw pace.
	_jockeying = input != null and input.pressed("jockey") and not is_carrying
	_update_shield(delta)

	if _dash_time > 0.0:
		facing   = _dash_dir
		velocity = velocity.lerp(_dash_dir * _dash_speed, DashRules.ACCEL * delta)
	elif is_lining_up():
		velocity = velocity.lerp(_run_line * _carry_speed() * LINE_UP_SPEED, ACCEL * delta)
	elif _shielding:
		velocity = velocity.lerp(dir * minf(ShieldRules.SPEED * _pace_mult(), _carry_speed()), ACCEL * delta)
		facing   = ShieldRules.turn(facing, _way_to_shield(dir), delta)
	elif dir != Vector2.ZERO:
		var spd := _run_speed()
		if is_carrying:
			spd = _carry_speed()        # carriers dip for a moment after a solo
		elif _jockeying:
			spd = JOCKEY_SPEED
		elif high_ball_spot.is_finite() and dir.dot(global_position.direction_to(high_ball_spot)) > 0.7:
			spd = CHASE_SPEED * _pace_mult()   # as quick to a high ball as the AI
		velocity = velocity.lerp(dir * spd, ACCEL * delta)
		facing   = _contain_facing(dir)
	else:
		velocity = velocity.lerp(Vector2.ZERO, DECEL * delta)
		if _jockeying:
			facing = _contain_facing(facing)


## With the ball, the same button shields it, until they let go, run out of stamina, dash or charge a kick. It has to be
## pressed again after that. It can be held for a pass to arrive, but not from winning the ball, when they were jockeying.
func _update_shield(delta: float) -> void:
	var is_held := input != null and input.pressed("jockey") and is_carrying and stamina > 0.0 \
			and _dash_time <= 0.0 and not is_charging_kick()
	if not is_held:
		_shielding = false
	elif not _shielding and stamina >= ShieldRules.LEAST:
		_shielding = input.just_pressed("jockey") or (_had_ball_t < ShieldRules.ALREADY_HELD and _tackle_cd <= 0.0)
	_shield_time = _shield_time + delta if _shielding else 0.0


## The way to face to keep the ball from whoever is on them. With nobody near it is where they `steer`.
func _way_to_shield(steer: Vector2) -> Vector2:
	var spots := enemies.map(func(e: AIPlayer) -> Vector2: return e.global_position)
	var i := ShieldRules.shields_from(global_position, facing, spots)
	if i != -1:
		return (spots[i] as Vector2).direction_to(global_position) if spots[i] != global_position else facing
	return steer.normalized() if steer != Vector2.ZERO else facing


## Sidestep: a dash with the ball kinks the burst laterally around the nearest
## defender ahead and grants a brief tackle-immunity window, so a well-timed dash
## beats your man in a 1v1 instead of running straight into the tackle.
func _apply_sidestep() -> void:
	_tackle_immunity = maxf(_tackle_immunity, DashRules.SHIELD)
	var foe := _nearest_enemy_node()
	if foe == null:
		return
	var to_foe := foe.global_position - global_position
	if to_foe.length() > SIDESTEP_RANGE or to_foe.length() < 0.01:
		return
	to_foe = to_foe.normalized()
	var lateral := Vector2(-to_foe.y, to_foe.x)   # perpendicular — step around him
	if lateral.dot(_dash_dir) < 0.0:
		lateral = -lateral
	_dash_dir = (_dash_dir + lateral * 0.7).normalized()


## The nearest opponent node (not just the distance) — used by the sidestep.
func _nearest_enemy_node() -> AIPlayer:
	var best: AIPlayer = null
	var best_d := INF
	for e in enemies:
		var a := e as AIPlayer
		var d := a.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best   = a
	return best


## While jockeying, face the carrier being contained (so a tackle comes in from
## the front); otherwise face the way we're moving. `fallback` is the facing to
## use when there is no carrier to square up to.
func _contain_facing(fallback: Vector2) -> Vector2:
	if _jockeying:
		var c := _current_enemy_carrier()
		if c != null:
			var to_c := c.global_position - global_position
			if to_c.length() > 0.01:
				return to_c.normalized()
	return fallback.normalized() if fallback.length() > 0.01 else facing


func _process_human_actions(delta: float) -> void:
	# PASS — tap = hand pass; hold = kick pass (see _process_pass).
	_process_pass(delta)

	# SHOOT and GOAL — hold for power (see _process_shoot).
	_process_shoot(delta)

	# First-time strike — pressing shoot with no ball but one right beside you
	# volleys it goalward rather than gathering it first.
	if not is_carrying and input != null and input.just_pressed("shoot"):
		_try_first_time_shot()

	# HOP / SOLO — resets the step counter.
	if input != null and input.just_pressed("solo") and is_carrying:
		if is_set_piece_taker:
			wants_to_go = true
		else:
			_hop_or_solo(1.0)


## Play the ball back to yourself, which starts the steps again: a hop and a solo in turn.
## `loudness` is 0..1.
func _hop_or_solo(loudness: float) -> void:
	steps_taken = 0.0
	has_bounced = not has_bounced
	if has_bounced:
		ball.heard.emit(&"bounce", 0.6 * loudness)
	else:
		_solo_slow = SOLO_SLOW_DURATION
		ball.heard.emit(&"solo", loudness)


## Take a free by playing it to yourself (see SoloAndGo). Off at full speed, with the steps to come.
func solo_and_go() -> void:
	steps_taken = 0.0
	has_bounced = false
	ball.heard.emit(&"solo", 1.0)


func _human_hand_pass() -> void:
	if is_taking_kickout():
		_human_kick_pass(0.0)   # it has to be kicked: the shortest there is
		return
	if ball.on_ground and not _is_fisted_finish():
		_human_kick_pass(0.0)
		return
	is_carrying = false
	if _is_fisted_finish():
		_shoot_ball(aim_dir, FISTED_POWER, true, 0.0)
		return
	var power := _hand_pass_power()
	var launch := BallPhysics.hand_pass(aim_dir, power)
	ball.release_hand_pass(aim_dir, power, _likely_receiver(launch))
	passed.emit(self)


## A person's hand pass goes full length, unless the aim is right at a nearer team-mate: then
## it is weighted to drop to them, or it would be over their head.
func _hand_pass_power() -> float:
	var aim := aim_dir.normalized()
	var flight := BallPhysics.time_of_flight(BallPhysics.HAND_PASS_H0, BallPhysics.HAND_PASS_V0)
	var best_off := PICK_RADIUS
	var power := HAND_PASS_POWER
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_down():
			continue
		var gap := tm.global_position + tm.velocity * flight - global_position
		var along := gap.dot(aim)
		var off := absf(gap.cross(aim))
		if along > PICK_RADIUS and off < best_off:
			best_off = off
			power    = BallPhysics.hand_pass_power_for_distance(along)
	return power


## Fisted finish: a hand pass taken in close and aimed at goal is a punch at the net — it
## can score a goal (low and stoppable, like a shot) instead of a pass.
func _is_fisted_finish() -> bool:
	var to_goal := _goal_centre - global_position
	return to_goal.length() < FIST_RANGE and to_goal.length() > 0.01 \
			and aim_dir.dot(to_goal.normalized()) > 0.6


func _human_kick_pass(power: float) -> void:
	if is_taking_kickout():
		aim_dir = KickoutRules.aim(team, aim_dir)
		power   = _kickout_power(power)
	is_carrying = false
	var launch := BallPhysics.kick_pass(aim_dir, power)
	_kick_pass_ball(aim_dir, power, _likely_receiver(launch))
	passed.emit(self)


## The team-mate to run onto a human's pass: the one the kick preview marks, otherwise the
## nearest to where it lands, or null if nobody is close. Naming them makes them go to meet
## the ball, as they do for an AI pass.
func _likely_receiver(launch: Dictionary) -> AIPlayer:
	if forecast_receiver != null:
		return forecast_receiver
	var landing := BallPhysics.landing_point(ball.global_position, launch["velocity"],
			ball.wind, launch["height"], launch["vertical_speed"])
	var best: AIPlayer = null
	var best_d := RECEIVE_RANGE
	for t in teammates:
		var tm := t as AIPlayer
		if tm == self or tm.is_keeper:
			continue
		var d := tm.global_position.distance_to(landing)
		if d < best_d:
			best_d = d
			best   = tm
	return best


func _human_shoot(power: float, is_goal: bool, effort: float) -> void:
	is_carrying = false
	_shoot_ball(aim_dir, power, is_goal, _bend(aim_dir), effort)


## First-time strike: press shoot without the ball while a loose or incoming ball
## is right beside you, and you volley it goalward first time instead of gathering.
## A quick point attempt — fast, but the spread model makes it a real gamble.
## Too far out for a shot it is a kick upfield, every bit as wild.
func _try_first_time_shot() -> void:
	if is_carrying or ball == null:
		return
	if ball.ball_state == Ball.State.CARRIED or ball.dead:
		return
	if global_position.distance_to(ball.global_position) > FIRST_TIME_RANGE:
		return
	var to_goal := _goal_centre - global_position
	var dir := aim_dir if aim_dir.length() > 0.01 else to_goal.normalized()
	ball.carrier = null
	if not _is_in_shooting_range():
		var spread := _shot_spread(dir, FIRST_TIME_POWER, 0.0, false, 0.0)
		ball.carrier         = self
		ball.last_touch_team = team
		_kick_pass_ball(dir.rotated(_shot_rng.randf_range(-spread, spread)), FIRST_TIME_POWER, null)
		return
	_shoot_ball(dir, FIRST_TIME_POWER, false, 0.0, 0.0)


## The pass button. Let go of within TAP_THRESHOLD it is a hand pass, which goes at once. Held any
## longer it is a kick pass, with power from how long it is held. Dashing pulls out of a kick.
func _process_pass(delta: float) -> void:
	if not is_carrying or input == null or goals_only:
		_pass_held = false
		return
	if not _pass_held:
		if input.just_pressed("pass"):
			_pass_held   = true
			_pass_held_t = 0.0
		return
	if input.just_pressed("sprint") and _is_charging_pass():
		_pass_held = false
		return
	_pass_held_t += delta
	if not input.pressed("pass"):
		var is_kick := _is_charging_pass()
		var kick := _held_kick_pass()
		_pass_held = false
		if is_puppet:
			return
		if is_kick:
			aim_dir = kick["dir"]
			_human_kick_pass(kick["power"])
		else:
			if is_placing_kick():
				forecast_receiver = null   # whoever is at the crosshair, which is for a kick
			_human_hand_pass()


## The {dir, power} of the kick pass being held, with either button.
func _held_kick_pass() -> Dictionary:
	if is_placing_kick():
		return _placed(_placed_reach())
	return {"dir": aim_dir, "power": _held_power(_pass_held_t if _is_charging_pass() else _shoot_held_t, KICK_PASS_MIN_POWER)}


## Holding pass for long enough that it will be a kick.
func _is_charging_pass() -> bool:
	return _pass_held and _pass_held_t > TAP_THRESHOLD


## The two shot buttons: "shoot" for a point and "goal" for a goal, with power from how long it is
## held. In a shoot-out both go for goal. Dashing pulls out of it. Too far out for a shot, and at a kickout,
## they are a kick pass (_is_long_kick), which becomes a shot if the run brings them into range.
func _process_shoot(delta: float) -> void:
	if not is_carrying or input == null:
		_end_shot()
		_had_ball_t = 0.0
		return
	_had_ball_t += delta
	if _shot == &"":
		if input.just_pressed("shoot"):
			_shot = &"shoot"
		elif input.just_pressed("goal") and _had_ball_t > GOAL_WAIT:
			_shot = &"goal"
		_shoot_held_t = 0.0
		if _shot != &"" and not _is_long_kick():
			_line_up()
		return
	if input.just_pressed("sprint") and (not frozen or _is_long_kick()):
		_end_shot()
		return
	_shoot_held_t += delta
	if not is_lining_up() and not _is_long_kick():
		_line_up()
	if is_lining_up() and not input.is_keyboard and _shoot_held_t - _lined_up_at > AIM_WAIT:
		_aim_y = clampf(_aim_y + input.move_vector().y * AIM_SPEED * delta, -AIM_REACH, AIM_REACH)
		_update_aim()
	if not input.pressed(_shot):
		var power := _shot_power()
		var is_goal := _is_going_for_goal()
		var effort := _held_power(_shoot_held_t, 0.0)
		var is_long := _is_long_kick()
		var kick := _held_kick_pass()
		_end_shot()
		if is_puppet:
			return
		if is_long:
			aim_dir = kick["dir"]
			_human_kick_pass(kick["power"])
		else:
			_human_shoot(power, is_goal, effort)


## Start lining up a shot: keep to this line, and aim from where they are facing.
func _line_up() -> void:
	_lined_up_at = _shoot_held_t
	_run_line = velocity.normalized() if velocity.length() > ShotRules.RUNNING_SPEED else Vector2.ZERO
	var line := _goal_centre.x - global_position.x
	if facing.dot(_attack_dir) > 0.1:
		_aim_y = global_position.y + facing.y / facing.x * line
	else:   # side on or facing away, so all they can see is the near side
		_aim_y = signf(facing.y) * AIM_REACH
	_aim_y = clampf(_aim_y, -AIM_REACH, AIM_REACH)


## Lining up a shot, with the run decided and only the aim to choose.
func is_lining_up() -> bool:
	return _run_line.is_finite()


func _end_shot() -> void:
	_shot = &""
	_run_line = Vector2.INF


func _is_going_for_goal() -> bool:
	return (_shot == &"goal" and not _is_long_kick()) or goals_only


## True while a person holds a shot button where there is no shot on: too far out, or at a kickout. It is a kick
## pass then, so that neither button is ever the better one for distance.
func _is_long_kick() -> bool:
	return _shot != &"" and not goals_only and not is_lining_up() and (is_taking_kickout() or not _is_in_shooting_range())


## True while this player has the ball on the ground for a kickout.
func is_taking_kickout() -> bool:
	return is_carrying and ball != null and ball.kickout_team == team


## A kickout charged to `power`, or what it takes to get outside the arc if that is more.
func _kickout_power(power: float) -> float:
	return maxf(power, KickoutRules.least_power(team, KickoutRules.aim(team, aim_dir)))


## The power of the shot being charged.
func _shot_power() -> float:
	if _is_long_kick():
		return _held_kick_pass()["power"]
	return _held_power(_shoot_held_t, GOAL_MIN_POWER if _is_going_for_goal() else POINT_MIN_POWER)


## Kick power for a button held `seconds`, never less than `least`.
func _held_power(seconds: float, least: float) -> float:
	return clampf(seconds / KickPower.FULL_CHARGE_TIME, least, 1.0)


## 0..1 power currently being charged for a pass or shot; -1 if not winding up.
## Used by match_scene to drive the HUD power bar.
func windup_power() -> float:
	if _ai_kick != &"":
		return _held_power(_ai_kick_t, 0.0)
	if is_placing_kick() and _is_charging_placed():
		return _held_kick_pass()["power"]
	if _is_charging_pass():
		return _held_power(_pass_held_t, 0.0)
	if _shot != &"":
		return _held_power(_shoot_held_t, 0.0)
	return -1.0


## True while committed to a kick pass or a shot that hasn't left the boot, when tackles come
## quicker (TackleRules.CHARGING_RATE). A tap of pass doesn't count, as it is a hand pass.
func is_charging_kick() -> bool:
	return _is_charging_pass() or _shot != &"" or _ai_kick != &""


## How much faster than usual a tackle on this carrier gets ready.
func tackle_rate() -> float:
	if _shot != &"" and not _is_long_kick():
		return TackleRules.SHOOTING_RATE
	return TackleRules.charging_rate(KickForecast.KICK_PASS if _is_charging_pass() or _shot != &"" else _ai_kick)


## True while they are charging a shot, person or AI.
func is_shooting() -> bool:
	return (_shot != &"" and not _is_long_kick()) or _ai_kick == KickForecast.POINT or _ai_kick == KickForecast.GOAL


## True while a person holds a shot at goal.
func is_aiming_for_goal() -> bool:
	return _shot != &"" and _is_going_for_goal()


## True while lining up a shot at goal, for a person or an AI.
func is_going_for_goal() -> bool:
	return is_aiming_for_goal() or _ai_kick == KickForecast.GOAL


## True for an AI about to go for goal, so close to it that the side is plain to see. `warning` is
## Difficulty.tackle_warning, and `lag` how late the keeper sees it.
func shows_side(warning: float, lag := 0.0) -> bool:
	return _ai_kick == KickForecast.GOAL and time_to_kick() <= Goalkeeping.HAND_TELL * warning + lag


## Where the way they aim crosses the end line they attack.
func aim_on_line() -> float:
	if aim_dir.dot(_attack_dir) < 0.1:
		return global_position.y
	return global_position.y + aim_dir.y / aim_dir.x * (_goal_centre.x - global_position.x)


## True while a person holds any button that will send the ball away.
func is_winding_up() -> bool:
	return _pass_held or _shot != &""


## The kick this carrier would make if the button were let go now (or, with no button down,
## if pass were tapped), so match_scene can show where it goes. Returns
## {kind: StringName (see KickForecast), dir: Vector2, power: float, spread: float, bend: float,
## committed: bool}. `spread` is the kick's aim error in radians either way, `bend` how much a shot
## curls (see ShotRules); `committed` is
## false while no button is down.
func next_kick() -> Dictionary:
	if is_placing_kick() and not is_lining_up():
		return _next_placed_kick()
	if is_taking_kickout():
		return _kick(KickForecast.KICK_PASS, _kickout_power(maxf(windup_power(), 0.0)))
	if _is_charging_pass():
		return _kick(KickForecast.KICK_PASS, _held_power(_pass_held_t, KICK_PASS_MIN_POWER))
	if _is_long_kick():
		return _kick(KickForecast.KICK_PASS, _shot_power())
	if _shot != &"":
		return _kick(KickForecast.GOAL if _is_going_for_goal() else KickForecast.POINT, _shot_power())
	if goals_only or aims_at_goal:
		return _kick(KickForecast.GOAL, GOAL_MIN_POWER)
	if _is_fisted_finish():   # tapped along the ground, at a penalty
		return _kick(KickForecast.GOAL, FISTED_POWER)
	if ball.on_ground:
		return _kick(KickForecast.KICK_PASS, 0.0)
	return _kick(KickForecast.HAND_PASS, _hand_pass_power())


## The same from a free or a kickout: until a button is held, the kick that lands on the crosshair, or a hand pass if
## that is as near.
func _next_placed_kick() -> Dictionary:
	var is_held := _is_charging_placed()
	if not is_held and not ball.on_ground \
			and global_position.distance_to(crosshair) < BallPhysics.hand_pass_distance(1.0):
		return _kick(KickForecast.HAND_PASS, _hand_pass_power())
	var placed := _placed(_placed_reach() if is_held else _crosshair_reach())
	var out := _kick(KickForecast.KICK_PASS, placed["power"])
	out["dir"] = placed["dir"]
	out["committed"] = is_held
	return out


func _kick(kind: StringName, power: float) -> Dictionary:
	var spread := 0.0
	var bend := 0.0
	match kind:
		KickForecast.KICK_PASS: spread = _pass_spread(power)
		KickForecast.POINT, KickForecast.GOAL:
			bend = 0.0 if _shot == &"" and not goals_only and not aims_at_goal else _bend(aim_dir)
			spread = _shot_spread(aim_dir, power, bend, kind == KickForecast.GOAL,
					_held_power(_shoot_held_t, 0.0) if _shot != &"" else 1.0)
	return {
		"kind":      kind,
		"dir":       KickoutRules.aim(team, aim_dir) if is_taking_kickout() else aim_dir.normalized(),
		"power":     power,
		"spread":    spread,
		"bend":      bend,
		"committed": is_winding_up(),
	}


## Cancel any active wind-up — called by match_scene when switching away.
func cancel_windup() -> void:
	_ai_kick      = &""
	_pass_held    = false
	_pass_held_t  = 0.0
	_end_shot()
	_shoot_held_t = 0.0
	_had_ball_t   = 0.0
	_jockeying    = false
	_shielding    = false
	crosshair     = Vector2.INF


## Go up for a high ball. match_scene decides who gets it.
func leap(punch: bool) -> void:
	leap_left     = LEAP_TIME
	is_leap_punch = punch


## How high they get for a high ball (see HighBall.reach_of).
func high_ball_reach() -> float:
	return HighBall.reach_of(look.height, (Trademarks.jump(data) if data != null else 50.0) * ability)


## Beaten to a high ball: can't gather it for `seconds`.
func fumble(seconds: float) -> void:
	_fumble_time = seconds


## Outcome: got a hand to a high ball but didn't hold it. It breaks away along `dir`.
func break_ball(dir: Vector2) -> void:
	ball.ball_state      = Ball.State.FREE
	ball.velocity        = dir * HighBall.BREAK_SPEED
	ball.height          = 0.0
	ball.vertical_speed  = 0.0
	ball.shooter         = null
	ball.intended_receiver = null
	ball.skid_time       = HighBall.BREAK_SKID
	ball.last_touch_team = team
	fumble(HighBall.FUMBLE_TIME)


## Outcome: punched a high ball away, `distance` px along `dir`.
func punch_ball(dir: Vector2, distance: float) -> void:
	ball.global_position = global_position
	ball.carrier         = self
	ball.last_touch_team = team
	ball.release_hand_pass(dir, BallPhysics.hand_pass_power_for_distance(distance))
	fumble(HighBall.FUMBLE_TIME)


## A person has just been given this player to go for a high ball. They run onto it until the
## person steers, so whatever was already held for the last player doesn't drag them away.
func run_onto_ball() -> void:
	running_onto_ball = true
	_steer_at_switch  = input.move_vector() if input != null else Vector2.ZERO


## The way a person's player moves for `steer`: towards the high ball until they steer.
func _steer_onto_ball(steer: Vector2) -> Vector2:
	if not high_ball_spot.is_finite() or is_carrying:
		running_onto_ball = false
	if not running_onto_ball:
		return steer
	if steer == Vector2.ZERO:
		_steer_at_switch = Vector2.ZERO
	elif _steer_at_switch == Vector2.ZERO or steer.normalized().dot(_steer_at_switch.normalized()) < 0.8:
		running_onto_ball = false
		return steer
	var gap := high_ball_spot - global_position
	return gap.normalized() if gap.length() > PLAYER_RADIUS else Vector2.ZERO


## Send the player back to a formation spot for a restart (half-time, etc.),
## clearing possession, wind-ups and every transient timer so the second half
## starts from a clean slate.
func reset_for_restart(pos: Vector2) -> void:
	global_position  = pos
	home_position    = pos
	velocity         = Vector2.ZERO
	facing           = _attack_dir
	is_carrying      = false
	is_press_support  = false
	is_sent_to_press  = false
	is_helping        = false
	steps_taken      = 0.0
	has_bounced      = false
	_carry_timer     = 0.0
	_stuck_timer     = 0.0
	_stuck_anchor    = pos
	_stun_timer      = 0.0
	_tackle_cd       = 0.0
	_tackle_immunity = 0.0
	_engage_time     = 0.0
	_tackle_ring      = 0.0
	block_time       = 0.0
	ordered_to       = Vector2.INF
	get_up()
	tackle_windup    = 0.0
	leap_left        = 0.0
	_fumble_time     = 0.0
	running_onto_ball = false
	end_lunge()
	link.stop()
	_call_wait       = 0.0
	_dash_time       = 0.0
	_dash_cd         = 0.0
	_pass_cd         = 0.0
	stamina          = 1.0
	_rested          = 1.0
	cancel_windup()


# ── Shared pickup / carry ─────────────────────────────────────────────────────

## True if this player could gather a loose ball right now. Who actually gets it is
## decided once for both teams in match_scene._resolve_pickups.
func can_pick_up() -> bool:
	return not is_carrying and not frozen and not is_down() and _stun_timer <= 0.0 and block_time <= 0.0 \
			and _fumble_time <= 0.0 and not _is_kept_off_kickout() and not ball.dead and ball.skid_time <= 0.0


## True while their own team's kickout is still inside the arc. One dropping outside it can be gone for at once, or only
## the other team could time their catch.
func _is_kept_off_kickout() -> bool:
	return ball.kickout_team == team and not (high_ball_spot.is_finite() and KickoutRules.is_out(team, high_ball_spot))


## Take possession of the ball.
func pick_up_ball() -> void:
	_ai_kick         = &""
	_pressured_for   = 0.0
	_weighed_two     = false
	_weighed_long    = false
	_bold            = -1.0
	is_carrying      = true
	steps_taken      = 0.0
	has_bounced      = false
	_carry_timer     = 0.0
	_tackle_immunity = TACKLE_IMMUNITY
	_broke_tackle    = false
	_stuck_timer     = 0.0
	_stuck_anchor    = global_position
	ball.pick_up(self)


## Steps used by carrying the ball at `speed` for `delta`, `held_for` seconds after getting it. None
## while a kick is charging, so one begun in time is never a foul. `kick_power` is how far it has
## charged, or -1 for no kick: once it is full they count again, or holding it would be a free run.
static func steps_covered(speed: float, delta: float, held_for: float, kick_power: float) -> float:
	if speed < STEP_MIN_SPEED or held_for < STEP_GRACE or (kick_power >= 0.0 and kick_power < 1.0):
		return 0.0
	return speed * delta / STEP_DISTANCE


## True once `steps` is a foul. All four are allowed: it is the next one that isn't.
static func is_over_carrying(steps: float) -> bool:
	return steps >= MAX_STEPS + 1.0


func _process_carry(delta: float) -> void:
	steps_taken += steps_covered(velocity.length(), delta, ball.carried_for, windup_power())
	if not is_over_carrying(steps_taken):
		return
	if is_human_controlled:
		foul_committed.emit(global_position, team)
	_force_drop()


func _force_drop() -> void:
	is_carrying  = false
	_carry_timer = 0.0
	steps_taken  = 0.0
	has_bounced  = false
	_pass_held   = false
	_end_shot()
	if ball:
		ball.carrier    = null
		ball.ball_state = Ball.State.FREE
		ball.velocity   = Vector2.ZERO


## Move by `velocity`, colliding with other players and staying out of the goals and the stands.
func _slide() -> void:
	move_and_slide()
	var kept_out := PitchGeometry.outside_goals(
			PitchGeometry.inside_boards(global_position, PLAYER_RADIUS), PLAYER_RADIUS)
	if kept_out != global_position:
		velocity = velocity.slide((kept_out - global_position).normalized())
		global_position = kept_out


## Seek a point, steering around any body in the way (see _avoid_offset) so movers
## arc past each other instead of jamming up. The carrier bypasses this and drives
## its context-steered heading through _move_dir directly.
func _move_toward(target: Vector2, speed: float, delta: float) -> void:
	# Mid-dash, an AI bursts straight along its locked dash direction (the human
	# dash is driven separately in _process_human_movement).
	if _dash_time > 0.0:
		_move_dir(_dash_dir, speed, delta)
		return
	var to_target := target - global_position
	var dist := to_target.length()
	if dist < 10.0:
		velocity = velocity.lerp(Vector2.ZERO, DECEL * delta)
		return
	var dir := to_target / dist
	# Avoid bodies *between* us and the target, but not the body sitting at the
	# target itself — otherwise a defender chasing a carrier would steer off it and
	# never close for the tackle.
	_move_dir(dir + _avoid_offset(dir, dist - PLAYER_RADIUS * 2.0), speed, delta)


## Low-level drive: accelerate toward `dir` (any length) at `speed`, updating
## facing. A mid-dash burst overrides with the locked dash direction. This is the
## one place velocity/facing are set for AI movement — both _move_toward and the
## carrier's context-steered drive route through here.
func _move_dir(dir: Vector2, speed: float, delta: float) -> void:
	if _dash_time > 0.0:
		facing   = _dash_dir
		velocity = velocity.lerp(_dash_dir * _dash_speed, DashRules.ACCEL * delta)
		return
	if dir.length() < 0.01:
		velocity = velocity.lerp(Vector2.ZERO, DECEL * delta)
		return
	dir      = dir.normalized()
	facing   = dir
	velocity = velocity.lerp(dir * speed, ACCEL * delta)


## A steering nudge that pushes `desired_dir` laterally around bodies sitting ahead
## of it within AVOID_RADIUS — the open side gets picked, so the player arcs past
## traffic rather than running into it. Considers both teams; the keeper opts out
## (it must hold a precise goal line). Bodies further along the heading than
## `max_along` are ignored (the target we're seeking shouldn't be avoided). Returns
## a vector to add to the heading.
func _avoid_offset(desired_dir: Vector2, max_along: float = INF) -> Vector2:
	if is_keeper:
		return Vector2.ZERO
	var strength := AVOID_STRENGTH * _tactics().avoidance_strength
	if strength <= 0.0 or desired_dir.length() < 0.01:
		return Vector2.ZERO
	var push := Vector2.ZERO
	for arr in [enemies, teammates]:
		for n in arr:
			var a := n as AIPlayer
			if a == self:
				continue
			var rel := a.global_position - global_position
			var d := rel.length()
			if d < 0.01 or d > AVOID_RADIUS:
				continue
			var along := rel.dot(desired_dir)
			if along <= 0.0 or along >= max_along:
				continue   # beside/behind our heading, or at/past the target — not in the way
			var lateral := rel - desired_dir * along
			var side: Vector2
			if lateral.length() > 1.0:
				side = -lateral.normalized()                        # steer to the open side
			else:
				side = Vector2(-desired_dir.y, desired_dir.x)        # dead ahead — pick a side
			push += side * (1.0 - d / AVOID_RADIUS)                 # closer = stronger
	return push * strength


# ── Rendering ─────────────────────────────────────────────────────────────────
# The billboard, indicators and status rings are drawn by the child PlayerVisual node
# (built in _ready). The player node itself no longer draws; it just asks the renderer
# to refresh whenever its pose or state changes.

## Refresh the billboard child. Called each physics frame and by match_scene while it
## drives the slow-motion replay (it repositions players directly, then redraws them).
func redraw() -> void:
	if _render != null:
		_render.queue_redraw()


## Where they are seen to be on the flat pitch, for drawing something with them (see StepMotion). No rule may ask.
func drawn_spot() -> Vector2:
	return _render.drawn_spot() if _render != null else global_position


## The figure's current animation frame packed into an int, for the goal replay buffer.
func recorded_pose() -> int:
	return _render.animator.pack()


## What their figure is doing, for another view of them (see PenaltyView).
func animator() -> PlayerAnimator:
	return _render.animator


## Show a frame recorded with recorded_pose(). Used by match_scene during the replay.
func show_recorded_pose(pose: int) -> void:
	_render.animator.unpack(pose)


## The same for a puppet steered from here, who runs and turns at once rather than when the
## recorded frame says so. Kicks, catches and so on are still shown as recorded.
func show_steered_pose(pose: int, delta: float) -> void:
	_render.animator.unpack(pose)
	_render.animator.run_on(self, delta)


## Be seen to take a knock along `push`, up to 1 hard, and to stagger from it if `staggers`. Only how they are
## drawn changes.
func rock(push: Vector2, strength: float, staggers: bool) -> void:
	_render.rock(push, strength)
	if staggers:
		_render.animator.stagger(facing.dot(push) >= 0.0)


## What is going on with this player, as MatchSnapshot.Mark bits.
func marks() -> int:
	var out := roundi(clampf(leap_left / LEAP_TIME, 0.0, 1.0) * MatchSnapshot.LEAP_STEPS) * MatchSnapshot.Mark.LEAP
	out |= ring_phase * MatchSnapshot.Mark.RING
	for mark: Array in [[MatchSnapshot.Mark.STUNNED, _stun_timer > 0.0], [MatchSnapshot.Mark.JOCKEYING, _jockeying or is_shielding()],
			[MatchSnapshot.Mark.TACKLE_SPENT, _tackle_cd > 0.0], [MatchSnapshot.Mark.WINDING_UP, tackle_windup > 0.0],
			[MatchSnapshot.Mark.CATCH_ON, catch_on], [MatchSnapshot.Mark.CALLING, calling > 0.0],
			[MatchSnapshot.Mark.OPEN, is_open], [MatchSnapshot.Mark.DOWN, is_down()],
			[MatchSnapshot.Mark.RUNNING, run_is_shown()]]:
		if mark[1]:
			out |= mark[0]
	return out


## Look as the marks say. For a puppet.
func show_marks(bits: int) -> void:
	_stun_timer   = float(bits & MatchSnapshot.Mark.STUNNED != 0)
	_jockeying    = bits & MatchSnapshot.Mark.JOCKEYING != 0 and not is_carrying
	_shielding    = bits & MatchSnapshot.Mark.JOCKEYING != 0 and is_carrying
	_tackle_cd    = float(bits & MatchSnapshot.Mark.TACKLE_SPENT != 0)
	tackle_windup = float(bits & MatchSnapshot.Mark.WINDING_UP != 0)
	catch_on      = bits & MatchSnapshot.Mark.CATCH_ON != 0
	calling       = float(bits & MatchSnapshot.Mark.CALLING != 0)
	is_open       = bits & MatchSnapshot.Mark.OPEN != 0
	_shows_run    = bits & MatchSnapshot.Mark.RUNNING != 0
	_down_time    = float(bits & MatchSnapshot.Mark.DOWN != 0)
	leap_left     = (bits / MatchSnapshot.Mark.LEAP & MatchSnapshot.LEAP_STEPS) * LEAP_TIME / MatchSnapshot.LEAP_STEPS
	ring_phase    = mini(bits / MatchSnapshot.Mark.RING & 7, TackleRules.Phase.size() - 1) as TackleRules.Phase


## Be moved as `seat` says. For a puppet steered from this computer, before foretell().
func take_state(seat: MatchSnapshot.Seat) -> void:
	global_position = seat.position
	velocity    = seat.velocity
	facing      = seat.facing
	stamina     = seat.stamina
	_dash_time  = seat.dash_time
	_dash_speed = seat.dash_speed
	_dash_dir   = seat.dash_dir
	_solo_slow  = seat.solo_slow
