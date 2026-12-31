class_name HighBall
extends RefCounted
## HighBall — the contest for one ball dropping out of the air, for the played match and
## MatchRunner alike. Play never slows for it.
##
## As the ball comes down, everyone under it gets one press: catch it, or punch it clear. Each has a
## moment of their own at which it is perfect (moment()): sooner for somebody tall, with a good jump
## or in front of where the ball lands, who meets it higher up. A ring closing on a person's player
## shows theirs. The rules are few, so that people can tell why they won or lost:
## 1. A PERFECT press, shown in green, beats any other.
## 2. If both are perfect the better placed wins: on the spot, in front, tall and with a good jump. The mark
##    on the grass shows who that is (favourite()).
## 3. If neither is, the press nearer to its moment wins, wherever they stand.
## Nothing is rolled for: the only luck is how well an AI times its press. A
## press a little off only breaks the ball loose, and one further off is a miss, so holding or
## tapping the button never pays. With no press that counts, position decides.
##
## Players are known by their index in the arrays passed in, home team first.

enum Grade { MISSED, TOUCH, GOOD, PERFECT }
## What decided it, for telling somebody why they lost.
enum Reason { TIMING, IN_FRONT, NEARER, HIGHER }
enum Outcome { NONE, CATCH, PUNCH, BREAK, POSITION }

const MIN_PEAK := 24.0   # px a ball must rise to be a high one: longer kick passes, kickouts, points
const OPENS    := 0.95   # seconds before landing that the rings start to close and a press counts
const IDEAL    := 0.28   # …and at which an average player on the spot times it perfectly

# How much sooner than IDEAL somebody's moment is, in seconds. Below 0 is later.
const REACH_LEAD := 0.05    # for the tallest with the best jump
const PLACE_LEAD := 0.06    # at most, for standing where the ball passes before it lands
const SLOWEST    := 200.0   # px/s: a ball dropping straight down passes everyone at about once

# Seconds either side of a player's moment. A punch is easier to time, but doesn't win the ball.
# CATCH_EARLY + LATE is how long the ring is white. Keep it above 0.3: people take about a quarter
# of a second to react to it, so any less and waiting for the white is always too late.
const CATCH_EARLY := 0.20
const PUNCH_EARLY := 0.28
const PERFECT     := 0.07   # either side. Catch or punch, it can only be beaten by another
const LATE        := 0.16   # for both. The winner takes the ball once this has passed.
const TOUCH_EARLY := 0.40   # earlier than this is a miss; any press after LATE is a touch

const REACH         := AIPlayer.PICK_RADIUS + 4.0   # px from the landing spot
const CONTEST_RANGE := 60.0   # an opponent this near makes it a contest
## Seconds an AI must have in hand to go up for a ball kicked to an opponent who is nearer to it. Lower means more
## contests, and more long passes lost: at 0.3 a match had about 3 points fewer between the teams.
const CONTEST_SPARE := 0.5

# What position costs. It only counts between two perfect presses, or with none.
const FAR_COST    := 0.8   # at the edge of REACH
const BEHIND_COST := 0.3   # with an opponent between you and the ball
const BEHIND_GAP  := 8.0   # px nearer the ball that counts as in front
const BEHIND_WIDE := 30.0  # px to the side that still does
const REACH_WORTH := 0.25  # what being the tallest with the best jump takes off
const EVEN        := 0.08  # a difference this small shows as neither being better placed

const HEIGHT_RANGE := 1.0 / 16.0   # how far LookData.height goes either side of 1
const JUMP_RANGE   := 20.0         # … and PlayerData.jump either side of 50

## Standard deviation, in seconds, of an AI's timing. Difficulty scales it.
const AI_SPREAD := 0.18

const FUMBLE_TIME := 0.35    # seconds after landing before someone who pressed and lost can gather it
const BEATEN_TIME := 0.5     # seconds an opponent who went up for a ball somebody else caught needs to land and turn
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

## How fast the ball travels over the ground.
var speed := 0.0

var _teams: PackedInt32Array
var _reaches: PackedFloat32Array      # each player's reach_of()
var _ai_offsets: PackedFloat32Array   # seconds from their moment at which each player presses, if an AI
var _offsets: Dictionary[int, float] = {}   # player → when they pressed, from their moment; negative = early
var _punches: Dictionary[int, bool] = {}


