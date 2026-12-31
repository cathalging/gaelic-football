class_name MatchSimulator
extends RefCounted
## Headless, deterministic GAA match simulator — the *simulation* half of the
## "simulate ≠ presentation" split (see CLAUDE.md). Given two ClubData squads and a
## seed it produces a result in MatchEngine's canonical shape, identical to what the
## played match scene reports, so leagues, stats and (later) multiplayer treat a
## simulated and a played fixture the same.
##
## Pure data in, pure data out: no nodes, no rendering, no input, no wall-clock time.
## Every random draw comes from a RandomNumberGenerator seeded with the fixture seed,
## so the same (home, away, seed) yields byte-identical output on every peer — the
## determinism rule that makes a future server/client split safe.
##
## The model is a lightweight possession/chance simulation (Football-Manager style):
## each team gets a run of attacks; squad attributes (read straight from PlayerData)
## set how often an attack becomes a shot and how often that shot is converted, with
## the stronger side creating and finishing more. It is intentionally simple — a
## believable scoreline and a scorer timeline, not a kick-by-kick replay. Tune via
## the constants below; share none of the live AIPlayer brain (that richer extraction
## is a separate refactor).

# ── Match shape ────────────────────────────────────────────────────────────────--
## Attacks each team mounts across the match. Drives the scoreline's overall volume;
## 26 gives even teams about 14 points each. Lower it with MatchRunner's scores.
const ATTACKS_PER_TEAM := 26
## Game-minutes the match spans, for stamping events on a timeline (two halves of 30).
const MATCH_MINUTES := 60

# ── Chance model (probabilities; *_DOM terms scale with squad dominance) ──────────
## Base chance an attack becomes a shot, and how much a dominant side adds/loses.
const BASE_SHOT_CHANCE := 0.55
const DOM_SHOT_SWING   := 0.9
## Of shots taken, the share gone for goal rather than a point (the rest are points).
const GOAL_ATTEMPT_RATE := 0.29
## … and the share gone for two points, from outside the arc.
const TWO_ATTEMPT_RATE := 0.08
## Base conversion of a point attempt / a goal attempt, plus the dominance swing.
const POINT_CONVERSION := 0.77
const GOAL_CONVERSION  := 0.50
const TWO_CONVERSION   := 0.48
## Straight red cards for each team, a match: as often as MatchRunner shows them.
const STRAIGHT_REDS := 0.02
const DOM_CONVERSION_SWING := 0.9

## What the rest of a player's game adds to their rating, on average, and how much it varies.
const OTHER_PLAY := {"GK": 1.39, "DEF": 0.43, "MID": 0.45, "FWD": 0.28}
const OTHER_PLAY_SPREAD := 0.55   # a keeper's saves are in there, and only counted afterwards

# ── Attribute weighting (how PlayerData rolls up into team ratings) ───────────────
## Position-group weightings. Each produces a 0–100 rating; a missing group defaults
## to 50 (an average team) so a club with a thin or empty squad still simulates.
const ATTACK_SHOOTING_W := 0.6
const ATTACK_PACE_W     := 0.4
const DEFENCE_TACKLING_W := 0.6
const DEFENCE_PACE_W     := 0.2
const DEFENCE_STAMINA_W  := 0.2
const MIDFIELD_PASSING_W := 0.5
const MIDFIELD_STAMINA_W := 0.3
const MIDFIELD_PACE_W    := 0.2


