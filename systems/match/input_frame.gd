class_name InputFrame
extends RefCounted
## InputFrame — what one person pressed in one physics step of a match, small enough to send to the
## computer that runs it. The person's own computer uses the same frames to show their player
## moving at once, so both sides work from the very same numbers.

## The order is that of the bits in `buttons`, so adding one at the end is all a new action needs.
const ACTIONS: Array[String] = [
	"pass", "shoot", "sprint", "solo", "tackle", "jockey", "switch_player", "goal", "team_press",
	"quick_attack", "quick_press", "quick_sit_back",
]
const BYTES := 18
## Most frames in one packet. Each packet repeats the last few, so that a lost one costs nothing.
const MOST := 12

const _MOUSE_BIT := 15
const _SIDE := 127.0

## Counts up by one each step.
var seq := 0
## The step of the match they were looking at when they pressed.
var seen := 0
var buttons := 0
## They aim with a mouse, at `aim`.
var is_mouse := false
var move := Vector2.ZERO
var aim := Vector2.ZERO
var stick := Vector2.ZERO


## What `input` holds now, for whoever controls `player` (or null).
static func sample(input: PlayerInput, player: CanvasItem, number: int, seen_step: int) -> InputFrame:
	var f := InputFrame.new()
	f.seq = number
	f.seen = seen_step
	for i in ACTIONS.size():
		if input.pressed(ACTIONS[i]):
			f.buttons |= 1 << i
	f.is_mouse = input.is_keyboard
	f.move = input.move_vector()
	f.stick = input.right_stick()
	if f.is_mouse and player != null:
		f.aim = input.aim_spot(player)
	return read_all(write_all([f]))[0]   # rounded as it will be at the other end


func is_pressed(action: String) -> bool:
	var i := ACTIONS.find(action)
	return i != -1 and buttons >> i & 1 == 1


## Whether this moves a player who would otherwise go where the team needs them (AIPlayer.is_following_play()).
func steers() -> bool:
	return move != Vector2.ZERO or is_pressed("jockey") or is_pressed("sprint")


static func write_all(frames: Array[InputFrame]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(frames.size() * BYTES)
	for i in frames.size():
		var f := frames[i]
		var at := i * BYTES
		out.encode_u32(at, f.seq)
		out.encode_u32(at + 4, f.seen)
		out.encode_u16(at + 8, f.buttons | int(f.is_mouse) << _MOUSE_BIT)
		out.encode_s8(at + 10, roundi(clampf(f.move.x, -1.0, 1.0) * _SIDE))
		out.encode_s8(at + 11, roundi(clampf(f.move.y, -1.0, 1.0) * _SIDE))
		out.encode_s16(at + 12, roundi(clampf(f.aim.x, -30000.0, 30000.0)))
		out.encode_s16(at + 14, roundi(clampf(f.aim.y, -30000.0, 30000.0)))
		out.encode_s8(at + 16, roundi(clampf(f.stick.x, -1.0, 1.0) * _SIDE))
		out.encode_s8(at + 17, roundi(clampf(f.stick.y, -1.0, 1.0) * _SIDE))
	return out


## The frames in a packet, or none if it isn't one. Any bytes at all are safe.
static func read_all(data: PackedByteArray) -> Array[InputFrame]:
	var out: Array[InputFrame] = []
	if data.size() % BYTES != 0 or data.size() > MOST * BYTES:
		return out
	for at in range(0, data.size(), BYTES):
		var f := InputFrame.new()
		f.seq = data.decode_u32(at)
		f.seen = data.decode_u32(at + 4)
		var bits := data.decode_u16(at + 8)
		f.buttons = bits & ((1 << ACTIONS.size()) - 1)
		f.is_mouse = bits >> _MOUSE_BIT == 1
		f.move = (Vector2(data.decode_s8(at + 10), data.decode_s8(at + 11)) / _SIDE).limit_length(1.0)
		f.aim = Vector2(data.decode_s16(at + 12), data.decode_s16(at + 14))
		f.stick = (Vector2(data.decode_s8(at + 16), data.decode_s8(at + 17)) / _SIDE).limit_length(1.0)
		out.append(f)
	return out
