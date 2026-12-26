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


## Make the player a year older. `rate` is how well the year went for a young player: 1 is an
## ordinary one, 0 is no progress at all.
static func a_year_on(p: PlayerData, rng: RandomNumberGenerator, rate: float = 1.0) -> void:
	var step := gap_at(p.age + 1) - gap_at(p.age)
	if step < 0.0:
		# Close the same share of whatever gap this player has, so late developers catch up.
		var headroom := maxf(p.potential - SquadRules.natural_rating(p), 0.0)
		var gain := headroom * -step / gap_at(p.age) * rng.randf_range(0.6, 1.4) * rate
		for attribute in PlayerFactory.ATTRIBUTES:
			_change(p, attribute, gain + rng.randf_range(-1.0, 1.0), rng)
	else:
		for attribute in PlayerFactory.ATTRIBUTES:
			_change(p, attribute, rng.randf_range(-1.0, 1.0) \
					- step * _DECLINE[attribute] * rng.randf_range(0.6, 1.4), rng)
	p.age += 1


## Move an attribute by a whole number that averages out at `by`.
static func _change(p: PlayerData, attribute: String, by: float, rng: RandomNumberGenerator) -> void:
	var whole := floori(by) + int(rng.randf() < by - floorf(by))
	p.set(attribute, clampi(int(p.get(attribute)) + whole, 1, 99))


## A potential for a player who was made before there was one.
static func likely_potential(p: PlayerData) -> int:
	return clampi(roundi(SquadRules.natural_rating(p) + gap_at(p.age)), 1, 99)