## Simulate the fixture and return the canonical result Dictionary:
##   {home_score:{goals,points}, away_score:{goals,points}, report:MatchReport}
## Matches the shape the played match reports (see match_scene._build_result), but the only
## things its players do are shoot and score.
static func simulate(home: ClubData, away: ClubData, seed: int = 0,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var home_str := _team_strength(home)
	var away_str := _team_strength(away)

	var home_score := {"goals": 0, "points": 0}
	var away_score := {"goals": 0, "points": 0}
	var recorder := MatchRecorder.new()
	var players: Array = [_field(recorder, 0, home), _field(recorder, 1, away)]

	var kept_out: Array[int] = [0, 0]   # goal attempts by each team that didn't go in, all counted as saves

	# Interleave both teams' attacks across the match so the event timeline reads in
	# chronological order. Each loop is one attack per side.
	var period := MatchEnding.FULL_TIME
	var attacks := ATTACKS_PER_TEAM
	var i := 0
	while i < attacks:
		_resolve_attack(home, home_str, away_str, i, home_score, recorder, players[0], kept_out, rng)
		_resolve_attack(away, away_str, home_str, i, away_score, recorder, players[1], kept_out, rng)
		i += 1
		if i == ATTACKS_PER_TEAM \
				and MatchEnding.next_period(period, _is_level(home_score, away_score), ending) != 0:
			period = MatchEnding.LAST_PERIOD
			attacks += ATTACKS_PER_TEAM * MatchEnding.EXTRA_MINUTES / MatchEnding.HALF_MINUTES
	var report := _report(recorder, home_score, away_score, MatchEnding.minutes_before(period + 1), rng)
	for team in 2:
		players[team][0].saves = kept_out[1 - team]
	_show_reds(players, seed)
	var penalties: Array[int] = []
	if MatchEnding.needs_penalties(_is_level(home_score, away_score), ending):
		var teams: Array[Array] = [_starters(home), _starters(away)]
		penalties = Shootout.between(teams, rng).play_out(teams, rng)

	return MatchEnding.note({
		"home_score": home_score,
		"away_score": away_score,
		"report": report,
	}, period, penalties)


## Now and then somebody is sent off here too, so that bans come to every club alike. It has its own random numbers,
## and is too rare to be worth a change to the score.
static func _show_reds(players: Array, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, "red cards"])
	for team in 2:
		if rng.randf() < STRAIGHT_REDS:
			players[team][rng.randi_range(1, SquadRules.STARTERS - 1)].cards.append(Referee.Card.RED)


static func _is_level(a: Dictionary, b: Dictionary) -> bool:
	return a["goals"] * 3 + a["points"] == b["goals"] * 3 + b["points"]


## The fifteen who line out, with null for a place nobody fills.
static func _starters(club: ClubData) -> Array:
	var out := club.squad.slice(0, SquadRules.STARTERS) if club != null else []
	out.resize(SquadRules.STARTERS)
	return out


## Resolve a single attack by `club` and fold any score into `score` and the report.
## `players` are the stats of its fifteen. `att_str` / `def_str` are the attacking and
## defending team strengths; `attack_index` stamps the event minute.
static func _resolve_attack(club: ClubData, att_str: Dictionary,
		def_str: Dictionary, attack_index: int, score: Dictionary,
		recorder: MatchRecorder, players: Array[PlayerMatchStats], kept_out: Array[int],
		rng: RandomNumberGenerator) -> void:
	# Dominance: the attack/midfield of the team in possession measured against the
	# opponent's defence/midfield. 0.5 = evenly matched.
	var att := float(att_str["attack"]) * 0.6 + float(att_str["midfield"]) * 0.4
	var def := float(def_str["defense"]) * 0.6 + float(def_str["midfield"]) * 0.4
	var dominance := att / (att + def) if att + def > 0.0 else 0.5
	var edge := dominance - 0.5

	var shot_chance := clampf(BASE_SHOT_CHANCE + edge * DOM_SHOT_SWING, 0.15, 0.95)
	if rng.randf() >= shot_chance:
		return   # the attack broke down before a shot

	recorder.minute = int(float(attack_index) / float(ATTACKS_PER_TEAM) * MATCH_MINUTES) + 1
	var kind := rng.randf()
	var going_for_goal := kind < GOAL_ATTEMPT_RATE
	var going_for_two := not going_for_goal and kind < GOAL_ATTEMPT_RATE + TWO_ATTEMPT_RATE
	var chance := clampf(GOAL_CONVERSION + edge * DOM_CONVERSION_SWING, 0.05, 0.95) if going_for_goal \
			else clampf((TWO_CONVERSION if going_for_two else POINT_CONVERSION) + edge * DOM_CONVERSION_SWING, 0.10, 0.98)
	var shooter := players[_pick_shooter(club, players, rng)]
	recorder.shot(shooter)
	if rng.randf() < chance:
		score["goals" if going_for_goal else "points"] += 2 if going_for_two else 1
		recorder.scored(shooter, going_for_goal, going_for_two)
	elif going_for_goal:
		kept_out[shooter.team] += 1


