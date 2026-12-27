class_name TacticsEffects
extends RefCounted
## TacticsEffects — what each tactical choice did in test matches, to show beside it. Measured, not
## promised: a team using it played a team balanced in everything, with equal players, and these
## are the differences from two balanced teams. In a real match the players and the other team's
## tactics count as well.
##
## After changing how tactics or the match play, measure again: see tools/tactics/measure.gd.

## One line to show: a change in one number. `good` is 1 for a gain, -1 for a cost, 0 for neither.
class Effect:
	var text := ""
	var good := 0


const MOST_SHOWN := 4
const NO_DIFFERENCE := "No clear gain or loss in test matches."
## What is measured, in the order of the numbers in MEASURED: how to say it, whether more is good
## (1), bad (-1) or neither (0), and the smallest change worth showing.
const NUMBERS: Array[Array] = [
	["points scored", 1, 0.9], ["points conceded", -1, 0.9], ["goals scored", 1, 0.5], ["goals conceded", -1, 0.5],
	["shots", 1, 1.0], ["shots against you", -1, 1.0], ["hand passes", 0, 2.0], ["kick passes", 0, 3.0],
	["balls won", 1, 0.8], ["balls won in their half", 1, 0.6], ["balls lost", -1, 0.8],
	["frees given away", -1, 0.3], ["% of kickouts kept", 1, 4.0], ["% possession", 1, 1.5],
	["points from balls won", 1, 0.8], ["metres further out for a shot", 0, 1.0],
	["% energy by full time", 1, 1.0],
]

