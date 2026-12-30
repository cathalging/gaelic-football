class_name MatchSquad
extends RefCounted
## MatchSquad — one team for the length of a match: who is on the pitch, who can come on, how
## tired they are and the tactics in use. The played match and MatchRunner each keep two.
##
## The manager's orders are ManagerDecisions. New tactics count at once; substitutions and
## switches wait for the next time the ball is dead. Nothing here changes the club itself, so its
## line-up and tactics are the same again after the match.

## Two player ids: who goes off, and who comes on.
const SUBSTITUTE := "substitute"
## Two player ids on the pitch, who take each other's place.
const SWITCH_PLACES := "switch_places"
## The place of a waiting change in `waiting`, to call it off.
const CANCEL_CHANGE := "cancel_change"

## 1 to leave substitutions to the assistant, or 0.
const SET_ASSISTANT := "set_assistant"
## A place in HalfTimeTalk.TALKS, once a match from half time on.
const HALF_TIME_TALK := "half_time_talk"

const MAX_SUBS := 5
const BENCH_SIZE := 11
## Ability lost for each point of energy spent in this match, on top of what SquadLife takes for
## starting it tired. A whole match costs an average player about twelve points in a hundred.
const TIRING := 0.004
const FULL_MATCH := 60.0
## How much of the difference between the two teams' ratings is taken away. Every bit of quality helps every player
## at once, so without this a team much the better wins by 30 points. It leaves the differences between players
## of one team, which is what people feel, and changes nothing for teams that are level.
const EVENED_OUT := 0.5
# What each second of patience given up, sending a second player in, each extra runner and each px of
# tracking back add to effort().
const PRESS_EFFORT := 0.15
const SWARM_EFFORT := 0.11
const RUN_EFFORT := 0.08
const TRACK_EFFORT := 0.0003

## The minutes from which an assistant will have made this many changes, and the same for extra time.
const ASSISTANT_SUBS_FROM: Array[int] = [38, 43, 47, 51, 55]
const ASSISTANT_EXTRA_FROM: Array[int] = [60, 66, 71]

var team := 0
var tactics: TacticsData = null
## By place in the line-up.
var players: Array[PlayerData] = []
var stats: Array[PlayerMatchStats] = []
## Who can still come on. Someone who went off can't come back.
var bench: Array[PlayerData] = []
var subs_left := MAX_SUBS
## Changes for the next time the ball is dead.
var waiting: Array[ManagerDecision] = []
## Everything the manager ordered that was carried out or is waiting.
var orders: Array[ManagerDecision] = []
## An assistant makes the substitutions, for AI teams and for a manager who leaves it to them.
var has_assistant := true
## The computer runs the team, so it changes with the score near the end (see LateGame).
var reacts := false
var stance := LateGame.Stance.USUAL
## What everybody's attributes are multiplied by on the field, to bring the teams closer. See even_out().
var level := 1.0
## Named tactics the manager can switch to.
var saved_tactics: Array[TacticsData] = []
## Points ahead at half time, and rating points better than the other team. See reach_half_time().
var half_time := Vector2i.ZERO
## What the manager said then, or -1.
var talk := -1

var _can_talk := false
var _lift := 0                          # what the talk did, in percent
var _subs_made := 0
var _made_by_full_time := -1   # -1 until extra time starts
var _since: Array[float] = []           # the minute each place's player came on
var _shirts: Dictionary[PlayerData, int] = {}
## [minute, effort()] from each minute that the way they play changed.
var _efforts: Array[Vector2] = []
var _tires := false                     # only in a career: exhibition players never tire


## `starters` are the fifteen who line out, made up with placeholders if the club is short.
static func of(club: ClubData, for_team: int, starters: Array) -> MatchSquad:
	var out := MatchSquad.new()
	out.team = for_team
	out.players.assign(starters)
	out.tactics = TacticsData.new()
	for i in out.players.size():
		out._shirts[out.players[i]] = i + 1
		out._since.append(0.0)
	if club == null:
		return out
	if club.tactics != null:
		out.tactics = TacticsEdits.copy(club.tactics)
	out._efforts = [Vector2(0.0, effort(out.tactics))]
	out.saved_tactics = club.saved_tactics
	out._tires = club.id > 0
	out.bench = bench_of(club)
	for i in out.bench.size():
		out._shirts[out.bench[i]] = SquadRules.STARTERS + i + 1
	return out


