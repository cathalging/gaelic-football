class_name WeatherRules
extends RefCounted
## WeatherRules — what the weather is likely to be, by country and time of year. For show only: the
## wind that moves the ball is the match's own (MatchScene._setup_wind) and has nothing to do with it.

## Chances of each MatchOccasion.Weather, in order: clear, cloudy, rain, fog, frost.
const _WINTER: Array[float] = [0.18, 0.30, 0.30, 0.10, 0.12]
const _SPRING: Array[float] = [0.32, 0.36, 0.26, 0.05, 0.01]
const _SUMMER: Array[float] = [0.50, 0.32, 0.18, 0.0, 0.0]
const _COLD: Array[float] = [0.34, 0.28, 0.12, 0.06, 0.20]   # a North American winter
const _HOT: Array[float] = [0.66, 0.20, 0.14, 0.0, 0.0]      # Australia, and an American summer
## Seasons by month, January first.
const _MONTHS: Array[Array] = [_WINTER, _WINTER, _SPRING, _SPRING, _SPRING, _SUMMER, _SUMMER,
		_SUMMER, _SPRING, _SPRING, _WINTER, _WINTER]
const _EVENINGS := 0.3   # share of ordinary matches played under lights


## Fill in the weather and the time of day of `o`, for a match in `month` (1 to 12).
static func settle(o: MatchOccasion, country: String, month: int, rng: RandomNumberGenerator) -> void:
	var roll := rng.randf()
	var chances := _chances(country, month)
	for kind in chances.size():
		roll -= chances[kind]
		if roll < 0.0:
			o.weather = kind as MatchOccasion.Weather
			break
	# A parish field has no lights, and finals are played in the afternoon.
	o.is_evening = rng.randf() < _EVENINGS and not o.is_final and o.ground != MatchOccasion.Ground.PARISH


static func _chances(country: String, month: int) -> Array:
	var usual: Array = _MONTHS[month - 1]
	match country:
		"Australia":
			return _HOT if month in [11, 12, 1, 2, 3, 4] else _SPRING
		"North America":
			return _COLD if usual == _WINTER else (_HOT if usual == _SUMMER else usual)
	return usual


static func name_of(o: MatchOccasion) -> String:
	var words: String = ["Clear", "Cloudy", "Rain", "Fog", "Frost"][o.weather]
	if o.weather == MatchOccasion.Weather.CLEAR and not o.is_evening:
		words = "Sunshine"
	return words + (", under lights" if o.is_evening else "")
