class_name MatchAudio
extends Node2D
## MatchAudio — everything heard on the pitch: the ball, the players and the whistle. The crowd
## is CrowdAudio.
##
## Presentation only. The ball reports what happened to it through its `heard` signal and
## match_scene calls play() for the rest. Sounds come from where the ball is on screen, so
## they move between the speakers. Nothing here may affect the match.

const BUS := &"Effects"

## Loudness of each sound in dB at full strength. The files all have the same level, so this
## table is the whole mix. Things heard every few seconds are the quietest.
const LEVELS := {
	&"kick": -1.0, &"hand_pass": -8.0, &"solo": -9.0, &"bounce": -7.0,
	&"catch": -8.0, &"pickup": -14.0, &"tackle": 0.0, &"fall": 0.0, &"block": -1.0,
	&"shoulder": -4.0,
	&"save": 0.0, &"post": -3.0, &"net": -8.0,
	&"whistle_short": -17.0, &"whistle_foul": -11.0, &"whistle_half": -10.0, &"whistle_full": -10.0,
}
const WHISTLE := "whistle"     # the referee's sounds: not placed at the ball, and barely varied
const WEAKEST := -12.0         # dB that a sound of strength 0 loses

const HEARD_ACROSS := 2600.0   # px at which a sound fades out; most of the pitch is on screen
const PANNING := 0.7           # how far sounds move to one side

const POST_CLIP := 6.0         # px from the centre of a post or the bar that strikes it
const POST_TOP  := 110.0       # height the uprights are heard up to

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

var _players: Dictionary = {}  # sound → AudioStreamPlayer or AudioStreamPlayer2D
var _ball: Ball = null
var _last_pos := Vector2.ZERO
var _last_height := 0.0


func _ready() -> void:
	for sound: StringName in LEVELS:
		var player: Node
		if sound.begins_with(WHISTLE):
			var flat := AudioStreamPlayer.new()
			flat.stream = SoundTakes.stream(sound, 1.02)
			player = flat
		else:
			var placed := AudioStreamPlayer2D.new()
			placed.stream = SoundTakes.stream(sound, 1.06, 1.5)
			placed.max_distance = HEARD_ACROSS
			placed.panning_strength = PANNING
			placed.max_polyphony = 3
			player = placed
		player.set("bus", BUS)
		_players[sound] = player
		add_child(player)


## Hear what happens to `ball`.
func follow(ball: Ball) -> void:
	_ball = ball
	_last_pos = ball.global_position
	ball.heard.connect(play)


## Play `sound` (a key of LEVELS) at the ball. `strength` runs from 0 to 1.
func play(sound: StringName, strength: float = 1.0) -> void:
	cued.emit(&"play", [sound, strength])
	var player: Node = _players[sound]
	if player is AudioStreamPlayer2D and _ball != null:
		(player as AudioStreamPlayer2D).global_position = PitchProjection.ground(_ball.global_position)
	player.set("volume_db", LEVELS[sound] + lerpf(WEAKEST, 0.0, clampf(strength, 0.0, 1.0)))
	player.call("play")


func _physics_process(_delta: float) -> void:
	if _ball == null:
		return
	var pos := _ball.global_position
	if _ball.ball_state == Ball.State.FLYING and not _ball.replay_frozen and not _ball.is_puppet \
			and strikes_frame(_last_pos, _last_height, pos, _ball.height):
		play(&"post", clampf(_ball.velocity.length() / 500.0, 0.3, 1.0))
	_last_pos = pos
	_last_height = _ball.height


## True if a ball that moved between two spots crossed an end line against a post or the
## crossbar. The ball flies on regardless: this is only what it sounds like.
static func strikes_frame(from: Vector2, from_height: float, to: Vector2, to_height: float) -> bool:
	var line := PitchGeometry.HALF_LENGTH * signf(to.x)
	if absf(from.x) >= PitchGeometry.HALF_LENGTH or absf(to.x) < PitchGeometry.HALF_LENGTH:
		return false
	var along := (line - from.x) / (to.x - from.x)
	var across := absf(lerpf(from.y, to.y, along))
	var height := lerpf(from_height, to_height, along)
	if absf(across - PitchGeometry.GOAL_HW) <= POST_CLIP:
		return height <= POST_TOP
	return across < PitchGeometry.GOAL_HW and absf(height - PitchGeometry.CROSSBAR_HEIGHT) <= POST_CLIP * 0.5
