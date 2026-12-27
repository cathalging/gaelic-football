class_name CrowdAudio
extends Node
## CrowdAudio — everything heard from the stands. Presentation only.
##
## Two recordings run all through the match: a murmur, and a louder buzz that rises over it as
## an attack nears goal or a shot goes in. Match events set off reactions on top.

const BUS := &"Crowd"

# Loudness in dB. The files all have the same level, so these are the whole mix.
const MURMUR_CALM := -15.0
const MURMUR_TENSE := -13.0
const BUZZ_TENSE := -11.0
const SILENT := -60.0
const LEVELS := {
	&"crowd_goal": 1.0, &"crowd_point": -6.0, &"crowd_ooh": -6.0, &"crowd_groan": -9.0,
	&"crowd_applause": -7.0,
}
## The away support is smaller, so its scores are quieter by this much.
const AWAY_LEVEL := -3.0

const TENSE_FROM := 380.0   # px from halfway at which an attack starts to lift the crowd
const TENSE_FULL := 800.0
const SHOT_TENSION := 0.45  # added while a shot is in the air
const RISE := 1.4           # tension gained per second at most …
const FALL := 0.35          # … and lost: a crowd takes longer to settle
const REST_BETWEEN := 1.2   # seconds before another small reaction, so they don't pile up
const NEAR_MISS := 2.5      # a wide within this many goal half-widths of the centre is close

## How loud each size of ground is, in dB, when full.
const GROUND_LEVELS := {
	MatchOccasion.Ground.PARISH: -10.0, MatchOccasion.Ground.TOWN: -5.0,
	MatchOccasion.Ground.COUNTY: 0.0, MatchOccasion.Ground.NATIONAL: 1.5,
}
const USUAL_FILL := 0.88      # share of the places filled that the levels are set for

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

## How worked up the crowd is, 0 to 1.
var tension := 0.0

var _ball: Ball = null
var _murmur: AudioStreamPlayer = null
var _buzz: AudioStreamPlayer = null
var _reactions: Dictionary = {}   # sound → AudioStreamPlayer
var _rest := 0.0
var _size := 0.0      # dB for how many are there
var _away := AWAY_LEVEL


func _ready() -> void:
	_murmur = _add_player(SoundTakes.loop(&"crowd_murmur"), MURMUR_CALM)
	_buzz   = _add_player(SoundTakes.loop(&"crowd_buzz"), SILENT)
	_murmur.play()
	_buzz.play()
	for sound: StringName in LEVELS:
		_reactions[sound] = _add_player(SoundTakes.stream(sound, 1.04), LEVELS[sound])


## Watch `ball` for how close each attack gets.
func follow(ball: Ball) -> void:
	_ball = ball


## Sound like the crowd at `occasion`: a few hundred at a rail, or eighty thousand.
func fill(occasion: MatchOccasion) -> void:
	_size = GROUND_LEVELS[occasion.ground] + linear_to_db(occasion.filled / USUAL_FILL)
	# On neutral ground neither side is louder.
	_away = lerpf(AWAY_LEVEL * 2.0, 0.0, clampf(occasion.away_share / 0.5, 0.0, 1.0))


## Nobody has come, so there is nothing to hear.
func silence() -> void:
	set_process(false)
	for child in get_children():
		(child as AudioStreamPlayer).stop()
		(child as AudioStreamPlayer).stream = null
	_reactions.clear()


## `team` scored: a goal, or else a point.
func react_score(team: int, is_goal: bool) -> void:
	cued.emit(&"react_score", [team, is_goal])
	var support := 0.0 if team == 0 else _away
	_react(&"crowd_goal" if is_goal else &"crowd_point", support, true)
	tension = 1.0 if is_goal else maxf(tension, 0.6)


## A save.
func react_near_miss() -> void:
	cued.emit(&"react_near_miss", [])
	_react(&"crowd_ooh")


## A shot went wide, crossing the end line at `y`.
func react_wide(y: float) -> void:
	cued.emit(&"react_wide", [y])
	if absf(y) <= PitchGeometry.GOAL_HW * NEAR_MISS:
		_react(&"crowd_ooh")
	else:
		_react(&"crowd_groan")


## A foul.
func react_foul() -> void:
	cued.emit(&"react_foul", [])
	_react(&"crowd_groan")


## Half time or full time.
func react_break() -> void:
	cued.emit(&"react_break", [])
	_react(&"crowd_applause", 0.0, true)


## `team` has won a competition.
func react_win(team: int) -> void:
	cued.emit(&"react_win", [team])
	_react(&"crowd_goal", 0.0 if team == 0 else _away, true)


func _process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	var target := _target_tension()
	tension = move_toward(tension, target, (RISE if target > tension else FALL) * delta)
	_murmur.volume_db = _size + lerpf(MURMUR_CALM, MURMUR_TENSE, tension)
	# In loudness, not dB, so that it fades up evenly from nothing.
	_buzz.volume_db = maxf(SILENT, _size + BUZZ_TENSE + linear_to_db(tension))


## How worked up the crowd should be: by how near goal the team on the ball has got, and more
## for a shot. The ball at a team's own end lifts nobody.
func _target_tension() -> float:
	if _ball == null or _ball.replay_frozen or _ball.last_touch_team == -1:
		return 0.0
	var forward := _ball.global_position.x * signf(Referee.attack_goal_x(_ball.last_touch_team))
	var near := clampf(inverse_lerp(TENSE_FROM, TENSE_FULL, forward), 0.0, 1.0)
	if _ball.ball_state == Ball.State.FLYING and _ball.shooter != null:
		near += SHOT_TENSION
	return minf(near, 1.0)


## Set off `sound`. Unless it is `certain`, it is skipped when they have only just reacted.
func _react(sound: StringName, offset: float = 0.0, certain: bool = false) -> void:
	if _reactions.is_empty() or (_rest > 0.0 and not certain):
		return
	_rest = REST_BETWEEN
	var player: AudioStreamPlayer = _reactions[sound]
	player.volume_db = LEVELS[sound] + _size + offset
	player.play()


func _add_player(stream: AudioStream, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = level
	player.bus = BUS
	player.max_polyphony = 2
	add_child(player)
	return player