## The substitutes a club would name today.
static func bench_of(club: ClubData) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in range(SquadRules.STARTERS, club.squad.size()):
		var p := club.squad[i]
		if p != null and p.id != 0 and SquadLife.is_available(p) and out.size() < BENCH_SIZE:
			out.append(p)
	return out


## Bring two teams about to play each other closer, both as far. From who starts, so that whatever is done
## during the match counts in full.
static func even_out(home: MatchSquad, away: MatchSquad) -> void:
	var gap := (home._rating() - away._rating()) * EVENED_OUT / 2.0
	home.level = 1.0 - gap / maxf(home._rating(), 1.0)
	away.level = 1.0 + gap / maxf(away._rating(), 1.0)


## Put the starting fifteen in the report.
func line_out(recorder: MatchRecorder) -> void:
	var roles := Formation.roles_of(tactics)
	for i in players.size():
		stats.append(recorder.add_player(team, roles[i], _shirts[players[i]], players[i]))


## Extra time has substitutions of its own.
func start_extra_time() -> void:
	_made_by_full_time = _subs_made
	subs_left = MatchEnding.EXTRA_SUBS


## It is half time, `lead` points ahead: the manager can talk to the team from now on.
func reach_half_time(lead: int, other: MatchSquad) -> void:
	half_time = Vector2i(lead, _rating() - other._rating())
	_can_talk = _tires   # it changes nothing in an exhibition


func can_talk() -> bool:
	return _can_talk and talk == -1


## The average of the players on the field, each in their place.
func _rating() -> int:
	var roles := Formation.roles_of(tactics)
	var sum := 0.0
	for i in players.size():
		sum += SquadRules.rating(players[i], roles[i])
	return roundi(sum / players.size())


func _hear(what: int) -> void:
	talk = what
	_lift = HalfTimeTalk.reaction(talk, half_time.x, half_time.y)[0]


func shirt_of(p: PlayerData) -> int:
	return _shirts.get(p, 0)


# ── Orders ────────────────────────────────────────────────────────────────────

## Take an order at `minute`. Returns false, with nothing changed, if it isn't allowed.
func order(d: ManagerDecision, minute: int) -> bool:
	if not _take(d):
		return false
	d.minute = minute
	orders.append(d)
	_efforts.append(Vector2(minute, effort(tactics_now())))
	return true


func _take(d: ManagerDecision) -> bool:
	if d.kind in TacticsEdits.KINDS:
		return TacticsEdits.apply(tactics, d.kind, d.numbers)
	match d.kind:
		DecisionRules.USE_TACTICS:
			if d.numbers.size() != 1 or d.numbers[0] < 0 or d.numbers[0] >= saved_tactics.size():
				return false
			tactics = TacticsEdits.copy(saved_tactics[d.numbers[0]])
			return true
		SUBSTITUTE:
			if d.numbers.size() != 2 or subs_left <= _waiting_subs() \
					or _place_of(d.numbers[0]) == -1 or _on_bench(d.numbers[1]) == null \
					or _is_waiting(d.numbers[0]) or _is_waiting(d.numbers[1]):
				return false
			waiting.append(d)
			return true
		SWITCH_PLACES:
			if d.numbers.size() != 2 or d.numbers[0] == d.numbers[1] \
					or _place_of(d.numbers[0]) == -1 or _place_of(d.numbers[1]) == -1 \
					or _is_waiting(d.numbers[0]) or _is_waiting(d.numbers[1]):
				return false
			waiting.append(d)
			return true
		SET_ASSISTANT:
			if d.numbers.size() != 1 or d.numbers[0] not in [0, 1]:
				return false
			has_assistant = d.numbers[0] == 1
			return true
		HALF_TIME_TALK:
			if d.numbers.size() != 1 or not can_talk() or d.numbers[0] < 0 or d.numbers[0] >= HalfTimeTalk.TALKS.size():
				return false
			_hear(d.numbers[0])
			return true
		CANCEL_CHANGE:
			if d.numbers.size() != 1 or d.numbers[0] < 0 or d.numbers[0] >= waiting.size():
				return false
			waiting.remove_at(d.numbers[0])
			return true
	return false


## The ball is dead with the team `margin` points ahead. Returns true if that changes how it plays:
## then take up tactics_now().
func read_score(margin: int, minute: int) -> bool:
	var now := LateGame.stance(margin, LateGame.minutes_left(minute)) if reacts else LateGame.Stance.USUAL
	if now == stance:
		return false
	stance = now
	_efforts.append(Vector2(minute, effort(tactics_now())))
	return true


