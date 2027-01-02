class_name MatchSnapshot
extends RefCounted
## MatchSnapshot — everything a computer needs to show one step of a match that another one runs,
## packed into a few hundred bytes. MatchBroadcast fills one from the match, and GuestMatch shows it.
##
## It is what is on show and not the state of the match: nobody could carry on from it. Raise
## LiveSession.PROTOCOL and CareerSession.PROTOCOL when the layout changes.

const PLAYERS := 30
const NOBODY := 255

## What is going on with a player, one bit each. JOCKEYING is shielding, for whoever has the ball. LEAP and RING are where larger numbers start.
enum Mark {
	STUNNED = 1, JOCKEYING = 2, TACKLE_SPENT = 4, WINDING_UP = 8, CATCH_ON = 16, CALLING = 32,
	OPEN = 64, DOWN = 128, LEAP = 256, RING = 4096, RUNNING = 32768,
}
const LEAP_STEPS := 15
const NO_BLOCK := 9.0   # sent for a Seat.block_left of INF

const _PX := 16.0   # parts of a pixel in a position


## A person's player.
class Seat:
	## Place in the list of all players, or NOBODY.
	var player := NOBODY
	## The last InputFrame used for this step.
	var used := 0
	var stamina := 0.0
	var steps := 0.0
	## Only the person moves them, so that their computer can foretell where they go.
	var is_steered := false
	## They could, but have let go, and the player keeps their place in the team.
	var is_following := false
	## Taking a set piece: they can turn, but not run.
	var is_taker := false
	var can_kick := true
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var facing := Vector2.RIGHT
	var dash_time := 0.0
	var dash_wait := 0.0
	var dash_speed := 0.0
	var dash_dir := Vector2.RIGHT
	var solo_slow := 0.0
	## Where the team needs them (Player Career), or Vector2.INF.
	var place := Vector2.INF
	## Seconds until the kick they could block (AIPlayer.block_left), or INF.
	var block_left := INF
	## How much they have done of what the manager asked for (MatchTargets).
	var target_done := 0
	## For a person in goal: a shot is on its way or being lined up, and they can see its side
	## (AIPlayer.has_to_save()).
	var is_shot_at := false
	var has_to_save := false
	## At their own restart: the player they would send on a run now, in the list of all players, or NOBODY, and where to.
	var runner := NOBODY
	var run_to := Vector2.ZERO
	## Where they want a free or a kickout to land (AIPlayer.crosshair), or Vector2.INF.
	var crosshair := Vector2.INF


var step := 0
## Steps of match in each sixtieth of a second.
var speed := 1
var is_replay := false
## Open play, with neither a stop nor half time.
var is_live := false
var half := 1
var clock := 0.0

var ball_position := Vector2.ZERO
var ball_height := 0.0
var ball_velocity := Vector2.ZERO
var ball_climb := 0.0
var ball_curl := Vector2.ZERO
## Times the usual length of this step (see ShotPace).
var pace := 1.0
var ball_state := 0
var ball_held := false
var is_shot := false
## Worth two if it goes over, and placed for a 45 (Ball).
var is_two := false
var is_45 := false
var is_kickout := false       # not outside the arc yet
var last_touch := -1
## There is a contest for the ball in the air (HighBall).
var is_high_ball := false
## Place of the carrier in the list of all players, or NOBODY.
var carrier := NOBODY
var ring_fill := 0.0
## Their stamina, or below 0 when it isn't shown (AIPlayer.shows_dash).
var carrier_dash := -1.0

var official_position := Vector2.ZERO
var official_pose := 0

var positions := PackedVector2Array()
var facings := PackedFloat32Array()   # angles
var poses := PackedInt32Array()
var marks := PackedInt32Array()
var seats: Array[Seat] = []


func to_bytes() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(step)
	b.put_u8(speed)
	b.put_u8(int(is_replay) | int(is_live) << 1 | int(ball_held) << 2 | int(is_shot) << 3
			| int(is_high_ball) << 4 | ball_state << 5)
	b.put_u8(half | int(is_kickout) << 3 | (last_touch + 1) << 4 | int(is_two) << 6 | int(is_45) << 7)
	b.put_float(clock)
	_put_spot(b, ball_position)
	b.put_float(ball_height)
	b.put_float(ball_velocity.x)
	b.put_float(ball_velocity.y)
	b.put_float(ball_climb)
	b.put_half(ball_curl.x)
	b.put_half(ball_curl.y)
	b.put_u8(roundi(pace * 100.0))
	b.put_u8(carrier)
	b.put_u8(roundi(clampf(ring_fill, 0.0, 1.0) * 255.0))
	b.put_u8(255 if carrier_dash < 0.0 else roundi(clampf(carrier_dash, 0.0, 1.0) * 200.0))
	_put_spot(b, official_position)
	b.put_u16(official_pose)
	for i in PLAYERS:
		_put_spot(b, positions[i])
		b.put_u8(roundi(facings[i] / TAU * 256.0) & 255)
		b.put_u16(poses[i])
		b.put_u16(marks[i])
	b.put_u8(seats.size())
	for s in seats:
		b.put_u8(s.player)
		b.put_u32(s.used)
		b.put_u8(roundi(clampf(s.stamina, 0.0, 1.0) * 255.0))
		b.put_u8(roundi(clampf(s.steps, 0.0, 6.0) * 40.0))
		b.put_u8(int(s.is_steered) | int(s.is_taker) << 1 | int(s.can_kick) << 2 | int(s.place.is_finite()) << 3
				| int(s.is_shot_at) << 4 | int(s.has_to_save) << 5 | int(s.is_following) << 6
				| int(s.crosshair.is_finite()) << 7)
		for v: Vector2 in [s.position, s.velocity, s.dash_dir]:
			b.put_float(v.x)
			b.put_float(v.y)
		b.put_half(s.facing.angle())
		b.put_half(s.dash_time)
		b.put_half(s.dash_wait)
		b.put_half(s.dash_speed)
		b.put_half(s.solo_slow)
		_put_spot(b, s.place if s.place.is_finite() else Vector2.ZERO)
		b.put_u8(mini(s.target_done, 255))
		b.put_half(clampf(s.block_left, -1.0, NO_BLOCK))
		b.put_u8(s.runner)
		_put_spot(b, s.run_to)
		_put_spot(b, s.crosshair if s.crosshair.is_finite() else Vector2.ZERO)
	return b.data_array


