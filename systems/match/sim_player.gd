class_name SimPlayer
extends RefCounted
## SimPlayer — one player's live state as pure, node-free data: the headless mirror of an
## AIPlayer node (see scenes/match/ai_player.gd). It holds the same pose, possession and
## timer fields the live match keeps on its nodes, but on a plain object, so the sim can
## run a full match without a scene tree. Plain data only — the per-tick behaviour that
## reads and writes it lives in MatchRunner, exactly as AIPlayer's logic does for the node.

var team: int = 0            # 0 = home (attacks +x), 1 = away (attacks −x)
var jersey: int = 0          # 1 = GK … 15 = full forward
var is_keeper := false
var data: PlayerData = null  # attributes (pace/shooting/tackling/stamina); null = treat as 50
var ability := 1.0           # attributes are multiplied by this: tiredness, form and mood (see MatchSquad)
var stats: PlayerMatchStats = null   # what they have done so far (see MatchRecorder)
var index: int = 0           # position in MatchState.players
var mark_target: SimPlayer = null   # opponent this player man-marks, or null (holds a zone)

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := Vector2.RIGHT
var home_position := Vector2.ZERO
var brief := PlayerBrief.new()   # what their place in the team asks of them (see Formation)
var target := Vector2.ZERO   # off-ball destination, re-picked every MatchRunner.THINK_INTERVAL ticks
var has_target := false

var is_carrying := false
var is_ball_chaser := false
var half_order := 0             # mirrors AIPlayer.half_order
var is_press_support := false
var steps_taken := 0.0
var has_bounced := false
var carry_timer := 0.0
var pressured_for := 0.0
var weighed_two := false     # mirrors AIPlayer._weighed_two
var bold := -1.0             # … and _bold
var is_through := false      # … and _ai_is_through
var weighed_long := false    # … and _weighed_long
var solo_slow := 0.0
var stamina := 1.0

## The kick being charged: its kind (see KickForecast), empty for none, who a pass is for,
## the power it is charging to and the seconds spent so far.
var kick: StringName = &""
var kick_target: SimPlayer = null
var kick_power := 0.0
var kick_time := 0.0

var stun_timer := 0.0
var fumble_time := 0.0       # >0 after losing a contest for a high ball: can't gather it
var is_hurt := false         # mirrors AIPlayer.is_hurt
var goes_up := false         # mirrors AIPlayer.goes_up
var block_time := 0.0        # mirrors AIPlayer.block_time
var down_time := 0.0         # >0 while a keeper is on the ground after a dive
var shot_seen := 0.0         # keeper: seconds the current shot on target has been in flight
var tackle_cd := 0.0
var tackle_immunity := 0.0
var engage_time := 0.0
var pass_cd := 0.0
## This shot goes low whoever is in the way (AIBrain.shoots_through).
var shoots_through := false
var in_close := false        # mirrors AIPlayer._in_close

var stuck_timer := 0.0
var stuck_anchor := Vector2.ZERO

## The run they are on with a team-mate, and seconds until their team may call for another.
var link := LinkPlay.new()
var call_wait := 0.0

var dash_time := 0.0
var dash_cd := 0.0
var dash_dir := Vector2.RIGHT
var dash_mult := 1.0         # how fast they dash, for their pace and build

## Goal centre this player attacks and the unit attack direction (set on spawn).
var goal_centre := Vector2.ZERO
var attack_dir := Vector2.RIGHT


## Stop charging a kick. Clearing the target also avoids leaving two players holding references
## to each other, which would never be freed.
func cancel_kick() -> void:
	kick = &""
	kick_target = null
