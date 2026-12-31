class_name CrowdAudio
extends Node
## CrowdAudio — everything heard from the stands. Presentation only.
##
## Two recordings run all through the match: a murmur, and a louder buzz that rises over it as
## an attack nears goal or a shot goes in. Match events set off reactions on top, from the side they
## please and the side they don't.
##
## `stakes` (see CrowdMood) is what makes a close finish sound like one: play far from goal is watched
## in a hush, a shot in the air in near silence, and whatever comes of it is louder.

const BUS := &"Crowd"

# Loudness in dB. The files all have the same level, so these are the whole mix.
const MURMUR_CALM := -15.0
const MURMUR_TENSE := -13.0
const BUZZ_TENSE := -11.0
const MURMUR_HUSHED := -27.0
const SILENT := -60.0
const LEVELS := {
	&"crowd_goal": 1.0, &"crowd_point": -6.0, &"crowd_ooh": -6.0, &"crowd_groan": -9.0,
	&"crowd_applause": -7.0, &"crowd_roar": -2.0, &"crowd_cheer": -9.0, &"crowd_clap": -10.0,
}
## dB on top of every reaction when everything hangs on it, and on the biggest of days.
const STAKES_LEVEL := 2.0
const PASSION_LEVEL := 1.5
## The groans of one side under the cheers of the other.
const UNDER := -6.0
## The away support is smaller, so its scores are quieter by this much.
const AWAY_LEVEL := -3.0

const TENSE_FROM := PitchGeometry.HALF_LENGTH - 520.0   # px from halfway at which an attack starts to lift the crowd
const TENSE_FULL := PitchGeometry.HALF_LENGTH - 100.0
const SHOT_TENSION := 0.45  # added while a shot is in the air
const RISE := 1.4           # tension gained per second at most …
const FALL := 0.35          # … and lost: a crowd takes longer to settle
const LULL := 0.6           # of a full hush while play is far from goal in a finish that couldn't be closer
const HUSH_RATE := 1.6      # how fast a hush falls and lifts, per second
const HUM := 0.16           # tension that never leaves a final
const REST_WON_BALL := 14.0 # seconds before the crowd cheers another ball won …
const REST_IN_DANGER := 5.0 # … or only this many when their own goal was in danger
const LETTING_GO := 3.0     # seconds after a big reaction before they can go quiet again, and after a small one
const LETTING_GO_SMALL := 1.0
const LET_OUT := 60.0       # px that a free is carried before the crowd knows it isn't a shot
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
## How much hangs on the next score, 0 to 1. The match says so with set_stakes().
var stakes := 0.0
## What the day means, 0 to 1. See CrowdMood.passion().
var passion := 0.0
## How quiet they have gone, 0 to 1.
var hush := 0.0

var _ball: Ball = null
var _murmur: AudioStreamPlayer = null
var _buzz: AudioStreamPlayer = null
var _reactions: Dictionary = {}   # sound → AudioStreamPlayer
var _rest := 0.0
var _won_rest := 0.0
var _letting_go := 0.0
var _breath_at := INF   # x of a free or penalty the crowd is holding its breath for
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
	passion = CrowdMood.passion(occasion)
	# On neutral ground neither side is louder.
	_away = lerpf(AWAY_LEVEL * 2.0, 0.0, clampf(occasion.away_share / 0.5, 0.0, 1.0))


## Nobody has come, so there is nothing to hear.
func silence() -> void:
	set_process(false)
	for child in get_children():
		(child as AudioStreamPlayer).stop()
		(child as AudioStreamPlayer).stream = null
	_reactions.clear()


## Something has changed how much hangs on the next score.
func set_stakes(now: float) -> void:
	if is_equal_approx(now, stakes):
		return
	cued.emit(&"set_stakes", [now])
	stakes = clampf(now, 0.0, 1.0)


## `team` scored: a goal, or else a point. `turns_it` if it levelled a close finish or won the lead.
func react_score(team: int, is_goal: bool, is_two: bool = false, turns_it: bool = false) -> void:
	cued.emit(&"react_score", [team, is_goal, is_two, turns_it])
	_react(&"crowd_goal" if is_goal else &"crowd_roar" if is_two or turns_it else &"crowd_point",
			_support(team), true)
	if is_goal or turns_it:
		_join_in(&"crowd_groan", _support(1 - team) + UNDER)
	tension = 1.0 if is_goal or turns_it else maxf(tension, 0.6)


## `team`'s keeper saved a shot: at full stretch, or else without much trouble.
func react_save(team: int, is_great: bool) -> void:
	cued.emit(&"react_save", [team, is_great])
	if _react(&"crowd_roar" if is_great else &"crowd_cheer", _support(team), is_great):
		_join_in(&"crowd_ooh", _support(1 - team))


## A shot by `team` went wide, crossing the end line at `y`.
func react_wide(y: float, team: int) -> void:
	cued.emit(&"react_wide", [y, team])
	var is_close := is_near_miss(y)
	# Both sides gasp at a near thing. Only one is sorry to see the ball sail well wide.
	if _react(&"crowd_ooh" if is_close else &"crowd_groan", 0.0 if is_close else _support(team)) and stakes > 0.0:
		_join_in(&"crowd_cheer", _support(1 - team))


## Whether a wide that crosses the end line at `y` was close.
static func is_near_miss(y: float) -> bool:
	return absf(y) <= PitchGeometry.GOAL_HW * NEAR_MISS


