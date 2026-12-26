class_name PlayerGrowth
extends RefCounted
## PlayerGrowth — how players change with age. PlayerData.potential is the rating a player
## reaches at their best, from about 25 to 29. Before that they close in on it, and after it
## their legs go before their skills do.

const YOUTH_AGES := Vector2i(17, 20)
const RETIRES_AT := 36
## How far below their best a player is at each age from 17 to 25, and from 30 to 35.
const _GAP_YOUNG: Array[float] = [17.0, 14.0, 11.0, 8.5, 6.0, 4.0, 2.5, 1.0, 0.0]
const _GAP_OLD: Array[float] = [1.0, 2.5, 4.5, 7.0, 10.0, 13.0]
## How much of a year's decline falls on each attribute.
const _DECLINE := {"pace": 1.7, "stamina": 1.4, "tackling": 0.8, "shooting": 0.8, "passing": 0.4}


## Rating points between a player's best and what is usual at this age.
static func gap_at(age: int) -> float:
	if age < 30:
		return _GAP_YOUNG[clampi(age - 17, 0, _GAP_YOUNG.size() - 1)]
	return _GAP_OLD[mini(age - 30, _GAP_OLD.size() - 1)]


## How far an attribute falls in the season a player is this age: nothing before 29.
static func decline(age: int, attribute: String) -> float:
	return maxf(gap_at(age + 1) - gap_at(age), 0.0) * _DECLINE[attribute] if age >= 29 else 0.0


## Move one attribute on by a week of a season that has `season_weeks`. `rate` is how well a
## young player is coming on: 1 is ordinary. Age wins in the end, whatever the rate.
static func a_week_on(p: PlayerData, attribute: String, season_weeks: int, rate: float,
		rng: RandomNumberGenerator) -> void:
	var step := gap_at(p.age + 1) - gap_at(p.age)
	var change := 0.0
	if step < 0.0:
		# Close the same share of whatever gap this player has, so late developers catch up.
		change = maxf(p.potential - SquadRules.natural_rating(p), 0.0) * -step / gap_at(p.age) * rate
	elif step > 0.0:
		change = -decline(p.age, attribute)
	elif p.age < 30 and p.potential > SquadRules.natural_rating(p):
		change = 0.8 * rate   # a little more to find at their peak
	change /= season_weeks
	var whole := floori(change) + int(rng.randf() < change - floorf(change))
	if whole != 0:
		p.set(attribute, clampi(int(p.get(attribute)) + whole, 1, 99))


## A potential for a player who was made before there was one.
static func likely_potential(p: PlayerData) -> int:
	return clampi(roundi(SquadRules.natural_rating(p) + gap_at(p.age)), 1, 99)
