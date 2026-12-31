class_name QuickTactics
extends RefCounted
## QuickTactics — what somebody playing can ask of their whole team with one press, while play goes on:
## attack, press or sit back. It is laid over the team's own tactics until they press the same again
## (see MatchSquad.ask_for), so whatever a manager has set up is still there underneath.
##
## Each has to cost as much as it gives, or there would be one right answer. Measured with
## tools/tactics/measure.gd, as "quick 1" to "quick 3".

enum Kind { NONE, ATTACK, PRESS, SIT_BACK }

## The lines that go forward to attack, but for anybody told to stay at home.
const PUSH_UP: Array[Formation.Line] = [Formation.Line.HALF_BACK, Formation.Line.MIDFIELD]

## The input action that asks for each.
const ACTIONS: Dictionary[String, Kind] = {
	"quick_attack": Kind.ATTACK, "quick_press": Kind.PRESS, "quick_sit_back": Kind.SIT_BACK,
}
## What the HUD calls them.
const NAMES: Array[String] = ["", "Attack", "Press", "Sit back"]


## Change `t`, which must be a copy, to suit.
static func apply(t: TacticsData, kind: Kind) -> void:
	match kind:
		Kind.ATTACK:   # everybody forward, and the ball in behind
			t.runner_count     = 5
			t.directness       = maxf(t.directness, 0.7)
			t.support_distance = maxf(t.support_distance, 150.0)
			t.track_back       = minf(t.track_back, -150.0)
			_push_up(t)
		Kind.PRESS:    # in on the carrier at once, two at a time
			t.press_patience   = minf(t.press_patience, 0.8)
			t.contain_distance = minf(t.contain_distance, 65.0)
			t.double_up        = 1.0
			t.track_back       = minf(t.track_back, -80.0)
		Kind.SIT_BACK: # forwards back to help, nobody drawn out, and only a couple go up when it is won
			t.press_patience     = maxf(t.press_patience, 1.7)
			t.contain_distance   = maxf(t.contain_distance, 100.0)
			t.double_up          = 0.0
			t.mark_goalside_far  = maxf(t.mark_goalside_far, 150.0)
			t.track_back         = maxf(t.track_back, 220.0)
			t.runner_count       = mini(t.runner_count, 3)


static func _push_up(t: TacticsData) -> void:
	var places := Formation.places_of(t)
	var duties: Array[int] = [Formation.Duty.BALANCED]
	for i in range(1, Formation.SIZE):
		var duty := Formation.duty_of(t, i)
		if duty == Formation.Duty.BALANCED and Formation.line_of(i, places[i]) in PUSH_UP:
			duty = Formation.Duty.ATTACK
		duties.append(duty)
	t.duties = duties   # a new list, as a copy of the tactics shares the old one
