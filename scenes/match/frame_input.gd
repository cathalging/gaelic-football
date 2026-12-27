class_name FrameInput
extends PlayerInput
## FrameInput — a seat driven by InputFrames and not by a device: somebody at another computer, or
## in a GuestMatch the person here, whose player is moved from the frames that were sent.
##
## At the host, frames wait in a short queue and one is used each physics step, so a button is
## held for as long as the person held it, however unevenly the network delivers.

const LONGEST_QUEUE := 30
const TRIM_EVERY := 60        # steps in which the queue was never empty before it is shortened
const LET_GO_AFTER := 20      # steps without news before the person counts as pressing nothing
## Most seconds the match is wound back to judge a press by what the person saw.
const MOST_LAG := 0.25
const STEP := 1.0 / 60.0

## The frame in use now.
var frame := InputFrame.new()
## The step the match is at, kept up to date by MatchBroadcast.
var step := 0

var _before := 0               # the buttons of the frame before this one
var _queue: Array[InputFrame] = []
var _newest := 0
var _least := 0                # the shortest the queue has been lately …
var _steps := 0                # … and for how long that has been counted
var _starved := 0
var _tackles: Array[Array] = []   # [phase, chance] on each of the last few steps


func _ready() -> void:
	process_physics_priority = 1000   # after everyone has read this step's frame


func _input(_event: InputEvent) -> void:
	pass


## Frames have arrived. Those seen before are dropped.
func take(frames: Array[InputFrame]) -> void:
	for f in frames:
		if f.seq > _newest and _queue.size() < LONGEST_QUEUE:
			_newest = f.seq
			_queue.append(f)


## Use `next` from now on.
func use(next: InputFrame, buttons_before: int) -> void:
	_before = buttons_before
	frame = next
	is_keyboard = next.is_mouse


func _physics_process(_delta: float) -> void:
	_before = frame.buttons
	_least = mini(_least, _queue.size())
	_steps += 1
	if _steps >= TRIM_EVERY:
		if _least > 1 and _queue[0].buttons == _queue[1].buttons:
			_queue.pop_front()
		_least = _queue.size()
		_steps = 0
	if not _queue.is_empty():
		_starved = 0
		use(_queue.pop_front(), _before)
	else:
		_least = 0
		_starved += 1
		if _starved == LET_GO_AFTER:
			var quiet := InputFrame.new()
			quiet.seq = frame.seq
			quiet.seen = frame.seen
			quiet.is_mouse = frame.is_mouse
			quiet.aim = frame.aim
			frame = quiet
	lag = clampf((step + 1 - frame.seen) * STEP, 0.0, MOST_LAG)


func release_all() -> void:
	_queue.clear()
	_before = 0
	frame.buttons = 0
	frame.move = Vector2.ZERO
	_tackles.clear()


func pressed(action: String) -> bool:
	return frame.is_pressed(action)


func just_pressed(action: String) -> bool:
	var i := InputFrame.ACTIONS.find(action)
	return frame.is_pressed(action) and _before >> i & 1 == 0


func move_vector() -> Vector2:
	return frame.move


func right_stick() -> Vector2:
	return frame.stick


func aim_spot(_player: CanvasItem) -> Vector2:
	return frame.aim


# ── What they saw ─────────────────────────────────────────────────────────────

## Keep what the ring showed this step and what a press would have done.
func remember_tackle(phase: TackleRules.Phase, chance: TackleRules.Chance) -> void:
	_tackles.append([phase, chance])
	if _tackles.size() > ceili(MOST_LAG / STEP) + 1:
		_tackles.pop_front()


func forget_tackles() -> void:
	_tackles.clear()


## The [phase, chance] the person was looking at when they pressed.
func tackle_seen() -> Array:
	if _tackles.is_empty():
		return [TackleRules.Phase.NONE, TackleRules.Chance.NONE]
	return _tackles[maxi(_tackles.size() - maxi(roundi(lag / STEP), 1), 0)]