## The tactics with the habits of the team's style, and as the score has changed them. At a difficulty level, pass
## what Difficulty made of them.
func tactics_now(from: TacticsData = tactics) -> TacticsData:
	var has_style := reacts and from.style != TeamStyle.Kind.NONE
	if stance == LateGame.Stance.USUAL and not has_style:
		return from
	var out := from.duplicate() as TacticsData
	if has_style:
		TeamStyle.add_habits(out, players)
	LateGame.apply(out, stance)
	return out


## The ball is dead: make the changes that are waiting. Returns the places that have somebody
## new, for the match to dress and place them.
func make_changes(recorder: MatchRecorder) -> Array[int]:
	if has_assistant:
		_ask_assistant(recorder.minute)
	var changed: Array[int] = []
	for d in waiting:
		var a := _place_of(d.numbers[0])
		if d.kind == SUBSTITUTE:
			_bring_on(a, _on_bench(d.numbers[1]), recorder)
			changed.append(a)
		else:
			var b := _place_of(d.numbers[1])
			_switch(a, b)
			changed.append_array([a, b])
	waiting.clear()
	return changed


## How the team is now, for its manager's screen at another computer.
func to_data() -> Dictionary:
	return {
		"players": players.map(func(p: PlayerData) -> int: return p.id),
		"bench": bench.map(func(p: PlayerData) -> int: return p.id),
		"ratings": stats.map(func(s: PlayerMatchStats) -> float: return s.rating),
		"since": _since, "subs_left": subs_left, "assistant": has_assistant,
		"half_time": [half_time.x, half_time.y], "can_talk": _can_talk, "talk": talk,
		"waiting": waiting.map(func(d: ManagerDecision) -> Dictionary:
			return {"kind": d.kind, "numbers": d.numbers}),
		"tactics": CareerStore.pack(tactics),
	}


## Take the shape in to_data(). This one must have been made for the same club. What makes no sense
## is left as it is.
func take_data(data: Dictionary) -> void:
	var on := _players_in(data.get("players"))
	if on.size() == players.size():
		players = on
	bench = _players_in(data.get("bench"))
	for i in players.size():
		stats[i] = PlayerMatchStats.new()
		stats[i].rating = _number_in(data.get("ratings"), i)
		_since[i] = _number_in(data.get("since"), i)
	subs_left = int(_number_in([data.get("subs_left")], 0))
	has_assistant = data.get("assistant") == true
	half_time = Vector2i(int(_number_in(data.get("half_time"), 0)), int(_number_in(data.get("half_time"), 1)))
	_can_talk = data.get("can_talk") == true
	talk = clampi(int(_number_in([data.get("talk", -1)], 0)), -1, HalfTimeTalk.TALKS.size() - 1)
	waiting.clear()
	if data.get("waiting") is Array:
		for entry: Variant in data["waiting"]:
			if entry is Dictionary and entry.get("numbers") is Array:
				var d := ManagerDecision.new()
				d.kind = str(entry.get("kind"))
				for i in entry["numbers"].size():
					d.numbers.append(int(_number_in(entry["numbers"], i)))
				if d.numbers.size() == 2 and d.numbers.all(func(id: int) -> bool: return player_by_id(id) != null):
					waiting.append(d)
	var now := CareerStore.unpack(str(data.get("tactics", ""))) as TacticsData
	if now != null:
		tactics = now


func _players_in(ids: Variant) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	if ids is Array:
		for i in ids.size():
			var p := player_by_id(int(_number_in(ids, i)))
			if p != null:
				out.append(p)
	return out


static func _number_in(list: Variant, i: int) -> float:
	return list[i] if list is Array and i < list.size() and (list[i] is float or list[i] is int) else 0.0


func player_by_id(id: int) -> PlayerData:
	for p: PlayerData in _shirts:
		if p.id == id:
			return p
	return null


func _bring_on(place: int, p: PlayerData, recorder: MatchRecorder) -> void:
	bench.erase(p)
	subs_left -= 1
	_subs_made += 1
	players[place] = p
	_since[place] = recorder.minute
	stats[place] = recorder.substituted(stats[place], _shirts[p], p,
			Formation.roles_of(tactics)[place])


func _switch(a: int, b: int) -> void:
	for list: Array in [players, stats, _since]:
		var moved: Variant = list[a]
		list[a] = list[b]
		list[b] = moved


func _place_of(id: int) -> int:
	for i in players.size():
		if id != 0 and players[i].id == id:
			return i
	return -1


