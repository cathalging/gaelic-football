class_name MatchWeather
extends Node2D
## MatchWeather — everything seen and heard of the weather and the time of day: the light on the
## grass and the stands, shadows, rain, fog, frost and floodlights. PRESENTATION ONLY: nothing in
## the match may read it.
##
## The players, the ball and the goals are never tinted, so that they stand out whatever the day.

## How each kind of weather lights the grass and the stands.
const _LIGHT := {
	MatchOccasion.Weather.CLEAR:  [Color(1.07, 1.04, 0.95), Color(1.16, 1.10, 1.0)],
	MatchOccasion.Weather.CLOUDY: [Color(0.95, 0.97, 0.98), Color(0.96, 0.97, 1.02)],
	MatchOccasion.Weather.RAIN:   [Color(0.80, 0.87, 0.90), Color(0.74, 0.79, 0.90)],
	MatchOccasion.Weather.FOG:    [Color(0.93, 0.96, 0.97), Color(0.88, 0.92, 0.97)],
	MatchOccasion.Weather.FROST:  [Color(0.96, 1.02, 1.05), Color(1.0, 1.04, 1.14)],
}
## The same under floodlights, on top of the weather. Beyond the ground it is darker still.
const _NIGHT_GRASS := Color(0.90, 0.95, 1.0)
const _NIGHT_STANDS := Color(0.52, 0.54, 0.74)
const _NIGHT_OUTSIDE := Color(0.26, 0.29, 0.46)

const _GROUND := preload("res://scenes/match/ground_weather.gdshader")
const _AIR := preload("res://scenes/match/air_weather.gdshader")

const CLOUDS := 0.20           # darkness of a cloud's shadow
const FROST := 0.24
const RAIN := 0.60
const FOG := 0.26
const NIGHT := 0.42            # darkness of the grass away from the floodlights
const LAMP_GLOW := 120.0       # px a lamp shines round itself

# Where the shadow of something 1 px tall falls.
const _SUN: Array[Vector2] = [Vector2(0.72, -0.30)]
const _LOW_SUN: Array[Vector2] = [Vector2(1.25, -0.42)]
const _LAMPS: Array[Vector2] = [Vector2(0.55, 0.20), Vector2(-0.55, 0.20),
		Vector2(0.55, -0.20), Vector2(-0.55, -0.20)]
const _SUN_DARK := 0.32
const _LAMP_DARK := 0.11

const BUS := &"Crowd"
const _RAIN_LEVEL := -17.0
const _WIND_LEVEL := -22.0

var _occasion: MatchOccasion
var _lamps: Array[Vector2] = []


## The weather of `occasion`, over `pitch` and `crowd`, whose light it sets.
func _init(occasion: MatchOccasion, pitch: Node2D, crowd: Node2D) -> void:
	_occasion = occasion
	var light: Array = _LIGHT[occasion.weather]
	var grass: Color = light[0]
	var stands: Color = light[1]
	var outside := stands
	if occasion.is_evening:
		grass *= _NIGHT_GRASS
		stands *= _NIGHT_STANDS
		outside *= _NIGHT_OUTSIDE
	pitch.modulate = grass
	crowd.light_up(stands, outside, occasion.is_evening)
	_lamps = crowd.lamps()
	crowd.shelter(occasion.weather == MatchOccasion.Weather.RAIN)


func _ready() -> void:
	z_index = -1   # on the grass: level with the pitch, and later in the tree
	_cast_shadows()
	_cover_ground()
	_fill_air()
	if _occasion.is_evening:
		_light_lamps()
	if _occasion.weather == MatchOccasion.Weather.RAIN:
		_play(&"weather_rain", _RAIN_LEVEL)
	elif _occasion.weather != MatchOccasion.Weather.FOG:
		_play(&"weather_wind", _WIND_LEVEL)


func _exit_tree() -> void:
	CastShadow.falls = []


func _cast_shadows() -> void:
	CastShadow.falls = []
	if _occasion.is_evening:
		if _occasion.weather != MatchOccasion.Weather.FOG:
			CastShadow.falls = _LAMPS
			CastShadow.darkness = _LAMP_DARK
	elif _occasion.weather in [MatchOccasion.Weather.CLEAR, MatchOccasion.Weather.FROST]:
		CastShadow.falls = _SUN if _occasion.weather == MatchOccasion.Weather.CLEAR else _LOW_SUN
		CastShadow.darkness = _SUN_DARK


func _cover_ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = _GROUND
	var half := Vector2(PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_WIDTH)
	m.set_shader_parameter("pixel", PixelLayer.PIXEL)
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("near_scale", PitchProjection.NEAR_SCALE)
	m.set_shader_parameter("far_scale", PitchProjection.FAR_SCALE)
	m.set_shader_parameter("vspan", PitchProjection.VSPAN)
	var by_day := not _occasion.is_evening
	match _occasion.weather:
		MatchOccasion.Weather.CLOUDY:
			m.set_shader_parameter("clouds", CLOUDS if by_day else 0.0)
		MatchOccasion.Weather.FROST:
			m.set_shader_parameter("frost", FROST)
		MatchOccasion.Weather.RAIN:
			m.set_shader_parameter("wet", 1.0)
	m.set_shader_parameter("night", 0.0 if by_day else NIGHT)
	var grass := Polygon2D.new()
	half += Vector2.ONE * GroundPlan.GAP
	grass.polygon = PackedVector2Array([PitchProjection.ground(-half),
			PitchProjection.ground(Vector2(half.x, -half.y)), PitchProjection.ground(half),
			PitchProjection.ground(Vector2(-half.x, half.y))])
	grass.material = m
	add_child(grass)


func _fill_air() -> void:
	var is_raining := _occasion.weather == MatchOccasion.Weather.RAIN
	if not is_raining and _occasion.weather != MatchOccasion.Weather.FOG:
		return
	var m := ShaderMaterial.new()
	m.shader = _AIR
	m.set_shader_parameter("rain", RAIN if is_raining else 0.0)
	m.set_shader_parameter("fog", 0.0 if is_raining else FOG)
	# Over the match and the PenaltyView, and under the HUD, which is in the same layer and later.
	var layer := CanvasLayer.new()
	layer.layer = 1
	var screen := ColorRect.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.material = m
	layer.add_child(screen)
	add_child(layer)


## A glow round each floodlight, in blocky rings like everything else.
func _light_lamps() -> void:
	var fade := Gradient.new()
	fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	fade.offsets = PackedFloat32Array([0.0, 0.10, 0.22, 0.40, 0.65, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(0.95, 0.97, 1, 0.5), Color(0.85, 0.92, 1, 0.16),
			Color(0.8, 0.88, 1, 0.07), Color(0.8, 0.88, 1, 0.03), Color(0.8, 0.88, 1, 0.0)])
	var glow := GradientTexture2D.new()
	glow.gradient = fade
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.width = int(LAMP_GLOW * 2.0 / PixelLayer.PIXEL)
	glow.height = glow.width
	var adding := CanvasItemMaterial.new()
	adding.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for at in _lamps:
		var lamp := Sprite2D.new()
		lamp.texture = glow
		lamp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lamp.scale = Vector2.ONE * PixelLayer.PIXEL
		lamp.position = at
		lamp.material = adding
		add_child(lamp)


func _play(sound: StringName, level: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = SoundTakes.loop(sound)
	player.volume_db = level
	player.bus = BUS
	add_child(player)
	player.play()
