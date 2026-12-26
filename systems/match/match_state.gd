class_name MatchState
extends RefCounted
## MatchState — the whole match as pure, node-free data (the state half of the headless
## sim). It mirrors what the live match keeps on its AIPlayer/Ball nodes — every player's
## pose, possession and timers (SimPlayer), the ball (SimBall), the score and the clock —
## but holds none of it on nodes, so MatchEngine.simulate() can step a full match without
## a scene tree.
##
## The decision *logic* lives elsewhere and is shared with the played match: AIBrain
## (on-ball geometry), Referee (rules) and BallPhysics (ball flight). MatchRunner reads
## and mutates this struct each tick; this file only holds the data and the cheap
## perception accessors (roster slices, opponent/teammate position lists) those callers need.
##
## Determinism: every random draw in the sim comes from `rng` (seeded from the fixture
## seed in create()), so the same (home, away, seed) yields identical output — the rule
## that makes a future server/client split safe (see CLAUDE.md).

# ── Formation (mirrors match_scene's _TEAM_*_POSITIONS) ───────────────────────────
# Kept here so the sim can lay out a kick-off shape without a scene. The played match
# owns its own copy in match_scene.gd (with the human-seat slot logic); these must stay
# in step with it — they describe the same 15-man formation.
const TEAM_A_POSITIONS: Array = [
	Vector2(-820.0,    0.0),   # GK
	Vector2(-630.0, -220.0),   # Full back L
	Vector2(-630.0,    0.0),   # Full back C
	Vector2(-630.0,  220.0),   # Full back R
	Vector2(-375.0, -275.0),   # Half back L
	Vector2(-375.0,    0.0),   # Half back C
	Vector2(-375.0,  275.0),   # Half back R
	Vector2(-105.0, -140.0),   # Midfielder L
	Vector2(-105.0,  140.0),   # Midfielder R
	Vector2( 205.0, -275.0),   # Half forward L
	Vector2( 205.0,    0.0),   # Half forward C
	Vector2( 205.0,  275.0),   # Half forward R
	Vector2( 490.0, -180.0),   # Full forward L
	Vector2( 490.0,    0.0),   # Full forward C
	Vector2( 490.0,  180.0),   # Full forward R
]
const TEAM_B_POSITIONS: Array = [
	Vector2( 820.0,    0.0),
	Vector2( 630.0, -220.0),
	Vector2( 630.0,    0.0),
	Vector2( 630.0,  220.0),
	Vector2( 375.0, -275.0),
	Vector2( 375.0,    0.0),
	Vector2( 375.0,  275.0),
	Vector2( 105.0, -140.0),
	Vector2( 105.0,  140.0),
	Vector2(-205.0, -275.0),
	Vector2(-205.0,    0.0),
	Vector2(-205.0,  275.0),
	Vector2(-490.0, -180.0),
	Vector2(-490.0,    0.0),
	Vector2(-490.0,  180.0),
]
## Backs/midfielders (roster index) ↔ the opposing forward/mid they man-mark. Forwards
## and the keeper hold a zone. Mirrors match_scene._MARK_MIRROR.
const MARK_MIRROR := {1: 12, 2: 13, 3: 14, 4: 9, 5: 10, 6: 11, 7: 7, 8: 8}


# ── State ─────────────────────────────────────────────────────────────────────────
var players: Array[SimPlayer] = []   # all 30 (team_a then team_b)
var team_a: Array[SimPlayer] = []
var team_b: Array[SimPlayer] = []
var ball: SimBall = SimBall.new()
var tactics_a: TacticsData = null
var tactics_b: TacticsData = null

var home_goals := 0
var home_points := 0
var away_goals := 0
var away_points := 0

var match_time := 0.0   # game-seconds elapsed this half
var half := 1

var events: Array = []

var rng := RandomNumberGenerator.new()
var match_seed := 0

# Per-tick perception cache. The opponent/teammate position lists AIBrain reads are the
# same for every player on a team within a tick, so they are built once per tick by
# refresh_perception() (MatchRunner calls it at the top of each tick) instead of being
# rebuilt on every accessor call — the dominant cost when the sim was profiled. Indexed
# by team: _team_pos[t] is all of team t's positions, _team_pos_out[t] excludes the keeper.
var _team_pos: Array = [[], []]
var _team_pos_out: Array = [[], []]


## Build a fresh kick-off state for `home` v `away` with the given deterministic seed:
## spawn both 15-man teams in formation, resolve squads (placeholder-padded like the
## live match), wire man-marking and seed the RNG.
static func create(home: ClubData, away: ClubData, seed: int = 0) -> MatchState:
	var st := MatchState.new()
	st.match_seed = seed
	st.rng.seed = seed
	st.tactics_a = _resolve_tactics(home)
	st.tactics_b = _resolve_tactics(away)
	st._spawn_team(0, TEAM_A_POSITIONS, st.team_a, _resolve_squad(home, 0))
	st._spawn_team(1, TEAM_B_POSITIONS, st.team_b, _resolve_squad(away, 1))
	st.players.assign(st.team_a + st.team_b)
	st._assign_marks()
	st.ball.pos = Vector2.ZERO          # thrown in at centre for the opening contest
	st.ball.last_touch_team = -1
	return st


