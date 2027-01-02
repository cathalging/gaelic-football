extends Resource
class_name TacticsData
## A team's behaviour profile — the tunable knobs that shape how its AI plays.
## Pure data, no behaviour (see CLAUDE.md "Data is Resources").
##
## The defaults favour visible attacking movement — multiple runners, a stretched
## support shape and lead passes into space — while leaving room for career teams to
## differ. Career mode will later hand each club its own profile (high press vs sit deep,
## direct vs patient, etc.); the match scene assigns one per team on spawn and the
## AI reads every tactical decision from it instead of from baked-in constants.
##
## Kept JSON-serialisable (primitives only) so it round-trips through a career save
## and, eventually, network sync.

## What the manager calls it, when it is one of the tactics they have saved.
@export var title: String = ""
## The TeamStyle.Kind a computer's team plays in. 0 = none, which is every team a person has set up.
@export var style: int = 0

# ── Formation ─────────────────────────────────────────────────────────────────
## Where each of the fifteen lines out, in the order of the line-up, for a team attacking to
## the right (see Formation). Empty means the traditional formation.
@export var positions: Array[Vector2] = []
## A Formation.Duty for each of them. Empty means all balanced.
@export var duties: Array[int] = []

# ── Defensive shape & pressing ────────────────────────────────────────────────
## An opponent closer to the carrier than this (px) counts as pressure — the
## carrier then looks for a pass. Lower = the team lets you carry before reacting.
@export var press_trigger_distance: float = 95.0
## Seconds a carrier stays under pressure before looking to pass. Higher = a calmer team
## that gives an opponent time to get a tackle in.
@export_range(0.0, 2.0, 0.05) var composure: float = 0.1
## How far goalside of his man a marker stands (px). Higher = tighter, riskier
## marking that follows the man further from goal.
@export var mark_goalside: float = 55.0
## How far goalside a marker stands when the ball is a long way off (px). They close from
## this to `mark_goalside` as the ball comes near. Higher = more time for a receiver.
@export var mark_goalside_far: float = 125.0
## Seconds an opponent can hold the ball before the presser moves in to tackle. Until then
## the presser holds off at `contain_distance`. Lower = a more aggressive press.
@export_range(0.0, 3.0, 0.1) var press_patience: float = 1.1
## How far goalside of the carrier the presser waits while holding off (px).
@export var contain_distance: float = 90.0
## How far the second defender leaves their cover to go for the ball too: 0 stays goalside of
## the presser, 1 goes all the way. Wins more balls, and leaves the way open if beaten.
@export_range(0.0, 1.0, 0.05) var double_up: float = 0.0
## Defensive line height, −1 (sit very deep) … 0 (as drawn) … +1 (push right up).
## Shifts the whole defending block up or down the pitch. Reserved for the runs
## pass; harmless at 0.
@export_range(-1.0, 1.0, 0.05) var defensive_line_height: float = 0.0

# ── Attacking shape & off-the-ball runs ───────────────────────────────────────
## How far the forward lines push beyond their formation slots (px) when the team has the
## ball. They still stop short of the scoring area unless making a run (see TeamPlanner).
@export var support_distance: float = 100.0
## How far a pass leads a running forward toward goal (px) — the through-ball bias.
@export var pass_lead: float = 74.0
## Lateral spread multiplier for the attacking block (1 = as drawn).
@export_range(0.5, 1.5, 0.05) var attacking_width: float = 1.0
## How often forwards make runs: this many start, one after another, every few seconds
## (TeamPlanner.RUN_WINDOW). They take turns, so a higher number is busier, not a pack.
@export_range(0, 5, 1) var runner_count: int = 4
## Seconds after a turnover in which the side attacks before the opponent has reset.
@export_range(1.0, 5.0, 0.25) var counter_window: float = 2.75
## Directness, 0 (patient — runners come short for the ball) … 1 (direct — runners go
## in behind the defence).
@export_range(0.0, 1.0, 0.05) var directness: float = 0.5

## How much more readily than usual a carrier looks for a kick pass, −1 (hand passes whenever
## there is one) … 0 … 1 (kicks it up the pitch whenever there is somebody to kick to).
@export_range(-1.0, 1.0, 0.05) var kick_bias: float = 0.0
## How far out they take a simple point, against the usual distance (see AIBrain.easy_point_range).
## Higher = more shots from further out; lower = they work it closer first.
@export_range(0.5, 1.2, 0.01) var shot_range: float = 1.0
## How often they work one-twos and send a team-mate on a run for a long ball (see LinkPlay).
## 1 is the usual, 0 never.
@export_range(0.0, 2.0, 0.05) var link_play: float = 1.0
## Seconds of each possession spent keeping the ball before attacking. Only LateGame and
## TeamStyle set this and the next three, for teams the computer runs.
@export var hold_ball: float = 0.0
## … and only this near the goal they attack, in px. The whole pitch unless TeamStyle says otherwise.
@export var hold_within: float = 10000.0
## How much readier than usual they are to go for two points.
@export var two_appetite: float = 1.0
## 0 is the usual; at 1 they pass up every simple point to go for goal.
@export_range(0.0, 1.0, 0.05) var goal_appetite: float = 0.0
## A point is all they need, so they take it even with a goal on. Only LateGame sets it.
@export var wants_point: bool = false
## How often they kick it in on top of their target man when that is on (see LongBall), and his jersey.
## Only TeamStyle sets these two.
@export_range(0.0, 1.0, 0.05) var long_ball: float = 0.0
@export var target_man: int = 0
## Seconds of each possession in which whoever has the ball dashes into open ground. Only TeamStyle sets it.
@export var drive_for: float = 0.0

# ── Tackling and tracking back ────────────────────────────────────────────────
## How hard they go into tackles: multiplies the odds of winning the ball and raises
## the odds of a foul by more (Referee.foul_rate).
@export_range(0.5, 1.5, 0.05) var tackle_bite: float = 1.0
## How far half forwards come back without the ball (px). Below 0 all the forwards stay further up.
@export_range(-250.0, 300.0, 10.0) var track_back: float = 0.0

# ── Runs at restarts ──────────────────────────────────────────────────────────
## Share of kickouts driven long to midfield however many are free nearer.
@export_range(0.0, 1.0, 0.05) var long_kickouts: float = 0.5
## Who runs where while this team's kickouts and frees are taken (frees include 45s and
## sideline balls). Empty means the standard runs in RestartRuns.
@export var kickout_runs: Array[RestartRun] = []
@export var free_runs: Array[RestartRun] = []

# ── Movement / steering ───────────────────────────────────────────────────────
## How hard players steer around bodies in their path (1 = baseline). Higher
## arcs players further around traffic; 0 disables avoidance (they barge through).
@export_range(0.0, 2.0, 0.05) var avoidance_strength: float = 1.0
