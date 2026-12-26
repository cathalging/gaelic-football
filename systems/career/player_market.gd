class_name PlayerMarket
extends RefCounted
## PlayerMarket — what a player is worth and what they earn, worked out from the player and
## never stored, apart from the wage and length of the contract they signed. Money is in euro.

const _VALUE_AT_40 := 50000.0
const _VALUE_GROWTH := 1.14          ## a rating point adds this much
const WAGE_SHARE := 1.0 / 400.0      ## a week's wage, as a share of what the rating is worth
const MIN_WAGE := 200
## How much of a young player's promise is paid for.
const _PROMISE := 0.55
const _FADES_FROM := 29
const _FADE := 0.8                   ## value kept for each year from then on
## Value kept with no, one and two seasons left after this one.
const _CONTRACT := [0.55, 0.8, 0.95]


## What a fair fee for the player is.
static func value(p: PlayerData, season: int) -> int:
	var rating := float(SquadRules.natural_rating(p))
	if p.age < 25:
		rating += maxf(p.potential - rating, 0.0) * _PROMISE
	var worth := worth(rating) * pow(_FADE, maxi(p.age - _FADES_FROM + 1, 0))
	var left := maxi(p.contract_until - season, 0)
	if left < _CONTRACT.size():
		worth *= _CONTRACT[left]
	return rounded(worth)


## The usual weekly wage for a player this good.
static func fair_wage(p: PlayerData) -> int:
	return maxi(rounded(worth(SquadRules.natural_rating(p)) * WAGE_SHARE), MIN_WAGE)


## "€950", "€42k" or "€9.4m".
static func money_text(amount: int) -> String:
	var sign_text := "-" if amount < 0 else ""
	var size := absi(amount)
	if size >= 999500:
		return "%s€%.1fm" % [sign_text, size / 1000000.0]
	if size >= 10000:
		return "%s€%dk" % [sign_text, roundi(size / 1000.0)]
	if size >= 1000:
		return "%s€%.1fk" % [sign_text, size / 1000.0]
	return "%s€%d" % [sign_text, size]


## What a player of this rating at their peak is worth.
static func worth(rating: float) -> float:
	return _VALUE_AT_40 * pow(_VALUE_GROWTH, rating - 40.0)


## To two significant figures, which is how people talk about money.
static func rounded(amount: float) -> int:
	if amount < 100.0:
		return roundi(amount)
	var step := pow(10.0, floorf(log(amount) / log(10.0)) - 1.0)
	return int(roundf(amount / step) * step)
