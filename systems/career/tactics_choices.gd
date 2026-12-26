class_name TacticsChoices
extends RefCounted
## TacticsChoices — the tactics a manager can pick from. Each choice has three options, and
## an option is a set of TacticsData values. The middle option is always the game's default.
##
## Only offer a choice with something to be said for each side. How long players hold the ball
## under pressure (composure) and how loosely they mark (mark_goalside_far) are left out,
## because in simulated matches one end of each won far more often than the other.

const MIDDLE := 1
const CHOICES: Array[Dictionary] = [
	{
		"name": "Pressing",
		"options": ["Stand off", "Balanced", "Press hard"],
		"help": "How soon your nearest defender goes to the player on the ball.",
		"values": {
			"press_patience": [1.9, 1.1, 0.4],
			"contain_distance": [115.0, 90.0, 65.0],
		},
	},
	{
		"name": "Forward runs",
		"options": ["Come short", "Balanced", "In behind"],
		"help": "Whether your forwards come out for the ball or run in behind the backs.",
		"values": {
			"directness": [0.15, 0.5, 0.85],
			"pass_lead": [55.0, 74.0, 95.0],
		},
	},
	{
		"name": "Runners",
		"options": ["Hold shape", "Balanced", "Pour forward"],
		"help": "How many forwards make a run on each attack.",
		"values": {
			"runner_count": [2, 4, 5],
		},
	},
	{
		"name": "Width",
		"options": ["Narrow", "Balanced", "Wide"],
		"help": "How far apart your forwards and midfielders spread out.",
		"values": {
			"attacking_width": [0.8, 1.0, 1.2],
		},
	},
]


static func apply(tactics: TacticsData, choice: int, option: int) -> void:
	var values: Dictionary = CHOICES[choice]["values"]
	for field: String in values:
		tactics.set(field, values[field][option])


## The option a team is using, or the nearest one if its values match none exactly.
static func current(tactics: TacticsData, choice: int) -> int:
	var values: Dictionary = CHOICES[choice]["values"]
	var field: String = values.keys()[0]
	var now: float = tactics.get(field)
	var best := MIDDLE
	for option in values[field].size():
		if absf(values[field][option] - now) < absf(values[field][best] - now):
			best = option
	return best
