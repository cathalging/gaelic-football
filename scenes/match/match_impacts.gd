class_name MatchImpacts
extends Node2D
## MatchImpacts — the weight of players meeting: they are rocked by it, turf flies, and controllers
## rumble. PRESENTATION ONLY.
##
## match_scene calls hit() for tackles, blocks and saves, and watch() every step, which spots shoulders and
## players landing on the ground by itself. Nobody is moved: a rocked player is only drawn off their
## spot for a moment (see PlayerVisual.rock()), and chance here has a generator of its own. So
## nothing here can change a match.

enum Kind {
	TACKLE,    ## the ball was won or knocked loose
	FOUL,      ## a foul the player fouled stays up through
	KNOCKDOWN, ## a foul that puts them on the ground
	STUMBLE,   ## a tackle that found nobody
	BLOCK,     ## a kick into somebody's arms
	SAVE,      ## a shot into a keeper's hands
	SHOULDER,  ## two opponents running into each other
	LANDING,   ## somebody hitting the ground
}


## How one kind of contact looks and feels.
class Feel:
	var turf := 0              ## bits of turf thrown up
	var rock := 0.0            ## how far whoever it happens to is rocked, 1 at most …
	var rock_other := 0.0      ## … and the other player, who goes the other way
	var staggers := false      ## whether whoever it happens to staggers …
	var other_staggers := false   ## … and the other player
	var flash := false         ## whether the contact is marked with a spark
	var rumble := Vector3.ZERO        ## for whoever it happens to: the weak motor, the strong one, seconds
	var rumble_other := Vector3.ZERO

	func _init(p_turf: int, p_rock: float, p_rock_other: float, p_staggers: bool, p_flash: bool,
			p_rumble: Vector3, p_rumble_other: Vector3, p_other_staggers := false) -> void:
		turf         = p_turf
		rock         = p_rock
		rock_other   = p_rock_other
		staggers     = p_staggers
		flash        = p_flash
		rumble       = p_rumble
		rumble_other = p_rumble_other
		other_staggers = p_other_staggers


static var FEELS: Dictionary[Kind, Feel] = {
	Kind.TACKLE:    Feel.new(18, 1.0, 0.35, true, true, Vector3(0.5, 0.9, 0.22), Vector3(0.6, 0.6, 0.16)),
	Kind.FOUL:      Feel.new(12, 1.0, 0.35, false, true, Vector3(0.5, 0.8, 0.20), Vector3(0.4, 0.5, 0.16)),
	Kind.KNOCKDOWN: Feel.new(12, 0.0, 0.35, false, true, Vector3(0.7, 1.0, 0.28), Vector3(0.4, 0.6, 0.18)),
	Kind.STUMBLE:   Feel.new(5, 0.5, 0.0, false, false, Vector3(0.3, 0.0, 0.10), Vector3.ZERO),
	Kind.BLOCK:     Feel.new(10, 0.6, 0.7, false, true, Vector3(0.6, 0.8, 0.18), Vector3(0.4, 0.7, 0.18), true),
	Kind.SAVE:      Feel.new(0, 0.4, 0.0, false, true, Vector3(0.6, 0.8, 0.18), Vector3.ZERO),
	Kind.SHOULDER:  Feel.new(9, 0.8, 0.8, false, false, Vector3(0.3, 0.45, 0.12), Vector3(0.3, 0.45, 0.12)),
	Kind.LANDING:   Feel.new(24, 0.0, 0.0, false, false, Vector3(0.3, 0.7, 0.18), Vector3.ZERO),
}

const TOUCHING := AIPlayer.PLAYER_RADIUS * 2.0 + 2.0   # px between two players in contact
const HARD_FROM := 140.0       # px/s at which two opponents have to meet to be a shoulder …
const HARDEST := 400.0         # … and at which it can't be harder
const LIGHTEST := 0.45         # strength of the softest shoulder that counts
const SHOULDER_WAIT := 1.2     # seconds before the same player can be in another
const LANDS_AFTER := 0.27      # seconds from being knocked over, or diving, to the ground
const MOST_BURSTS := 12
const CHEST := 17.0            # px off the ground that bodies meet

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)
## Somebody felt it: for the controller of the person who has them.
signal felt(player: AIPlayer, weak: float, strong: float, seconds: float)

var _players: Array = []
var _audio: MatchAudio = null
var _weather := MatchOccasion.Weather.CLOUDY
var _light := Color.WHITE
var _rng := RandomNumberGenerator.new()   # never the match's own
var _bursts: Array[TurfBurst] = []

# What watch() saw a step ago, by place in _players.
var _velocities := PackedVector2Array()
var _time_down := PackedFloat32Array()
var _waits := PackedFloat32Array()