func _spawn_team(team_id: int, positions: Array, roster_out: Array[SimPlayer], squad: Array) -> void:
	for i in positions.size():
		var p := SimPlayer.new()
		p.team = team_id
		p.jersey = i + 1
		p.is_keeper = i == 0
		p.data = squad[i] if i < squad.size() else null
		p.pos = positions[i]
		p.home_position = positions[i]
		p.stuck_anchor = positions[i]
		if team_id == 0:
			p.goal_centre = Vector2(PitchGeometry.HALF_LENGTH, 0.0)
			p.attack_dir = Vector2.RIGHT
			p.facing = Vector2.RIGHT
		else:
			p.goal_centre = Vector2(-PitchGeometry.HALF_LENGTH, 0.0)
			p.attack_dir = Vector2.LEFT
			p.facing = Vector2.LEFT
		roster_out.append(p)


func _assign_marks() -> void:
	for i in MARK_MIRROR:
		var j: int = MARK_MIRROR[i]
		team_a[i].mark_target = team_b[j]
		team_b[i].mark_target = team_a[j]


## The club's own tactics, or the baseline default.
static func _resolve_tactics(club: ClubData) -> TacticsData:
	return club.tactics if club != null and club.tactics != null else TacticsData.new()


## Build a 15-man squad indexed to the formation (0 GK, 1–6 backs, 7–8 mid, 9–14 fwd),
## padding a thin/absent club squad with placeholder (all-50) players — exactly as the
## live match does in match_scene._resolve_squad, so a Quick Play-style fixture still sims.
static func _resolve_squad(club: ClubData, team_id: int) -> Array:
	var src: Array = club.squad if club != null else []
	var out: Array = []
	for i in TEAM_A_POSITIONS.size():
		if i < src.size() and src[i] != null:
			out.append(src[i])
		else:
			var pd := PlayerData.new()
			pd.position = _placeholder_position(i)
			pd.display_name = "%s %d" % ["Home" if team_id == 0 else "Away", i + 1]
			out.append(pd)
	return out


static func _placeholder_position(i: int) -> String:
	if i == 0:
		return "GK"
	if i <= 6:
		return "DEF"
	if i <= 8:
		return "MID"
	return "FWD"


# ── Perception accessors (cheap reads used by MatchRunner / AIBrain) ───────────────

## Rebuild the per-tick position cache from the players' current positions. MatchRunner
## calls this once at the top of each tick; the *_positions() accessors then return the
## cached lists (a one-tick-consistent snapshot — every player perceives the same frame).
func refresh_perception() -> void:
	_team_pos[0] = _collect_positions(team_a, false)
	_team_pos[1] = _collect_positions(team_b, false)
	_team_pos_out[0] = _collect_positions(team_a, true)
	_team_pos_out[1] = _collect_positions(team_b, true)


func _collect_positions(team_roster: Array[SimPlayer], outfield_only: bool) -> Array:
	var out: Array = []
	for p in team_roster:
		if outfield_only and p.is_keeper:
			continue
		out.append(p.pos)
	return out


## The 15-man roster for `team`.
func roster(team: int) -> Array[SimPlayer]:
	return team_a if team == 0 else team_b


## Everyone on `p`'s team (including `p`).
func teammates_of(p: SimPlayer) -> Array[SimPlayer]:
	return roster(p.team)


## Everyone on the team opposing `p`.
func enemies_of(p: SimPlayer) -> Array[SimPlayer]:
	return roster(Referee.other_team(p.team))


## Positions of every opponent of `p` — the perception AIBrain reads (cached per tick).
func enemy_positions(p: SimPlayer) -> Array:
	return _team_pos[Referee.other_team(p.team)]


## Positions of every outfield opponent of `p` (keeper excluded) — for the shot-lane check.
func outfield_enemy_positions(p: SimPlayer) -> Array:
	return _team_pos_out[Referee.other_team(p.team)]


## Positions of every team-mate of `p` (including `p`; separation skips it by distance).
func teammate_positions(p: SimPlayer) -> Array:
	return _team_pos[p.team]


## The opposing keeper for `p`, or null.
func enemy_keeper(p: SimPlayer) -> SimPlayer:
	for e in enemies_of(p):
		if e.is_keeper:
			return e
	return null


## Whoever is carrying the ball, or null if it is loose.
func current_carrier() -> SimPlayer:
	return ball.carrier


## The carrier on `team`, if any.
func team_carrier(team: int) -> SimPlayer:
	if ball.carrier != null and ball.carrier.team == team:
		return ball.carrier
	return null


## This team's behaviour profile.
func tactics_for(team: int) -> TacticsData:
	return tactics_a if team == 0 else tactics_b
