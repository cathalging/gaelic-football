class_name PitchWear
extends Node
## PitchWear — where the grass has been cut up by the players running on it. PRESENTATION ONLY:
## nothing in the match may read it.
##
## It goes by where the players are seen to go, so it works the same at a computer that only shows
## the match, and needs nothing sent. Pitch paints the grass again now and then with map(), which
## costs nothing in between.

const CELL := 13.0             # world px, a metre
const EVERY := 6               # steps between looks at the players
const REPAINT_TIME := 3.0      # seconds between paintings
const FURTHEST := 40.0         # px in one look that can be a run; the rest was a new place
## World px run over one cell that wear it away completely, on ordinary ground.
const TO_BARE := 900.0
const SLIDING := 4.0           # how much more somebody on the ground tears up
const GOALMOUTH := 3.0         # and how much sooner the thin grass in front of goal goes
const GOALMOUTH_REACH := 110.0
const HALF := Vector2(PitchGeometry.HALF_LENGTH + PitchGeometry.RUN_OFF,
		PitchGeometry.HALF_WIDTH + PitchGeometry.RUN_OFF)
## How soft the ground is in each kind of weather.
const SOFTNESS := {
	MatchOccasion.Weather.CLEAR: 0.85, MatchOccasion.Weather.CLOUDY: 1.0, MatchOccasion.Weather.RAIN: 1.45,
	MatchOccasion.Weather.FOG: 1.15, MatchOccasion.Weather.FROST: 0.7,
}

## map() has changed.
signal worn

var _players: Array = []
var _softness := 1.0
var _size := Vector2i((HALF * 2.0 / CELL).ceil())
var _cells := PackedFloat32Array()
var _last := PackedVector2Array()
var _steps := 0
var _texture: ImageTexture = null


func _init(players: Array, softness: float) -> void:
	_players = players
	_softness = softness
	_cells.resize(_size.x * _size.y)
	for player: AIPlayer in players:
		_last.append(player.global_position)
	_texture = ImageTexture.create_from_image(_image())


## How worn each cell is, as a picture to paint the grass with.
func map() -> Texture2D:
	return _texture


func _physics_process(_delta: float) -> void:
	_steps += 1
	if _steps % EVERY == 0:
		_look()
	if _steps % int(REPAINT_TIME * Engine.physics_ticks_per_second) == 0:
		_texture.update(_image())
		worn.emit()


func _look() -> void:
	for i in _players.size():
		var player: AIPlayer = _players[i]
		var at := player.global_position
		var run := minf(at.distance_to(_last[i]), FURTHEST)
		_last[i] = at
		if run > 1.0 and not player.replay:
			tread(at, run * (SLIDING if player.is_down() else 1.0))


## Wear the grass at `at` by as much as `run` px of running would.
func tread(at: Vector2, run: float) -> void:
	var cell := Vector2i(((at + HALF) / CELL).floor())
	if cell.x >= 0 and cell.y >= 0 and cell.x < _size.x and cell.y < _size.y:
		var from_goal := Vector2(PitchGeometry.HALF_LENGTH - absf(at.x), at.y)
		var thin := GOALMOUTH if from_goal.length() < GOALMOUTH_REACH else 1.0
		_cells[cell.y * _size.x + cell.x] += run * _softness * thin / TO_BARE


## How worn the grass is at `at`: 0 for fresh, 1 for bare.
func at(spot: Vector2) -> float:
	var cell := Vector2i(((spot + HALF) / CELL).floor()).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	return minf(_cells[cell.y * _size.x + cell.x], 1.0)


func _image() -> Image:
	var image := Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RF, _cells.to_byte_array())
	image.convert(Image.FORMAT_R8)   # smooth between cells on every graphics card
	return image