## `pitch` is lit already. `occasion` can be null.
func set_up(players: Array, audio: MatchAudio, pitch: CanvasItem, occasion: MatchOccasion) -> void:
	_players = players
	_audio   = audio
	_light   = pitch.modulate
	if occasion != null:
		_weather = occasion.weather
	_rng.randomize()
	_velocities.resize(players.size())
	_time_down.resize(players.size())
	_waits.resize(players.size())


## `by` met `to` with `strength` from 0 to 1, where they are or, if it was over the `ball`, at that. For
## everybody following the match.
func strike(kind: Kind, to: AIPlayer, by: AIPlayer = null, strength: float = 1.0, ball: Ball = null) -> void:
	var push := Vector2.ZERO
	if by != null:
		push = by.global_position.direction_to(to.global_position)
	if push == Vector2.ZERO:
		push = to.velocity.normalized() if to.velocity.length() > 1.0 else to.facing
	var at := to.global_position
	if ball != null:
		at = ball.global_position
	elif by != null:
		at = (at + by.global_position) * 0.5
	hit(kind, _players.find(to), _players.find(by), push.x, push.y, strength, at.x, at.y,
			ball.height if ball != null else CHEST)


## Show a contact between the players with these places in the list, at (x, y) on the flat pitch and
## `height` above it. Numbers, because a cue can only carry those.
func hit(kind: int, to: int, by: int, push_x: float, push_y: float, strength: float, x: float, y: float,
		height: float) -> void:
	cued.emit(&"hit", [kind, to, by, push_x, push_y, strength, x, y, height])
	if not FEELS.has(kind) or to < 0 or to >= _players.size():
		return
	var feel := FEELS[kind]
	var push := Vector2(push_x, push_y)
	var player := _players[to] as AIPlayer
	var other: AIPlayer = _players[by] if by >= 0 and by < _players.size() else null
	player.rock(push, feel.rock * strength, feel.staggers)
	_feel(player, feel.rumble, strength)
	if other != null:
		other.rock(-push, feel.rock_other * strength, feel.other_staggers)
		_feel(other, feel.rumble_other, strength)
	_add_burst(Vector2(x, y), push, roundi(feel.turf * strength), height if feel.flash else -1.0)


## Look for shoulders and landings. Once a step, by whoever runs the match. `carrier` can be null.
func watch(carrier: AIPlayer, is_live: bool, delta: float) -> void:
	for i in _players.size():
		_waits[i] = maxf(_waits[i] - delta, 0.0)
		var player := _players[i] as AIPlayer
		var down := player.down_time_spent() if player.is_down() else 0.0
		if down >= LANDS_AFTER and _time_down[i] < LANDS_AFTER:
			_audio.play(&"fall", 0.6 if player.is_diving() else 1.0)
			strike(Kind.LANDING, player, null, 0.7 if player.is_diving() else 1.0)
		_time_down[i] = down
	if is_live:
		for i in _players.size():
			if _players[i] == carrier or (_players[i] as AIPlayer).is_human_controlled:
				_look_for_shoulder(i)
	for i in _players.size():
		_velocities[i] = (_players[i] as AIPlayer).velocity


## Players who have met are stopped by it at once, so how hard goes by how they ran a step ago.
func _look_for_shoulder(i: int) -> void:
	var player := _players[i] as AIPlayer
	if _waits[i] > 0.0 or player.is_down() or player.frozen:
		return
	for j in _players.size():
		var other := _players[j] as AIPlayer
		if other.team == player.team or other.is_off or other.is_down() or _waits[j] > 0.0 \
				or player.global_position.distance_to(other.global_position) > TOUCHING:
			continue
		var push := player.global_position.direction_to(other.global_position)
		var pace := (_velocities[i] - _velocities[j]).dot(push)
		if pace < HARD_FROM:
			continue
		_waits[i] = SHOULDER_WAIT
		_waits[j] = SHOULDER_WAIT
		var strength := clampf(remap(pace, HARD_FROM, HARDEST, LIGHTEST, 1.0), LIGHTEST, 1.0)
		_audio.play(&"shoulder", strength)
		# It tells most on whoever is slighter.
		if PlayerStyle.strength_of(player.look) > PlayerStyle.strength_of(other.look):
			strike(Kind.SHOULDER, other, player, strength)
		else:
			strike(Kind.SHOULDER, player, other, strength)
		return


func _feel(player: AIPlayer, rumble: Vector3, strength: float) -> void:
	if rumble.z > 0.0:
		felt.emit(player, rumble.x * strength, rumble.y * strength, rumble.z)


func _add_burst(at: Vector2, push: Vector2, turf: int, flash_height: float) -> void:
	if turf <= 0 and flash_height < 0.0:
		return
	_bursts = _bursts.filter(func(b: Variant) -> bool: return is_instance_valid(b))
	if _bursts.size() >= MOST_BURSTS:
		_bursts.pop_front().queue_free()
	var burst := TurfBurst.new(push, turf, flash_height, _weather, _light, _rng)
	burst.position = at
	_bursts.append(burst)
	add_child(burst)