## The snapshot in a packet, or null if it isn't one.
static func from_bytes(data: PackedByteArray) -> MatchSnapshot:
	const HEAD := 45
	const EACH := 9
	const SEAT := 58
	var seats_at := HEAD + PLAYERS * EACH
	if data.size() <= seats_at or data[seats_at] > MatchConfig.MAX_SEATS \
			or data.size() != seats_at + 1 + data[seats_at] * SEAT:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var s := MatchSnapshot.new()
	s.step = b.get_u32()
	s.speed = clampi(b.get_u8(), 1, 8)
	var bits := b.get_u8()
	s.is_replay = bits & 1 == 1
	s.is_live = bits >> 1 & 1 == 1
	s.ball_held = bits >> 2 & 1 == 1
	s.is_shot = bits >> 3 & 1 == 1
	s.is_high_ball = bits >> 4 & 1 == 1
	s.ball_state = mini(bits >> 5, Ball.State.size() - 1)
	bits = b.get_u8()
	s.half = bits & 7
	s.is_kickout = bits >> 3 & 1 == 1
	s.last_touch = clampi((bits >> 4 & 3) - 1, -1, 1)
	s.is_two = bits >> 6 & 1 == 1
	s.is_45 = bits >> 7 & 1 == 1
	s.clock = _number(b.get_float())
	s.ball_position = _get_spot(b)
	s.ball_height = _number(b.get_float())
	s.ball_velocity = Vector2(_number(b.get_float()), _number(b.get_float()))
	s.ball_climb = _number(b.get_float())
	s.ball_curl = Vector2(_number(b.get_half()), _number(b.get_half()))
	s.pace = clampf(b.get_u8() / 100.0, ShotPace.SLOWEST, 1.0)
	s.carrier = _player_number(b.get_u8())
	s.ring_fill = b.get_u8() / 255.0
	var dash := b.get_u8()
	s.carrier_dash = dash / 200.0 if dash <= 200 else -1.0
	s.official_position = _get_spot(b)
	s.official_pose = b.get_u16()
	for i in PLAYERS:
		s.positions.append(_get_spot(b))
		s.facings.append(b.get_u8() * TAU / 256.0)
		s.poses.append(b.get_u16())
		s.marks.append(b.get_u16())
	for i in b.get_u8():
		var seat := Seat.new()
		seat.player = _player_number(b.get_u8())
		seat.used = b.get_u32()
		seat.stamina = b.get_u8() / 255.0
		seat.steps = b.get_u8() / 40.0
		bits = b.get_u8()
		seat.is_steered = bits & 1 == 1
		seat.is_taker = bits >> 1 & 1 == 1
		seat.can_kick = bits >> 2 & 1 == 1
		seat.is_shot_at = bits >> 4 & 1 == 1
		seat.has_to_save = bits >> 5 & 1 == 1
		seat.is_following = bits >> 6 & 1 == 1
		seat.position = Vector2(_number(b.get_float()), _number(b.get_float()))
		seat.velocity = Vector2(_number(b.get_float()), _number(b.get_float()))
		seat.dash_dir = Vector2(_number(b.get_float()), _number(b.get_float()))
		seat.facing = Vector2.from_angle(_number(b.get_half()))
		seat.dash_time = _number(b.get_half())
		seat.dash_wait = _number(b.get_half())
		seat.dash_speed = _number(b.get_half())
		seat.solo_slow = _number(b.get_half())
		var place := _get_spot(b)
		seat.place = place if bits >> 3 & 1 == 1 else Vector2.INF
		seat.target_done = b.get_u8()
		var block_left := _number(b.get_half())
		seat.block_left = block_left if block_left < NO_BLOCK else INF
		seat.runner = _player_number(b.get_u8())
		seat.run_to = _get_spot(b)
		var crosshair := _get_spot(b)
		seat.crosshair = crosshair if bits >> 7 & 1 == 1 else Vector2.INF
		s.seats.append(seat)
	return s


static func _put_spot(b: StreamPeerBuffer, spot: Vector2) -> void:
	b.put_16(clampi(roundi(spot.x * _PX), -32768, 32767))
	b.put_16(clampi(roundi(spot.y * _PX), -32768, 32767))


static func _get_spot(b: StreamPeerBuffer) -> Vector2:
	return Vector2(b.get_16(), b.get_16()) / _PX


static func _number(value: float) -> float:
	return value if is_finite(value) else 0.0


static func _player_number(value: int) -> int:
	return value if value < PLAYERS else NOBODY
