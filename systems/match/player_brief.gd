class_name PlayerBrief
extends RefCounted
## PlayerBrief — what one place in a team is asked to do for a match: where it lines out, which
## line that makes it, who it marks and how it attacks. Formation.briefs() works them out from
## both teams' tactics. TeamPlanner, the played match and MatchRunner read them.

## Home spots on the pitch: for restarts, and what the team shape is built from with and
## without the ball. The last two differ from the first only for a player told to attack or hold.
var home := Vector2.ZERO
var attack_home := Vector2.ZERO
var defend_home := Vector2.ZERO

## The line they play in, and the one they join when their team attacks.
var line := Formation.Line.MIDFIELD
var attack_line := Formation.Line.MIDFIELD
var duty := Formation.Duty.BALANCED

## Jersey of the opponent they line out against, and whether they mark them.
var opponent := 0
var marks := false

## Their turn in the order the forwards make runs, or -1, and how many are taking turns.
var run_slot := -1
var runners := 0


## The PlayerData.position that suits them.
func role() -> String:
	return Formation.ROLES[line]


## True for a player who holds a forward's place when their team attacks, and makes runs.
func is_forward() -> bool:
	return attack_line >= Formation.Line.HALF_FORWARD


func is_inside_forward() -> bool:
	return attack_line == Formation.Line.FULL_FORWARD


## True for a player who stays at home when their team breaks forward.
func is_rest_defender() -> bool:
	if line == Formation.Line.FULL_BACK:
		return duty != Formation.Duty.ATTACK
	return line == Formation.Line.HALF_BACK and duty == Formation.Duty.HOLD


## The share of their runs that go in behind the defence, for a team whose share is `directness`.
func run_directness(directness: float) -> float:
	match duty:
		Formation.Duty.HOLD:   return 0.0
		Formation.Duty.ATTACK: return 1.0
	return directness
