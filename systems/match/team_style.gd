class_name TeamStyle
extends RefCounted
## TeamStyle — the way a team the computer runs plays, so that one opponent feels different from the next.
##
## A style is two things. `choices` are ordinary instructions from TacticsChoices, given once to the
## team's TacticsData, which screens show and a manager who takes the team over can change. `habits` are values
## that aren't on any screen, and `times` what others are multiplied by, on top of the difficulty. MatchSquad lays
## those over a copy during a match, and only for a team that the computer runs. Changing the tactics by hand ends the style (see TacticsEdits).
##
## None may be clearly better: measure with tools/tactics/measure.gd, as "style 1" and so on.

enum Kind { NONE, PATIENT, LONG_BALL, RUNNING, PRESSING, COUNTER, SHOOTERS }

## Saves hold places in this list, so only add to the end. `choices` is a choice → its option, and
## `duties` a line → what everybody in it is asked for. `does` follows "they", and `advice` is for whoever plays them.
const STYLES: Array[Dictionary] = [
	{"name": "", "does": "", "advice": "", "choices": {}, "habits": {}},
	{
		"name": "Patient",
		"does": "keep the ball and work it up by hand until there is a gap",
		"advice": "Be patient too. Cover the short passes and wait for your chance.",
		"choices": {4: 0, 8: 0},
		"habits": {"hold_ball": 3.5, "hold_within": 1100.0},   # 5 seconds cost them 4 points a match, and only holding it past halfway hardly showed
		"times": {"press_trigger_distance": 1.3},
	},
	{
		"name": "Long ball",
		"does": "kick it early, in on top of their big full forward",
		"advice": "Keep somebody in front of that player, and go up for everything.",
		"choices": {4: 2, 8: 2, 7: 0, 2: 0},
		"habits": {"long_ball": 0.7},
		"times": {"press_trigger_distance": 1.1},
	},
	{
		"name": "Running game",
		"does": "run at you from everywhere, backs included",
		"advice": "Stay goalside of the runner. There is space behind their half backs when we win it.",
		"choices": {2: 2, 4: 0, 1: 2, 3: 2},
		"duties": {Formation.Line.HALF_BACK: Formation.Duty.ATTACK},
		"habits": {"link_play": 2.0, "drive_for": 60.0},
		"times": {"press_trigger_distance": 1.1},
	},
	{
		"name": "High press",
		"does": "press high up the pitch and go in hard",
		"advice": "Move the ball early, and there are frees to be won.",
		"choices": {0: 2, 6: 2},
		"habits": {},   # calmer passing as well made them 4 points a match too strong
	},
	{
		"name": "Counter-attack",
		"does": "get everybody back, then break at speed",
		"advice": "Mind the ball. They do their damage when we lose it.",
		"choices": {0: 0, 7: 2, 1: 2},
		"habits": {"counter_window": 4.5, "drive_for": 7.0},
		"times": {"press_trigger_distance": 1.2},
	},
	{
		"name": "Shooters",
		"does": "shoot from anywhere, the two-point arc included",
		"advice": "Go out to meet them, and never give them room at the arc.",
		"choices": {5: 2, 3: 2},
		"habits": {"two_appetite": 2.5},
	},
]


## Have a team play in this style from now on. Its formation and restart runs stay as they are, so set the formation first.
static func give(tactics: TacticsData, style: Kind) -> void:
	for choice in TacticsChoices.CHOICES.size():
		TacticsChoices.apply(tactics, choice, STYLES[style]["choices"].get(choice, TacticsChoices.MIDDLE))
	tactics.duties.clear()
	var duties: Dictionary = STYLES[style].get("duties", {})
	if not duties.is_empty():
		var places := Formation.places_of(tactics)
		for i in Formation.SIZE:
			tactics.duties.append(duties.get(Formation.line_of(i, places[i]), Formation.Duty.BALANCED))
	tactics.style = style


## Lay the habits of its style over `t`, which must be a copy, for a team of these players, with null for anybody
## who is off the pitch.
static func add_habits(t: TacticsData, players: Array[PlayerData]) -> void:
	var habits: Dictionary = STYLES[t.style]["habits"]
	for field: String in habits:
		t.set(field, habits[field])
	var times: Dictionary = STYLES[t.style].get("times", {})
	for field: String in times:
		t.set(field, t.get(field) * times[field])
	if t.long_ball > 0.0:
		t.target_man = LongBall.target_man(players, t)


static func name_of(tactics: TacticsData) -> String:
	return STYLES[tactics.style]["name"] if tactics != null else ""