## How high somebody gets for a ball, from -1 to 1: half of it height (LookData.height) and half
## jump (PlayerData.jump), less when tired. 0 is average.
static func reach_of(height: float, jump: float) -> float:
	return clampf((height - 1.0) / HEIGHT_RANGE, -1.0, 1.0) * 0.5 + clampf((jump - 50.0) / JUMP_RANGE, -1.0, 1.0) * 0.5


## The contest for a ball that was just kicked, or null if it isn't a high one or is going out.
## `reaches` holds each player's reach_of(), and `spread_scales` how much each AI's timing is out, times the usual.
static func begin(pos: Vector2, velocity: Vector2, wind: Vector2, height: float, vertical_speed: float,
		teams: PackedInt32Array, reaches: PackedFloat32Array, rng: RandomNumberGenerator,
		spread_scales := PackedFloat32Array()) -> HighBall:
	if peak(height, vertical_speed) < MIN_PEAK:
		return null
	var landing := BallPhysics.landing_point(pos, velocity, wind, height, vertical_speed)
	if Referee.is_out(landing):
		return null
	var out := HighBall.new()
	out.spot = landing
	out.heading = velocity.normalized()
	out.speed = velocity.length()
	out.time_left = BallPhysics.time_of_flight(height, vertical_speed)
	out._teams = teams
	out._reaches = reaches
	for i in teams.size():
		out._ai_offsets.append(rng.randfn(0.0, AI_SPREAD * (1.0 if spread_scales.is_empty() else spread_scales[i])))
	return out


## Whether an AI `distance` px from where a ball will land in `time` seconds, running at `speed`, goes up for it though
## an opponent is nearer. Otherwise they hold off, goalside. Asked once, as it is kicked. `is_short_kickout` is for one
## that comes down short of midfield (KickoutRules.is_mark), which a free receiver is left to take.
static func goes_up(distance: float, speed: float, time: float, is_short_kickout: bool) -> bool:
	return not is_short_kickout and distance - REACH <= speed * (time - CONTEST_SPARE)


## Know who is who without holding a contest, for showing one that another computer runs.
func watch(teams: PackedInt32Array, reaches: PackedFloat32Array) -> void:
	_teams = teams
	_reaches = reaches


## How high a ball in the air will still get.
static func peak(height: float, vertical_speed: float) -> float:
	var climb := maxf(vertical_speed, 0.0)
	return height + climb * climb / (2.0 * BallPhysics.GRAVITY)


## Follow the ball down.
func follow(height: float, vertical_speed: float) -> void:
	time_left = BallPhysics.time_of_flight(maxf(height, 0.0), vertical_speed)


func is_open() -> bool:
	return time_left <= OPENS


## Seconds before landing at which a press is perfect for somebody at `pos` with this reach_of().
func moment(pos: Vector2, reach: float) -> float:
	var ahead := (spot - pos).dot(heading) / maxf(speed, SLOWEST)
	return IDEAL + REACH_LEAD * reach + clampf(ahead, -PLACE_LEAD, PLACE_LEAD)


## Seconds until `player`'s moment, from where they are. Below 0 once it has gone.
func time_until(player: int, pos: Vector2) -> float:
	return time_left - moment(pos, _reaches[player])


## True while a press would catch the ball cleanly.
func is_catch_on(player: int, pos: Vector2) -> bool:
	return grade_of(-time_until(player, pos), false) >= Grade.GOOD


## A player at `pos` goes for the ball now. Each gets one go; returns false if it is used up or the
## ball is still too far off. `seconds_ago` is for a press that took time to arrive.
func press(player: int, punch: bool, pos: Vector2, seconds_ago := 0.0) -> bool:
	if time_left + seconds_ago > OPENS or _offsets.has(player):
		return false
	_offsets[player] = -time_until(player, pos) - seconds_ago
	_punches[player] = punch
	return true


func has_pressed(player: int) -> bool:
	return _offsets.has(player)


func is_punch(player: int) -> bool:
	return _punches.get(player, false)


func grade(player: int) -> Grade:
	return grade_of(_offsets[player], _punches[player]) if _offsets.has(player) else Grade.MISSED


## True if `player` pressed after the ball had gone by.
func was_late(player: int) -> bool:
	return _offsets.get(player, 0.0) > 0.0