## A foul on one of `team`.
func react_foul(team: int) -> void:
	cued.emit(&"react_foul", [team])
	_react(&"crowd_groan", _support(team))


## `team` won the ball `depth` px from halfway, towards their own goal. The crowd only gets excited if it was
## needed. Returns whether they did.
func react_won_ball(team: int, depth: float) -> bool:
	var is_danger := depth >= CrowdMood.DANGER
	if _won_rest > (REST_WON_BALL - REST_IN_DANGER if is_danger else 0.0) or (not is_danger and stakes < 0.5):
		return false
	if not _react(&"crowd_cheer", _support(team)):
		return false
	cued.emit(&"react_won_ball", [team, depth])
	_won_rest = REST_WON_BALL
	return true


## The ball is thrown in for a half to start.
func react_start() -> void:
	cued.emit(&"react_start", [])
	if passion > 0.0:
		_react(&"crowd_roar", 0.0, true)
	else:
		_react(&"crowd_applause", UNDER, true)


## `team`'s supporters clap in time to lift them.
func clap_on(team: int) -> void:
	cued.emit(&"clap_on", [team])
	_join_in(&"crowd_clap", _support(team))


## Somebody stands over a penalty, or a free that matters, at `x`. Nobody makes a sound until it is
## struck and they know what came of it.
func hold_breath(x: float) -> void:
	cued.emit(&"hold_breath", [x])
	_breath_at = x


## Half time or full time.
func react_break() -> void:
	cued.emit(&"react_break", [])
	_react(&"crowd_applause", 0.0, true)


## `team` has won a competition.
func react_win(team: int) -> void:
	cued.emit(&"react_win", [team])
	_react(&"crowd_goal", _support(team), true)


func _process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	_won_rest = maxf(0.0, _won_rest - delta)
	_letting_go = maxf(0.0, _letting_go - delta)
	if _breath_at != INF and _is_free_over():
		_breath_at = INF
	var target := _target_tension()
	tension = move_toward(tension, target, (RISE if target > tension else FALL) * delta)
	hush = move_toward(hush, _target_hush(), HUSH_RATE * delta)
	_murmur.volume_db = _size + lerpf(lerpf(MURMUR_CALM, MURMUR_TENSE, tension), MURMUR_HUSHED, hush)
	# In loudness, not dB, so that it fades up evenly from nothing.
	_buzz.volume_db = maxf(SILENT, _size + BUZZ_TENSE + (stakes * STAKES_LEVEL + passion * PASSION_LEVEL) * tension
			+ linear_to_db(tension * (1.0 - hush)))


## How worked up the crowd should be: by how near goal the team on the ball has got, and more
## for a shot. The ball at a team's own end lifts nobody.
func _target_tension() -> float:
	if _ball == null or _ball.replay_frozen or _ball.last_touch_team == -1:
		return 0.0
	var near := _danger()
	if _is_shot_in_air():
		near += SHOT_TENSION
	# Fewer are there to lift the visitors.
	return clampf(near * db_to_linear(_support(_ball.last_touch_team) * 0.5), HUM * passion, 1.0)


## How quiet they should be.
func _target_hush() -> float:
	if _ball == null or _ball.replay_frozen:
		return 0.0
	if _breath_at != INF:
		return 1.0
	if _letting_go > 0.0:
		return 0.0
	return stakes * (1.0 if _is_shot_in_air() else LULL * (1.0 - _danger()))


## How near goal the team on the ball has got, 0 to 1.
func _danger() -> float:
	if _ball.last_touch_team == -1:
		return 0.0
	var forward := _ball.global_position.x * signf(Referee.attack_goal_x(_ball.last_touch_team))
	return clampf(inverse_lerp(TENSE_FROM, TENSE_FULL, forward), 0.0, 1.0)


func _is_shot_in_air() -> bool:
	return _ball.ball_state == Ball.State.FLYING and _ball.shooter != null


## Whether the free they were waiting for turned out to be no shot.
func _is_free_over() -> bool:
	if _ball == null or _is_shot_in_air():
		return _ball == null
	return _ball.ball_state != Ball.State.CARRIED or absf(_ball.global_position.x - _breath_at) > LET_OUT


## dB for the size of `team`'s support beside the home side's.
func _support(team: int) -> float:
	return 0.0 if team == 0 else _away


## Set off `sound`, unless they have only just reacted and it isn't `certain`. Returns whether they did.
func _react(sound: StringName, offset: float = 0.0, certain: bool = false) -> bool:
	if _reactions.is_empty() or (_rest > 0.0 and not certain):
		return false
	_rest = REST_BETWEEN
	_letting_go = maxf(_letting_go, LETTING_GO if certain else LETTING_GO_SMALL)
	_breath_at = INF
	_join_in(sound, offset)
	return true


## Add `sound` to whatever else is heard.
func _join_in(sound: StringName, offset: float) -> void:
	if _reactions.is_empty():
		return
	var player: AudioStreamPlayer = _reactions[sound]
	player.volume_db = LEVELS[sound] + _size + offset + stakes * STAKES_LEVEL + passion * PASSION_LEVEL
	player.play()


func _add_player(stream: AudioStream, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = level
	player.bus = BUS
	player.max_polyphony = 2
	add_child(player)
	return player
