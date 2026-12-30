class_name TacticsChoices
extends RefCounted
## TacticsChoices — the tactics a manager can pick from. Each choice has three options, and
## an option is a set of TacticsData values. The middle option is always the game's default.
##
## Only offer a choice with something to be said for each side. How long players hold the ball
## under pressure (composure) and how loosely they mark (mark_goalside_far) are left out,
## because in simulated matches one end of each won far more often than the other.

const MIDDLE := 1
## What each choice is about, in the order they are shown.
const GROUPS: Array[String] = ["With the ball", "Without the ball"]
## Add new ones at the end: a decision names a choice by its place here.
const CHOICES: Array[Dictionary] = [
	{
		"name": "Pressing",
		"group": 1,
		"options": ["Stand off", "Balanced", "Press hard"],
		"does": [
			"Your nearest defender holds off and keeps goalside, and the rest drop off towards your goal. The player on the ball gets time, but no easy way through.",
			"Your nearest defender holds off for a second, then goes in.",
			"Your nearest defender stays tight to the player on the ball and goes in sooner, all over the pitch, and a second one joins in.",
		],
		"values": {
			"press_patience": [1.9, 1.1, 0.9],
			"contain_distance": [100.0, 90.0, 65.0],
			"double_up": [0.0, 0.0, 0.7],
			"mark_goalside_far": [150.0, 125.0, 125.0],
		},
	},
	{
		"name": "Forward runs",
		"group": 0,
		"options": ["Come short", "Balanced", "In behind"],
		"does": [
			"Forwards come out to the ball and give a short, safe pass.",
			"Half the runs come out to the ball and half go in behind.",
			"Forwards run in behind their markers, and passes are played ahead of them.",
		],
		"values": {
			"directness": [0.3, 0.5, 0.75],
			"pass_lead": [74.0, 74.0, 95.0],
		},
	},
	{
		"name": "Runners",
		"group": 0,
		"options": ["Hold", "Balanced", "All go"],
		"does": [
			"Two forwards run in each attack. The rest hold their places and keep the backs spread out.",
			"Four forwards run in each attack, one after another.",
			"Runs start one on top of the other, so there is always somebody moving.",
		],
		"values": {
			"runner_count": [2, 4, 5],
		},
	},
	{
		"name": "Width",
		"group": 0,
		"options": ["Narrow", "Balanced", "Wide"],
		"does": [
			"Forwards and midfielders play close together, near the middle.",
			"Forwards and midfielders play as you drew them.",
			"Forwards and midfielders go out to the wings and pull the backs with them.",
		],
		"values": {
			"attacking_width": [0.8, 1.0, 1.2],
		},
	},
	{
		"name": "Passing",
		"group": 0,
		"options": ["Hand pass", "Mixed", "Kick it"],
		"does": [
			"Under pressure, players look for a hand pass to somebody near.",
			"Under pressure, players give the best pass there is.",
			"Under pressure, players kick it up the pitch to a forward if anyone is free.",
		],
		"values": {
			"kick_bias": [-1.0, 0.0, 1.0],
		},
	},
	{
		"name": "Shooting",
		"group": 0,
		"options": ["Work it in", "Balanced", "On sight"],
		"does": [
			"Players pass up long shots and carry on until they are close in.",
			"Players take a point when it is a simple one.",
			"Players take a point as soon as they are in range.",
		],
		"values": {
			"shot_range": [0.7, 1.0, 1.2],
		},
	},
	{
		"name": "Tackling",
		"group": 1,
		"options": ["Careful", "Balanced", "Go in hard"],
		"does": [
			"Players tackle carefully. They win fewer balls and give away hardly any frees.",
			"Players tackle as usual.",
			"Players go in hard. More of their tackles come off, and they risk more frees.",
		],
		"values": {
			"tackle_bite": [0.75, 1.0, 1.25],
		},
	},
	{
		"name": "Tracking back",
		"group": 1,
		"options": ["Stay up", "Balanced", "All back"],
		"does": [
			"Forwards stay up the pitch, ready for a quick ball when you win it.",
			"Forwards come back as far as you drew them.",
			"Half forwards come back to crowd the middle, and have further to go when you win it. The full forwards stay up.",
		],
		"values": {
			"track_back": [-150.0, 0.0, 200.0],
		},
	},
	{
		"name": "Kickouts",
		"group": 0,
		"options": ["Short", "Mixed", "Long"],
		"does": [
			"Most kickouts go to a free player close by. If there is none, they still go long.",
			"Half your kickouts go long and half go to a free player.",
			"Most kickouts are driven to midfield, for whoever wins them.",
		],
		"values": {
			"long_kickouts": [0.3, 0.5, 0.7],
		},
	},
]


## The choices in the order they are shown.
const IN_ORDER: Array[int] = [8, 4, 1, 2, 3, 5, 0, 6, 7]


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


## A team's style if it has one, its formation and whatever it doesn't do in the usual way: "Sweeper. Passing: Kick it."
static func describe(tactics: TacticsData) -> String:
	var parts: Array[String] = [Formation.name_of(tactics)]
	if tactics.style != TeamStyle.Kind.NONE:
		parts.push_front(TeamStyle.name_of(tactics))
	for choice in IN_ORDER:
		var option := current(tactics, choice)
		if option != MIDDLE:
			parts.append("%s: %s" % [CHOICES[choice]["name"], CHOICES[choice]["options"][option]])
	return ".  ".join(parts) + "."
