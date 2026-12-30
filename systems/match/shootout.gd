class_name Shootout
extends RefCounted
## Shootout — a penalty competition by the GAA's rules: five takers a side kick in turn, only
## goals count, it stops once a side can't be caught, and then goes on in sudden death with the
## same takers. It keeps the score and says who is next. play_out() settles one with dice, for
## matches nobody watches.

const TAKERS := 5
## Chance that an average player scores, and what each point of shooting adds.
const _SCORES := 0.76
const _PER_POINT := 0.004

var goals: Array[int] = [0, 0]
var taken: Array[int] = [0, 0]
## Whether each kick so far went in, by team.
var kicks: Array[Array] = [[], []]
## The team that won the toss, and kicks first.
var first := 0
## The takers' places in each team's line-up, in order.
var takers: Array[Array] = [[], []]


## `teams` are the fifteen places at the end of extra time, home then away, and `away` the places of those in
## each who have been sent off or are in the sin bin.
static func between(teams: Array[Array], rng: RandomNumberGenerator, away: Array[Array] = [[], []]) -> Shootout:
	var out := Shootout.new()
	out.first = rng.randi_range(0, 1)
	for team in 2:
		out.takers[team] = _best_takers(teams[team], away[team])
	return out


func next_team() -> int:
	return first if taken[0] == taken[1] else 1 - first


## The place in the line-up of whoever kicks next.
func next_taker() -> int:
	var team := next_team()
	return takers[team][taken[team] % TAKERS]


func record(is_goal: bool) -> void:
	var team := next_team()
	taken[team] += 1
	goals[team] += int(is_goal)
	kicks[team].append(is_goal)


func is_over() -> bool:
	if mini(taken[0], taken[1]) >= TAKERS:
		return taken[0] == taken[1] and goals[0] != goals[1]
	for team in 2:
		if goals[team] > goals[1 - team] + maxi(TAKERS - taken[1 - team], 0):
			return true
	return false


func is_sudden_death() -> bool:
	return taken[0] + taken[1] >= TAKERS * 2


## Take every penalty that is left, and return the score.
func play_out(teams: Array[Array], rng: RandomNumberGenerator) -> Array[int]:
	while not is_over():
		var p: PlayerData = teams[next_team()][next_taker()]
		record(rng.randf() < chance(p))
	return goals


static func chance(taker: PlayerData) -> float:
	return clampf(_SCORES + (_shooting(taker) - 50) * _PER_POINT, 0.4, 0.95)


## The five best shots in the team, best first. The keeper stays in goal.
static func _best_takers(team: Array, away: Array) -> Array[int]:
	var places: Array[int] = []
	places.assign(range(1, team.size()).filter(func(i: int) -> bool: return i not in away))
	places.sort_custom(func(a: int, b: int) -> bool:
		var gap := _shooting(team[a]) - _shooting(team[b])
		return gap > 0 if gap != 0 else a > b)
	return places.slice(0, TAKERS)


static func _shooting(p: PlayerData) -> int:
	return p.shooting if p != null else 50