## The AI players among `candidates` who go for it now. They press at a moment chosen when the
## ball was kicked, and only when there is an opponent to beat.
func ai_presses(candidates: PackedInt32Array, positions: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in candidates:
		if _offsets.has(i) or time_until(i, positions[i]) > -_ai_offsets[i] or not in_reach(positions[i]) \
				or not is_contested(_teams[i], positions):
			continue
		if press(i, _is_second_best(i, positions), positions[i]):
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
	var there: Array[int] = []
	var over := false   # nobody there can catch it any more
	for i in able:
		if in_reach(positions[i]):
			over = (over or there.is_empty()) and time_until(i, positions[i]) <= -LATE - patience
			there.append(i)
	if not landed and not over:
		return _result(Outcome.NONE, -1)
	var best := _best(there.filter(func(i: int) -> bool: return grade(i) >= Grade.GOOD), positions, rng)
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


## How good a press `offset` seconds from a player's moment is. Negative is early.
static func grade_of(offset: float, punch: bool) -> Grade:
	if absf(offset) <= PERFECT:
		return Grade.PERFECT
	if offset < -TOUCH_EARLY:
		return Grade.MISSED
	if offset > LATE or offset < -(PUNCH_EARLY if punch else CATCH_EARLY):
		return Grade.TOUCH
	return Grade.GOOD


## Which team is better placed for it as they stand: 0 or 1, or -1 if it is even or nobody is near.
func favourite(positions: PackedVector2Array) -> int:
	var costs := [INF, INF]
	for i in positions.size():
		if positions[i].distance_to(spot) <= CONTEST_RANGE:
			costs[_teams[i]] = minf(costs[_teams[i]], _position_cost(i, positions))
	if minf(costs[0], costs[1]) == INF or absf(costs[0] - costs[1]) <= EVEN:
		return -1
	return 0 if costs[0] < costs[1] else 1


## Why `loser`, who pressed well enough, was beaten by `winner`.
func why_lost(loser: int, winner: int, positions: PackedVector2Array) -> Reason:
	if grade(loser) != Grade.PERFECT or grade(winner) != Grade.PERFECT:
		return Reason.TIMING
	if _is_behind(loser, positions):
		return Reason.IN_FRONT
	var nearer := (positions[loser].distance_to(spot) - positions[winner].distance_to(spot)) * FAR_COST / REACH
	return Reason.NEARER if nearer >= (_reaches[winner] - _reaches[loser]) * REACH_WORTH else Reason.HIGHER


## Whoever pressed best, or the better placed of two perfect presses or of none. A dead heat is a coin flip.
## -1 if `players` is empty.
func _best(players: Array, positions: PackedVector2Array, rng: RandomNumberGenerator) -> int:
	var best := -1
	var best_cost := INF
	for i: int in players:
		var cost := _position_cost(i, positions)
		if _offsets.has(i) and grade(i) != Grade.PERFECT:
			cost = 100.0 + _timing_cost(i)
		var tied := best != -1 and is_equal_approx(cost, best_cost)
		if (tied and rng.randf() < 0.5) or (not tied and cost < best_cost):
			best = i
			best_cost = cost
	return best


## 0 for a press right on the moment, 1 at the edge of its window.
func _timing_cost(player: int) -> float:
	var offset := _offsets[player]
	if offset > 0.0:
		return offset / LATE
	return -offset / (PUNCH_EARLY if _punches[player] else CATCH_EARLY)


func _position_cost(player: int, positions: PackedVector2Array) -> float:
	var pos := positions[player]
	return FAR_COST * pos.distance_to(spot) / REACH - REACH_WORTH * _reaches[player] \
			+ (BEHIND_COST if _is_behind(player, positions) else 0.0)


## True with an opponent between them and the ball.
func _is_behind(player: int, positions: PackedVector2Array) -> bool:
	for i in positions.size():
		if _teams[i] == _teams[player] or not in_reach(positions[i]):
			continue
		var gap := positions[i] - positions[player]
		if gap.dot(-heading) > BEHIND_GAP and absf(gap.cross(heading)) < BEHIND_WIDE:
			return true
	return false


## True if an opponent in reach is clearly better placed, when an AI punches rather than catches.
func _is_second_best(player: int, positions: PackedVector2Array) -> bool:
	var beaten_at := _position_cost(player, positions) - PUNCH_BEHIND
	for i in positions.size():
		if _teams[i] != _teams[player] and in_reach(positions[i]) and _position_cost(i, positions) <= beaten_at:
			return true
	return false


func _result(outcome: Outcome, player: int) -> Dictionary:
	return {"outcome": outcome, "player": player}
