class_name TurfBurst
extends Node2D
## TurfBurst — what flies up where players meet: grass and mud, water when it is wet and crumbs of
## ice in frost, with a spark at the contact itself. PRESENTATION ONLY. It frees itself.
##
## Place it at the spot on the flat pitch, so that it sorts with the players.

const GRAVITY := 330.0         # px/s², in height
const LIES_FOR := 0.35         # seconds a bit of turf is seen on the ground, fading
const FLASH_TIME := 0.11
const PIXEL := PixelLayer.PIXEL

const _GRASS: Array[Color] = [Color8(34, 96, 48), Color8(96, 178, 84), Color8(42, 120, 52)]
const _MUD: Array[Color] = [Color8(94, 66, 40), Color8(126, 92, 56), Color8(70, 48, 32)]
const _WATER: Array[Color] = [Color8(196, 218, 236), Color8(150, 184, 214)]
const _ICE: Array[Color] = [Color8(236, 244, 250), Color8(200, 216, 226)]
const _SPARK := Color8(255, 250, 232)


class Bit:
	var spot := Vector2.ZERO   # on the flat pitch, from the burst
	var height := 0.0
	var velocity := Vector2.ZERO
	var climb := 0.0
	var size := 1.0            # art pixels
	var colour := Color.WHITE
	var landed := 0.0          # seconds on the ground


var _bits: Array[Bit] = []
var _flash := 0.0
var _flash_height := 0.0


## `push` is the way the blow went, `count` how much turf, and `flash_height` how high the spark is, or
## below 0 for none.
func _init(push: Vector2, count: int, flash_height: float, weather: MatchOccasion.Weather, light: Color,
		rng: RandomNumberGenerator) -> void:
	_flash = FLASH_TIME if flash_height >= 0.0 else 0.0
	_flash_height = flash_height
	var reach := 5.0 + count * 0.35
	for i in count:
		_bits.append(_bit(reach, push, 65.0, 110.0, 3 if rng.randf() < 0.3 else 2,
				(_MUD if rng.randf() < (0.65 if weather == MatchOccasion.Weather.RAIN else 0.4) else _GRASS), light, rng))
	var extra: Array[Color] = []
	if weather == MatchOccasion.Weather.RAIN:
		extra = _WATER
	elif weather == MatchOccasion.Weather.FROST:
		extra = _ICE
	if not extra.is_empty():
		for i in count:
			_bits.append(_bit(reach, push, 90.0, 120.0, 1, extra, light, rng))


func _bit(reach: float, push: Vector2, spread: float, climb: float, size: int, colours: Array[Color], light: Color,
		rng: RandomNumberGenerator) -> Bit:
	var bit := Bit.new()
	bit.spot = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, reach)
	bit.velocity = push * rng.randf_range(0.0, spread) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.2, 1.0) * spread
	bit.climb = climb * rng.randf_range(0.45, 1.0)
	bit.size = size
	bit.colour = colours[rng.randi() % colours.size()] * light
	bit.colour.a = 1.0
	return bit


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	var left := _flash > 0.0
	for bit in _bits:
		if bit.landed == 0.0:
			bit.climb  -= GRAVITY * delta
			bit.height += bit.climb * delta
			bit.spot   += bit.velocity * delta
			if bit.height <= 0.0:
				bit.height = 0.0
				bit.landed = delta
		else:
			bit.landed += delta
		left = left or bit.landed < LIES_FOR
	if not left:
		queue_free()
	queue_redraw()


func _draw() -> void:
	for bit in _bits:
		if bit.landed >= LIES_FOR:
			continue
		var at := position + bit.spot
		_block(PitchProjection.at_height(at, bit.height), bit.size * PitchProjection.scale_at(at.y),
				Color(bit.colour, 1.0 - bit.landed / LIES_FOR))
	if _flash > 0.0:
		_draw_flash()


## A spark: short rays flying out from the contact.
func _draw_flash() -> void:
	var s := PitchProjection.scale_at(position.y)
	var centre := PitchProjection.at_height(position, _flash_height)
	var out := 1.0 - _flash / FLASH_TIME
	for i in 8:
		var way := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
		for along in 3:
			_block(centre + way * s * (6.0 + out * 11.0 + along * 2.4), s * (2.0 - out), _SPARK)


## One square of `size` art pixels centred on a canvas point.
func _block(at: Vector2, size: float, colour: Color) -> void:
	var side := Vector2.ONE * size * PIXEL
	draw_rect(Rect2(at - position - side * 0.5, side), colour)