## Put a club's fifteen in the report.
static func _field(recorder: MatchRecorder, team: int, club: ClubData) -> Array[PlayerMatchStats]:
	var out: Array[PlayerMatchStats] = []
	var roles := SquadRules.line_up(club)
	for i in SquadRules.STARTERS:
		var p: PlayerData = club.squad[i] if club != null and i < club.squad.size() else null
		out.append(recorder.add_player(team, roles[i], i + 1, p))
	return out


## The report, with ratings. Only shots are worked out here, so the rest of what a player did
## is a roll of the dice.
static func _report(recorder: MatchRecorder, home_score: Dictionary, away_score: Dictionary,
		last_minute: int, rng: RandomNumberGenerator) -> MatchReport:
	recorder.minute = last_minute
	var report := recorder.up_to_date(home_score["goals"] * 3 + home_score["points"],
			away_score["goals"] * 3 + away_score["points"])
	for s in report.players:
		s.rating = MatchRatings.tidy(s.rating + rng.randfn(OTHER_PLAY[s.role], OTHER_PLAY_SPREAD))
	return report


## The place of whoever takes a shot: mostly forwards, and the better shooters more often.
static func _pick_shooter(club: ClubData, players: Array[PlayerMatchStats],
		rng: RandomNumberGenerator) -> int:
	var weights: Array[float] = []
	var total := 0.0
	for i in SquadRules.STARTERS:
		var p: PlayerData = club.squad[i] if club != null and i < club.squad.size() else null
		var shooting := float(p.shooting) if p != null else 50.0
		var weight := 0.0   # the goalkeeper never shoots
		match players[i].role:
			"FWD": weight = shooting + 10.0
			"MID": weight = shooting * 0.6 + 5.0
			"DEF": weight = shooting * 0.15
		weights.append(weight)
		total += weight
	var roll := rng.randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i] > 0.0:
			return i
	return SquadRules.STARTERS - 1


## Roll the starting fifteen up into {attack, defense, midfield} ratings (each 0–100), each
## player rated in the place they are picked. A line with nobody in it defaults to 50, so any
## squad still produces a sane match.
static func _team_strength(club: ClubData) -> Dictionary:
	var fwd: Array[float] = []
	var def: Array[float] = []
	var mid: Array[float] = []
	if club != null:
		var roles := SquadRules.line_up(club)
		for i in mini(club.squad.size(), SquadRules.STARTERS):
			var pd := club.squad[i]
			if pd == null:
				continue
			var factor := SquadLife.match_factor(pd)
			match roles[i]:
				"FWD":
					fwd.append((pd.shooting * ATTACK_SHOOTING_W + pd.pace * ATTACK_PACE_W) * factor)
				"MID":
					mid.append((pd.passing * MIDFIELD_PASSING_W + pd.stamina * MIDFIELD_STAMINA_W \
							+ pd.pace * MIDFIELD_PACE_W) * factor)
				_:   # the keeper counts as one more back
					def.append((pd.tackling * DEFENCE_TACKLING_W + pd.pace * DEFENCE_PACE_W \
							+ pd.stamina * DEFENCE_STAMINA_W) * factor)
	return {
		"attack":   _average(fwd),
		"defense":  _average(def),
		"midfield": _average(mid),
	}


## Mean of a float array, or 50.0 (an average rating) when empty.
static func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 50.0
	var sum := 0.0
	for v in values:
		sum += v
	return sum / float(values.size())
