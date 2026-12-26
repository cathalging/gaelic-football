class_name FoulAdvantage
extends RefCounted
## FoulAdvantage — whether a foul is whistled or played on. Pure rules: match_scene reports
## who has the ball each frame and acts on the ruling.
##
## After a foul the referee watches for a moment. If the fouled team has the ball, or
## gathers it, there is advantage and play goes on; otherwise it is a free. If they lose the
## ball during the advantage, play is called back for the free.

enum Ruling {
	NONE,        ## nothing new
	ADVANTAGE,   ## the fouled team has the ball: play on
	FREE,        ## no advantage: free kick
	CALL_BACK,   ## the advantage was lost: free kick back at the foul
	OVER,        ## the advantage was used, and the foul is forgotten
}

enum _Phase { CLOSED, WATCHING, ADVANTAGE }

## How long the fouled team has to gather the ball before the whistle goes.
const WATCH_TIME := 0.7
## How long after that losing the ball brings play back.
const ADVANTAGE_TIME := 3.0
## A pass or shot still in the air at that point is waited for, up to this long in all.
const LONGEST_ADVANTAGE := 5.0

var team := -1                  ## the fouled team
var spot := Vector2.ZERO        ## where the free would be taken
var card := Referee.Card.NONE   ## the card that goes with the free

var _phase := _Phase.CLOSED
var _time := 0.0


## A foul on `fouled_team` at `at`. It replaces any earlier one still open.
func open(fouled_team: int, at: Vector2, with_card: Referee.Card) -> void:
	team   = fouled_team
	spot   = at
	card   = with_card
	_phase = _Phase.WATCHING
	_time  = 0.0


func close() -> void:
	_phase = _Phase.CLOSED


func is_open() -> bool:
	return _phase != _Phase.CLOSED


## Advance by `delta`. `holder` is the team holding the ball, or -1 if nobody is.
func update(delta: float, holder: int) -> Ruling:
	if _phase == _Phase.CLOSED:
		return Ruling.NONE
	_time += delta
	if holder != -1 and holder != team:
		return lose_ball()
	if _phase == _Phase.WATCHING:
		if holder == team:
			_phase = _Phase.ADVANTAGE
			_time  = 0.0
			return Ruling.ADVANTAGE
		return lose_ball() if _time >= WATCH_TIME else Ruling.NONE
	if (_time >= ADVANTAGE_TIME and holder == team) or _time >= LONGEST_ADVANTAGE:
		close()
		return Ruling.OVER
	return Ruling.NONE


## The fouled team no longer has the ball, or put it out of play. Closes the foul.
func lose_ball() -> Ruling:
	if _phase == _Phase.CLOSED:
		return Ruling.NONE
	var ruling := Ruling.CALL_BACK if _phase == _Phase.ADVANTAGE else Ruling.FREE
	close()
	return ruling
