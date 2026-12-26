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
## 64 gives even teams about 25 points each, as MatchRunner does.
const ATTACKS_PER_TEAM := 64
## Game-minutes the match spans, for stamping events on a timeline (GAA = 2 × 35).
const MATCH_MINUTES := 70

# ── Chance model (probabilities; *_DOM terms scale with squad dominance) ──────────
## Base chance an attack becomes a shot, and how much a dominant side adds/loses.
const BASE_SHOT_CHANCE := 0.55
const DOM_SHOT_SWING   := 0.62
## Of shots taken, the share gone for goal rather than a point (the rest are points).
const GOAL_ATTEMPT_RATE := 0.14
## Base conversion of a point attempt / a goal attempt, plus the dominance swing.
const POINT_CONVERSION := 0.62
const GOAL_CONVERSION  := 0.38
const DOM_CONVERSION_SWING := 0.50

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
##   {home_score:{goals,points}, away_score:{goals,points}, events:[…]}
## where each event is {minute:int, team:int, type:String, scorer:String}. Matches
## the shape the played match reports (see match_scene._build_result).
static func simulate(home: ClubData, away: ClubData, seed: int = 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	var home_str := _team_strength(home)
	var away_str := _team_strength(away)

	var home_score := {"goals": 0, "points": 0}
	var away_score := {"goals": 0, "points": 0}
	var events: Array = []

	# Interleave both teams' attacks across the match so the event timeline reads in
	# chronological order. Each loop is one attack per side.
	for i in ATTACKS_PER_TEAM:
		_resolve_attack(0, home, home_str, away_str, i, home_score, events, rng)
		_resolve_attack(1, away, away_str, home_str, i, away_score, events, rng)

	return {
		"home_score": home_score,
		"away_score": away_score,
		"events": events,
	}


## Resolve a single attack by `team` (0 home / 1 away) and fold any score into
## `score` and the `events` timeline. `att_str` / `def_str` are the attacking and
## defending team strengths; `attack_index` stamps the event minute.
static func _resolve_attack(team: int, club: ClubData, att_str: Dictionary,
		def_str: Dictionary, attack_index: int, score: Dictionary,
		events: Array, rng: RandomNumberGenerator) -> void:
	# Dominance: the attack/midfield of the team in possession measured against the
	# opponent's defence/midfield. 0.5 = evenly matched.
	var att := float(att_str["attack"]) * 0.6 + float(att_str["midfield"]) * 0.4
	var def := float(def_str["defense"]) * 0.6 + float(def_str["midfield"]) * 0.4
	var dominance := att / (att + def) if att + def > 0.0 else 0.5
	var edge := dominance - 0.5

	var shot_chance := clampf(BASE_SHOT_CHANCE + edge * DOM_SHOT_SWING, 0.15, 0.95)
	if rng.randf() >= shot_chance:
		return   # the attack broke down before a shot

	var minute := int(float(attack_index) / float(ATTACKS_PER_TEAM) * MATCH_MINUTES) + 1
	var going_for_goal := rng.randf() < GOAL_ATTEMPT_RATE
	if going_for_goal:
		var goal_conv := clampf(GOAL_CONVERSION + edge * DOM_CONVERSION_SWING, 0.05, 0.95)
		if rng.randf() < goal_conv:
			score["goals"] += 1
			events.append(_score_event(minute, team, "goal", club, rng))
		else:
			events.append({"minute": minute, "team": team, "type": "wide", "scorer": ""})
	else:
		var point_conv := clampf(POINT_CONVERSION + edge * DOM_CONVERSION_SWING, 0.10, 0.98)
		if rng.randf() < point_conv:
			score["points"] += 1
			events.append(_score_event(minute, team, "point", club, rng))
		else:
			events.append({"minute": minute, "team": team, "type": "wide", "scorer": ""})


## Build a scoring event, crediting a likely scorer drawn from the squad.
static func _score_event(minute: int, team: int, type: String, club: ClubData,
		rng: RandomNumberGenerator) -> Dictionary:
	return {
		"minute": minute,
		"team":   team,
		"type":   type,
		"scorer": _pick_scorer(club, rng),
	}


## Pick who scored: forwards and midfielders weighted by their shooting, so a club's
## sharpshooters get most of the tally. Returns a display string ("name" or "#n").
## Falls back to a generic label when the squad has no usable scorers.
static func _pick_scorer(club: ClubData, rng: RandomNumberGenerator) -> String:
	if club == null or club.squad.is_empty():
		return "Unknown"
	var weights: Array[float] = []
	var total := 0.0
	for p in club.squad:
		var pd := p as PlayerData
		var w := 0.0
		if pd != null:
			match pd.position:
				"FWD": w = float(pd.shooting) + 10.0
				"MID": w = float(pd.shooting) * 0.6 + 5.0
				"DEF": w = float(pd.shooting) * 0.15
				_:     w = 0.0   # keepers effectively never score from play
		weights.append(maxf(w, 0.0))
		total += weights[weights.size() - 1]
	if total <= 0.0:
		return "Unknown"
	var roll := rng.randf() * total
	for i in club.squad.size():
		roll -= weights[i]
		if roll <= 0.0:
			return _scorer_name(club.squad[i] as PlayerData, i)
	return _scorer_name(club.squad[club.squad.size() - 1] as PlayerData, club.squad.size() - 1)


## A scorer's label: their display name if set, else a jersey number (squad index + 1,
## matching how the live match numbers players).
static func _scorer_name(pd: PlayerData, index: int) -> String:
	if pd != null and not pd.display_name.is_empty():
		return pd.display_name
	return "#%d" % (index + 1)


## Roll the starting fifteen up into {attack, defense, midfield} ratings (each 0–100), each
## player rated in the place they are picked. A line with nobody in it defaults to 50, so any
## squad still produces a sane match.
static func _team_strength(club: ClubData) -> Dictionary:
	var fwd: Array[float] = []
	var def: Array[float] = []
	var mid: Array[float] = []
	if club != null:
		for i in mini(club.squad.size(), SquadRules.STARTERS):
			var pd := club.squad[i]
			if pd == null:
				continue
			var factor := SquadLife.match_factor(pd)
			match SquadRules.LINE_UP[i]:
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
