class_name HighBall
extends RefCounted
## HighBall — the contest for one ball dropping out of the air, for the played match and
## MatchRunner alike. Play never slows for it.
##
## As the ball comes down a ring closes on the spot where it will land. Everyone under it gets
## one press: catch it, or punch it clear. The best timed press wins, helped by standing on the
## spot and in front of the opponent. Nothing is rolled for: the only luck is how well an AI
## times its press. A press a little off only breaks the ball loose, and one further off is a
## miss, so holding or tapping the button never pays. With no press that counts, position
## decides.
##
## Players are known by their index in the arrays passed in, home team first.

enum Grade { MISSED, TOUCH, GOOD }
enum Outcome { NONE, CATCH, PUNCH, BREAK, POSITION }

const MIN_PEAK := 24.0   # px a ball must rise to be a high one: longer kick passes, kickouts, points
const OPENS    := 0.75   # seconds before landing that the ring starts to close and a press counts
const IDEAL    := 0.14   # …and at which a press is perfect, with the ball at head height

# Seconds either side of IDEAL. A punch is easier to time, but doesn't win the ball.
const CATCH_EARLY := 0.10
const PUNCH_EARLY := 0.17
const LATE        := 0.08   # for both. The winner takes the ball once this has passed.
const TOUCH_EARLY := 0.24   # earlier than this is a miss; any press after LATE is a touch

const REACH         := AIPlayer.PICK_RADIUS + 4.0   # px from the landing spot
const CONTEST_RANGE := 60.0   # an opponent this near makes it a contest

# What position is worth, against 1.0 for a press at the very edge of its window.
const FAR_COST    := 0.8   # at the edge of REACH
const BEHIND_COST := 0.3   # with an opponent between you and the ball
const BEHIND_GAP  := 8.0   # px nearer the ball that counts as in front
const BEHIND_WIDE := 30.0  # px to the side that still does

## Standard deviation, in seconds, of an AI's timing. Difficulty scales it.
const AI_SPREAD := 0.10

const FUMBLE_TIME := 0.35    # seconds after landing before someone who pressed and lost can gather it
const BREAK_SPEED := 260.0   # px/s of a ball broken loose …
const BREAK_SKID  := 0.25    # … which nobody can gather for this long
const BREAK_SPREAD := 1.0    # radians either side of the way it was going

const PUNCH_BEHIND  := 0.3   # how much worse placed an AI must be to punch rather than catch
const PUNCH_NEAREST := 60.0  # px to a team-mate worth an AI's punch …
const PUNCH_OPEN    := 40.0  # … who has this much room

## Where the ball lands, and the way it is travelling.
var spot := Vector2.ZERO
var heading := Vector2.ZERO
var time_left := 0.0
## Seconds to wait past LATE for the press of somebody at another computer.
var patience := 0.0

var _teams: PackedInt32Array
var _ai_offsets: PackedFloat32Array   # seconds from IDEAL at which each player presses, if an AI
var _offsets: Dictionary[int, float] = {}   # player → when they pressed, from IDEAL; negative = early
var _punches: Dictionary[int, bool] = {}


## The contest for a ball that was just kicked, or null if it isn't a high one or is going out.
static func begin(pos: Vector2, velocity: Vector2, wind: Vector2, height: float, vertical_speed: float,
		teams: PackedInt32Array, rng: RandomNumberGenerator, spread_scale := 1.0) -> HighBall:
	if peak(height, vertical_speed) < MIN_PEAK:
		return null
	var landing := BallPhysics.landing_point(pos, velocity, wind, height, vertical_speed)
	if Referee.is_out(landing):
		return null
	var out := HighBall.new()
	out.spot = landing
	out.heading = velocity.normalized()
	out.time_left = BallPhysics.time_of_flight(height, vertical_speed)
	out._teams = teams
	for i in teams.size():
		out._ai_offsets.append(rng.randfn(0.0, AI_SPREAD * spread_scale))
	return out


## How high a ball in the air will still get.
static func peak(height: float, vertical_speed: float) -> float:
	var climb := maxf(vertical_speed, 0.0)
	return height + climb * climb / (2.0 * BallPhysics.GRAVITY)


## Follow the ball down.
func follow(height: float, vertical_speed: float) -> void:
	time_left = BallPhysics.time_of_flight(maxf(height, 0.0), vertical_speed)


func is_open() -> bool:
	return time_left <= OPENS


## How far the ring still has to close: 1 when it appears, 0 at the perfect moment.
func ring() -> float:
	return clampf((time_left - IDEAL) / (OPENS - IDEAL), 0.0, 1.0)


## True while a press would catch the ball cleanly.
func is_catch_on() -> bool:
	return _grade_of(IDEAL - time_left, false) == Grade.GOOD


## A player goes for the ball now. Each gets one go; returns false if it is used up or the ball
## is still too far off. `seconds_ago` is for a press that took time to arrive.
func press(player: int, punch: bool, seconds_ago := 0.0) -> bool:
	if time_left + seconds_ago > OPENS or _offsets.has(player):
		return false
	_offsets[player] = IDEAL - time_left - seconds_ago
	_punches[player] = punch
	return true


func has_pressed(player: int) -> bool:
	return _offsets.has(player)


func is_punch(player: int) -> bool:
	return _punches.get(player, false)


func grade(player: int) -> Grade:
	return _grade_of(_offsets[player], _punches[player]) if _offsets.has(player) else Grade.MISSED


