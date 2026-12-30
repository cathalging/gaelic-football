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

# ── State ─────────────────────────────────────────────────────────────────────────
var players: Array[SimPlayer] = []   # everyone on the pitch (team_a then team_b)
var team_a: Array[SimPlayer] = []
var team_b: Array[SimPlayer] = []
## All fifteen of each team by place, those sent off or in the sin bin too.
var everyone: Array[Array] = [[], []]
var ball: SimBall = SimBall.new()
var squads: Array[MatchSquad] = []   # home, away
var tactics_a: TacticsData = null
var tactics_b: TacticsData = null

var home_goals := 0
var home_points := 0
var away_goals := 0
var away_points := 0

var match_time := 0.0   # game-seconds elapsed this half
var half := 1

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
	st.squads = [MatchSquad.of(home, 0, _resolve_squad(home, 0)),
			MatchSquad.of(away, 1, _resolve_squad(away, 1))]
	MatchSquad.even_out(st.squads[0], st.squads[1])
	st.tactics_a = st.squads[0].tactics
	st.tactics_b = st.squads[1].tactics
	st._spawn_team(0, st.team_a)
	st._spawn_team(1, st.team_b)
	st.everyone = [st.team_a.duplicate(), st.team_b.duplicate()]
	st.line_up()
	st.take_up_tactics()
	for p in st.players:
		p.pos = p.home_position
		p.stuck_anchor = p.home_position
	st.ball.pos = Vector2.ZERO          # thrown in at centre for the opening contest
	st.ball.last_touch_team = -1
	return st


func _spawn_team(team_id: int, roster_out: Array[SimPlayer]) -> void:
	for i in Formation.SIZE:
		var p := SimPlayer.new()
		p.team = team_id
		p.jersey = i + 1
		p.is_keeper = i == 0
		p.data = squads[team_id].players[i]
		if team_id == 0:
			p.goal_centre = Vector2(PitchGeometry.HALF_LENGTH, 0.0)
			p.attack_dir = Vector2.RIGHT
			p.facing = Vector2.RIGHT
		else:
			p.goal_centre = Vector2(-PitchGeometry.HALF_LENGTH, 0.0)
			p.attack_dir = Vector2.LEFT
			p.facing = Vector2.LEFT
		roster_out.append(p)


## Leave out of the teams whoever is off the pitch.
func line_up() -> void:
	for team in 2:
		var on := roster(team)
		on.clear()
		for i in Formation.SIZE:
			if squads[team].is_on(i):
				on.append(everyone[team][i])
	players.assign(team_a + team_b)
	for i in players.size():
		players[i].index = i


## The one an opponent lines out against, or null if they are off the pitch.
func opponent_of(p: SimPlayer) -> SimPlayer:
	var team := Referee.other_team(p.team)
	return everyone[team][p.brief.opponent - 1] if squads[team].is_on(p.brief.opponent - 1) else null


## Give everyone their place and their man from the two teams' tactics.
func take_up_tactics() -> void:
	var briefs := Formation.briefs(tactics_a, tactics_b, [squads[0].empty_places(), squads[1].empty_places()])
	for p: SimPlayer in everyone[0] + everyone[1]:
		p.brief = briefs[p.team][p.jersey - 1]
		p.home_position = p.brief.home
		p.mark_target = opponent_of(p) if p.brief.marks else null


## Build a 15-man squad indexed to the formation (0 GK, 1–6 backs, 7–8 mid, 9–14 fwd),
## padding a thin/absent club squad with placeholder (all-50) players — exactly as the
## live match does in match_scene._resolve_squad, so a Quick Play-style fixture still sims.
static func _resolve_squad(club: ClubData, team_id: int) -> Array:
	var src: Array = club.squad if club != null else []
	var out: Array = []
	for i in Formation.SIZE:
		if i < src.size() and src[i] != null:
			out.append(src[i])
		else:
			var pd := PlayerData.new()
			pd.position = _placeholder_position(i)
			pd.foot = PlayerFactory.foot_of(i + 1)
			pd.jump = PlayerFactory.jump_of(i + 1)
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


## Those of `team` who are on the pitch, the keeper first.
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