func _on_bench(id: int) -> PlayerData:
	for p in bench:
		if p.id == id:
			return p
	return null


func _is_waiting(id: int) -> bool:
	return waiting.any(func(d: ManagerDecision) -> bool: return id in d.numbers)


func _waiting_subs() -> int:
	return waiting.filter(func(d: ManagerDecision) -> bool: return d.kind == SUBSTITUTE).size()


# ── Tiredness ─────────────────────────────────────────────────────────────────

## Energy left (0 to 100) of the player at `place`.
func energy(place: int, minute: int) -> int:
	return clampi(roundi(players[place].condition - _spent(place, minute)), 0, 100)


## Energy left, on average, of everybody on the field.
func team_energy(minute: int) -> int:
	var total := 0
	for place in players.size():
		total += energy(place, minute)
	return roundi(float(total) / players.size())


## What their attributes are multiplied by now. 1 is their usual self.
func ability(place: int, minute: int) -> float:
	if not _tires:
		return 1.0
	return SquadLife.match_factor(players[place]) - _spent(place, minute) * TIRING + _lift * 0.01


## The same with the teams brought closer: what counts in play. Judge a team's own choices by ability().
func ability_in_play(place: int, minute: int) -> float:
	return ability(place, minute) * level


func _spent(place: int, minute: int) -> float:
	if not _tires:
		return 0.0
	var from := _since[place]
	var worked := 0.0
	for i in _efforts.size():
		var until := _efforts[i + 1].x if i + 1 < _efforts.size() else float(minute)
		worked += _efforts[i].y * maxf(minf(until, minute) - maxf(_efforts[i].x, from), 0.0)
	return SquadLife.match_drain(players[place]) * worked / FULL_MATCH


## How quickly the way a team plays tires it, where 1 is balanced: pressing sooner or in twos, sending more
## runners and bringing the forwards back all take their toll.
static func effort(t: TacticsData) -> float:
	var usual := TacticsData.new()
	return clampf(1.0 + (usual.press_patience - t.press_patience) * PRESS_EFFORT
			+ t.double_up * SWARM_EFFORT
			+ (t.runner_count - usual.runner_count) * RUN_EFFORT
			+ maxf(t.track_back, 0.0) * TRACK_EFFORT, 0.5, 2.0)


## How many rating points a change would gain, or lose, by now: a substitute for somebody on the
## field, or two who are on switching places.
func change_worth(id: int, other_id: int, minute: int) -> int:
	var roles := Formation.roles_of(tactics)
	var change := 0.0
	for swap: Vector2i in [Vector2i(id, other_id), Vector2i(other_id, id)]:
		var place := _place_of(swap.x)
		if place == -1:
			continue
		var comes_from := _place_of(swap.y)
		var fresh := ability(comes_from, minute) if comes_from != -1 \
				else SquadLife.match_factor(player_by_id(swap.y)) + _lift * 0.01 if _tires else 1.0
		change += SquadRules.rating(player_by_id(swap.y), roles[place]) * fresh \
				- SquadRules.rating(players[place], roles[place]) * ability(place, minute)
	return roundi(change)


# ── The assistant ─────────────────────────────────────────────────────────────

## Once the match is far enough on, bring on whoever improves the team most by now.
func _ask_assistant(minute: int) -> void:
	var is_extra := _made_by_full_time != -1
	var due := _made_by_full_time if is_extra else 0
	for from in (ASSISTANT_EXTRA_FROM if is_extra else ASSISTANT_SUBS_FROM):
		due += int(minute >= from)
	while subs_left > _waiting_subs() and _subs_made + _waiting_subs() < due:
		var d := _best_change(minute)
		if d == null:
			return
		d.minute = minute
		waiting.append(d)


func _best_change(minute: int) -> ManagerDecision:
	var roles := Formation.roles_of(tactics)
	var best_gain := 0.0
	var best: Array[int] = []
	for i in range(1, players.size()):
		if _is_waiting(players[i].id):
			continue
		var now := SquadRules.rating(players[i], roles[i]) * ability(i, minute)
		for p in bench:
			if p.position != roles[i] or _is_waiting(p.id):
				continue
			var gain := SquadRules.rating_today(p, roles[i]) - now \
					+ (p.trust - players[i].trust) * SquadRules.TRUST_WORTH
			if gain > best_gain:
				best_gain = gain
				best = [players[i].id, p.id]
	if best.is_empty():
		return null
	var d := ManagerDecision.new()
	d.kind = SUBSTITUTE
	d.numbers = best
	return d
