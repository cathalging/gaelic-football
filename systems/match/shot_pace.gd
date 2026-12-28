class_name ShotPace
extends RefCounted
## ShotPace — how fast a match runs while a shot is being lined up. It eases down a little, for
## everybody in the match alike, so that the shooter can aim and a defender can see it coming and time
## a tackle. Play never stops, and nobody can hold it there: after LONGEST seconds it is back to normal.

const SLOWEST := 0.7
const LONGEST := 1.2   # real seconds
const EASE    := 0.15  # real seconds to slow down, or speed up again
## Real seconds more, once the ball is on its way to a person who has to dive for it.
const TO_SAVE := 0.8

## Times the usual speed.
var pace := 1.0

var _spent := 0.0


## Move on by `seconds` of real time. `is_wanted` is true while a shot that a person takes, or could
## stop, is being lined up.
func advance(seconds: float, is_wanted: bool, longest := LONGEST) -> void:
	_spent = _spent + seconds if is_wanted else 0.0
	var aim := SLOWEST if is_wanted and _spent < longest else 1.0
	pace = move_toward(pace, aim, seconds * (1.0 - SLOWEST) / EASE)