## True if `player` pressed after the ball had gone by.
func was_late(player: int) -> bool:
	return _offsets.get(player, 0.0) > 0.0


## The AI players among `candidates` who go for it now. They press at a moment chosen when the
## ball was kicked, and only when there is an opponent to beat.
func ai_presses(candidates: PackedInt32Array, positions: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in candidates:
		if _offsets.has(i) or time_left > IDEAL - _ai_offsets[i] or not in_reach(positions[i]) \
				or not is_contested(_teams[i], positions):
			continue
		if press(i, _is_second_best(i, positions)):
			out.append(i)
	return out


func in_reach(pos: Vector2) -> bool:
	return pos.distance_to(spot) <= REACH


## True if an opponent of `team` is close enough to contest the ball.
func is_contested(team: int, positions: PackedVector2Array) -> bool:
	for i in positions.size():
		if _teams[i] != team and positions[i].distance_to(spot) <= CONTEST_RANGE:
			return true
	return false


## Decide it: {outcome, player}. NONE while it is undecided, and for good if the ball has
## `landed` with nobody in reach or no contest. `able` holds the players who could take the ball.
func settle(landed: bool, able: PackedInt32Array, positions: PackedVector2Array,
		rng: RandomNumberGenerator) -> Dictionary:
	if not landed and time_left > IDEAL - LATE - patience:
		return _result(Outcome.NONE, -1)
	var there: Array[int] = []
	for i in able:
		if in_reach(positions[i]):
			there.append(i)
	var best := _best(there.filter(func(i: int) -> bool: return grade(i) == Grade.GOOD), positions, rng)
	if best != -1:
		return _result(Outcome.PUNCH if _punches[best] else Outcome.CATCH, best)
	if not landed:
		return _result(Outcome.NONE, -1)
	if there.is_empty() or not is_contested(_teams[there[0]], positions):
		return _result(Outcome.NONE, -1)
	best = _best(there.filter(func(i: int) -> bool: return grade(i) == Grade.TOUCH), positions, rng)
	if best != -1:
		return _result(Outcome.BREAK, best)
	best = _best(there.filter(func(i: int) -> bool: return not _offsets.has(i)), positions, rng)
	return _result(Outcome.POSITION if best != -1 else Outcome.NONE, best)


## Which way a ball broken loose goes.
func break_direction(rng: RandomNumberGenerator) -> Vector2:
	return heading.rotated(rng.randf_range(-BREAK_SPREAD, BREAK_SPREAD))


## Where an AI at index `player` punches the ball: to the team-mate in the most room, or
## straight upfield (`attack`) if nobody is free.
func punch_target(player: int, attack: Vector2, positions: PackedVector2Array) -> Vector2:
	var farthest := BallPhysics.hand_pass_distance(1.0)
	var target := positions[player] + attack * farthest
	var most := PUNCH_OPEN
	for i in positions.size():
		var gap := positions[i].distance_to(positions[player])
		if _teams[i] != _teams[player] or gap < PUNCH_NEAREST or gap > farthest:
			continue
		var room := INF
		for j in positions.size():
			if _teams[j] != _teams[player]:
				room = minf(room, positions[j].distance_to(positions[i]))
		if room > most:
			most = room
			target = positions[i]
	return target


func _grade_of(offset: float, punch: bool) -> Grade:
	if offset < -TOUCH_EARLY:
		return Grade.MISSED
	if offset > LATE or offset < -(PUNCH_EARLY if punch else CATCH_EARLY):
		return Grade.TOUCH
	return Grade.GOOD


## The lowest cost wins, and a dead heat is a coin flip. -1 if `players` is empty.
func _best(players: Array, positions: PackedVector2Array, rng: RandomNumberGenerator) -> int:
	var best := -1
	var best_cost := INF
	for i: int in players:
		var cost := _timing_cost(i) + _position_cost(i, positions)
		var tied := best != -1 and is_equal_approx(cost, best_cost)
		if (tied and rng.randf() < 0.5) or (not tied and cost < best_cost):
			best = i
			best_cost = cost
	return best


## 0 for a perfect press, 1 at the edge of its window.
func _timing_cost(player: int) -> float:
	if not _offsets.has(player):
		return 0.0
	var offset := _offsets[player]
	if offset > 0.0:
		return offset / LATE
	return -offset / (PUNCH_EARLY if _punches[player] else CATCH_EARLY)


func _position_cost(player: int, positions: PackedVector2Array) -> float:
	var pos := positions[player]
	var cost := FAR_COST * pos.distance_to(spot) / REACH
	for i in positions.size():
		if _teams[i] == _teams[player] or not in_reach(positions[i]):
			continue
		var gap := positions[i] - pos
		if gap.dot(-heading) > BEHIND_GAP and absf(gap.cross(heading)) < BEHIND_WIDE:
			return cost + BEHIND_COST
	return cost


## True if an opponent in reach is clearly better placed, when an AI punches rather than catches.
func _is_second_best(player: int, positions: PackedVector2Array) -> bool:
	var beaten_at := _position_cost(player, positions) - PUNCH_BEHIND
	for i in positions.size():
		if _teams[i] != _teams[player] and in_reach(positions[i]) and _position_cost(i, positions) <= beaten_at:
			return true
	return false


func _result(outcome: Outcome, player: int) -> Dictionary:
	return {"outcome": outcome, "player": player}