## [kind, which, option] joined by a space → a change for each of NUMBERS.
const MEASURED: Dictionary[String, Array] = {
	"choice 0 0": [-1.2, 0.0, 0.0, 0.0, -1.7, 1.1, 0.0, 0.0, -1.1, -0.8, 0.9, -0.4, 2.7, -0.8, -1.3, 0.0, 4.0],
	"choice 0 2": [0.0, 0.0, 0.0, 0.0, 1.8, -1.2, 3.6, 0.0, 2.8, 4.2, 1.5, 0.3, 0.0, 0.8, 1.0, 0.0, -3.0],
	"choice 1 0": [0.0, 0.0, -0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"choice 1 2": [-1.3, 0.0, 0.0, 0.0, 0.0, 0.0, -2.2, 0.0, 0.0, 0.0, 0.8, 0.0, 0.0, 0.0, 0.0, -0.9, 0.0],
	"choice 2 0": [-1.4, 0.0, 0.0, -0.3, 0.7, 0.0, 0.0, -5.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9, -0.7, 0.0, 5.0],
	"choice 2 2": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -2.5, 0.0, 0.0, 0.0, 0.0, 0.0, 3.3, 0.0, 0.0, 0.0, -2.0],
	"choice 3 0": [0.0, 0.0, -0.4, 0.0, 0.0, 0.0, 2.8, 1.5, 0.0, -0.4, 0.0, 0.0, 0.0, -0.5, 0.0, -0.5, 0.0],
	"choice 3 2": [0.0, -1.6, 0.0, 0.0, -1.1, -0.7, 3.5, -3.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.8, 0.0, -0.5, 0.0],
	"choice 4 0": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.4, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"choice 4 2": [0.0, 0.0, 0.0, 0.0, -1.1, 0.0, -14.0, 8.5, 1.1, 0.0, 1.7, 0.0, 0.0, -1.7, 0.0, 0.0, 0.0],
	"choice 5 0": [0.0, 0.0, 0.8, 0.0, 0.0, -0.8, 0.0, 0.0, 1.1, 0.0, 1.5, 0.0, 0.0, 0.7, 0.0, -3.2, 0.0],
	"choice 5 2": [0.0, 0.0, -0.4, 0.0, 0.0, 0.0, -2.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.9, 0.0],
	"choice 6 0": [0.0, 0.0, 0.0, 0.0, 0.0, 1.9, 0.0, -1.6, -1.6, 0.0, 0.0, -1.1, 0.0, 0.0, -0.8, 0.0, 0.0],
	"choice 6 2": [0.0, 0.0, 0.0, 0.0, 0.0, -2.2, 0.0, 0.0, 1.9, 0.0, 1.1, 1.5, 0.0, 0.0, 0.0, 0.0, 0.0],
	"choice 7 0": [-1.2, -1.0, 0.0, 0.0, -1.7, 0.0, 0.0, -2.9, 0.0, -0.6, 0.0, 0.0, 0.0, -1.4, 0.0, -1.1, 0.0],
	"choice 7 2": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.4, 0.0, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0, -2.0],
	"choice 8 0": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 7.8, 1.1, 0.0, 0.0, 0.0],
	"choice 8 2": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -3.2, 1.1, 0.0, 0.0, 0.0, -7.7, -1.3, 0.0, 0.0, 0.0],
	"formation 1": [0.0, 1.5, -2.0, -1.2, 1.0, 0.0, 3.8, -1.7, -1.9, -0.8, -3.1, -0.3, 3.2, 0.6, 0.0, 1.9, 0.0],
	"formation 2": [0.0, 0.0, -0.6, 0.0, 0.8, 0.0, 12.0, 2.9, 0.0, -0.7, -1.0, 0.0, 0.0, 0.0, 0.0, 1.3, 0.0],
	"formation 3": [0.0, 0.0, -2.1, -1.4, 1.7, 0.0, 0.0, -3.2, -2.3, -1.8, -4.4, 0.0, 5.0, 0.4, 0.0, 3.2, 0.0],
	"formation 4": [2.3, 2.0, 0.7, 0.6, 4.0, 2.9, 5.2, 6.9, -1.9, 1.3, -2.8, -0.4, 0.0, -2.0, 0.0, -0.7, 0.0],
	"duty 1 -1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"duty 1 1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"duty 2 -1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -2.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"duty 2 1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.8, -4.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"duty 3 -1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.5, -6.7, 1.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9, 0.0],
	"duty 3 1": [0.0, 1.6, 0.0, 0.0, 0.0, 2.0, 0.0, -7.8, 0.0, 0.5, 1.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0],
	"duty 4 -1": [0.0, 0.0, 0.6, -0.4, 0.0, 0.0, 4.8, 0.0, 1.7, 0.0, 1.5, 0.0, 0.0, -0.6, 0.0, -0.8, 0.0],
	"duty 4 1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3, 0.0, 0.0, 0.0, -0.9, 0.0],
	"duty 5 -1": [-2.1, 0.0, 0.0, 0.0, -1.2, 0.0, 4.0, 0.0, 0.0, -1.0, 0.0, 0.0, -4.0, 0.0, -1.4, 0.0, 0.0],
	"duty 5 1": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -3.9, 2.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
}


static func of_choice(choice: int, option: int) -> Array[Effect]:
	return _of("choice %d %d" % [choice, option])


static func of_formation(preset: int) -> Array[Effect]:
	return _of("formation %d" % preset)


## What it did when everybody in the line had this duty.
static func of_duty(line: Formation.Line, duty: Formation.Duty) -> Array[Effect]:
	return _of("duty %d %d" % [line, duty])


static func _of(key: String) -> Array[Effect]:
	var found: Array[Effect] = []
	var weights := {}
	var numbers: Array = MEASURED.get(key, [])
	for i in numbers.size():
		var change := float(numbers[i])
		var least: float = NUMBERS[i][2]
		if absf(change) < least:
			continue
		var effect := Effect.new()
		var words: String = NUMBERS[i][0]
		effect.text = "%s%s" % ["%+d" % roundi(change) if words.begins_with("%") else "%+.1f " % change, words]
		effect.good = int(NUMBERS[i][1]) * int(signf(change))
		weights[effect] = absf(change) / least
		found.append(effect)
	found.sort_custom(func(a: Effect, b: Effect) -> bool: return weights[a] > weights[b])
	return found.slice(0, MOST_SHOWN)
