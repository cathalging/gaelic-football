class_name ControlGuide
extends RefCounted
## ControlGuide — every control and what it does, in one place: the full list for ControlsPage, and
## the few that matter at one moment of a match for ControlBar. Controls are input actions, so
## ControlNames can call them what they are on the keyboard or a controller.

## What somebody can do at one moment of a match. The OWN ones are for whoever plays as one player, who
## calls for the ball and never changes player.
enum Moment { NONE, ON_BALL, SHOOTING, KICKING, TEAM_BALL, DEFENDING, BLOCKING, LOOSE_BALL, HIGH_BALL, FREE, SOLO_FREE,
		KICKOUT, PENALTY, IN_GOAL, OWN_TEAM_BALL, OWN_DEFENDING, OWN_LOOSE_BALL, KEEPER, KEEPER_WAITING, RESTART_AGAINST,
		PENALTY_AGAINST, PENALTY_IN_PLAY, MARKED_ON_BALL, PLACING }

## Pressing these isn't doing them: it only counts once it wins the ball (see HintProgress).
const TO_WIN_THE_BALL: Array[String] = ["{tackle} tackle on the white flash", "{tackle} catch on the white ring"]

## Moment → what to press, most useful first.
const AT: Dictionary[Moment, Array] = {
	Moment.NONE: [],
	Moment.ON_BALL: ["{pass} pass, hold to kick", "{shoot} hold for a point", "{goal} hold for a goal", "{solo} hop / solo",
			"{sprint} dash", "{switch_player} runner"],
	Moment.MARKED_ON_BALL: ["{jockey} hold to shield", "{sprint} dash", "{pass} pass, hold to kick", "{solo} hop / solo"],
	Moment.SHOOTING: ["Let go in the green to shoot", "{sprint} pull out"],
	Moment.KICKING: ["Let go in the green to kick", "{sprint} pull out"],
	Moment.TEAM_BALL: ["{sprint} dash", "{quick_attack} team attacks", "{quick_press} team presses", "{quick_sit_back} team sits back"],
	Moment.DEFENDING: ["{tackle} tackle on the white flash", "{team_press} hold to send help", "{jockey} hold to shadow",
			"{switch_player} change player"],
	Moment.BLOCKING: ["{tackle} block the kick on the white ring"],
	Moment.LOOSE_BALL: ["{sprint} dash", "{switch_player} change player"],
	Moment.HIGH_BALL: ["Get to the arrows", "{tackle} catch on the white ring", "{pass} punch"],
	Moment.FREE: ["Place the crosshair", "{pass} hold to kick", "{switch_player} send a runner, hold for all", "{shoot} hold to shoot"],
	Moment.SOLO_FREE: ["Place the crosshair", "{pass} hold to kick", "{switch_player} send a runner, hold for all", "{shoot} hold to shoot", "{solo} solo and go"],
	Moment.KICKOUT: ["Place the crosshair", "{pass} hold to kick", "{switch_player} send a runner, hold for all"],
	Moment.PLACING: ["Let go as it reaches the crosshair, or sooner", "{sprint} pull out"],
	Moment.RESTART_AGAINST: ["{switch_player} change player", "{sprint} dash"],
	Moment.PENALTY: ["Aim for a corner", "{shoot} hold and let go"],
	Moment.PENALTY_IN_PLAY: ["Aim for a corner", "{goal} hold for a goal", "{shoot} hold for a point"],
	Moment.PENALTY_AGAINST: ["Watch which way they turn", "Left or right and {tackle} dive"],
	Moment.KEEPER: ["{tackle} tackle on the white flash", "{pass} call for the ball", "{sprint} dash"],
	Moment.KEEPER_WAITING: ["{switch_player} hold to speed up", "{pass} call for the ball", "{sprint} dash"],
	Moment.IN_GOAL: ["Up or down to pick a side", "{tackle} dive"],
	Moment.OWN_TEAM_BALL: ["{pass} call for the ball", "{sprint} dash"],
	Moment.OWN_DEFENDING: ["{tackle} tackle on the white flash", "{team_press} hold to send help", "{jockey} hold to shadow", "{sprint} dash"],
	Moment.OWN_LOOSE_BALL: ["{sprint} dash"],
}

## The whole list: [when, [what it is, action, how to press it, what it does]…]. "move", "aim" and
## "team" have words of their own. Each has to fit on one line of ControlsPage.
const ALL: Array[Array] = [
	["", [
		["Move", "move", "", ""],
		["Aim", "aim", "", "Passes and shots go where you aim"],
		["Team tactics", "team", "", "Attack, press or sit back. The same again stops it"],
		["Pause", "pause", "", "Stops the match, and has this list"],
	]],
	["With the ball", [
		["Hand pass", "pass", "tap", "Short and quick, and always goes where you aim"],
		["Kick pass", "pass", "hold", "Let go in the green, or at the crosshair from a free or kickout"],
		["Shoot for a point", "shoot", "hold", "Over the bar, within 50 m. Steer to move your aim"],
		["Shoot for a goal", "goal", "hold", "Low, at the net. Get close and go just inside a post"],
		["Hop / solo", "solo", "", "Do it by the time the four dots over you are red"],
		["Dash", "sprint", "", "Breaks a tackle, when a defender glows red with a !"],
		["Shield the ball", "jockey", "hold", "Your back to a tackler keeps them off. Uses stamina"],
		["One-two", "sprint", "", "After a hand pass. Run on, and they give it back"],
		["Send a runner", "switch_player", "", "Whoever you aim at runs on for a long ball"],
		["Send the runs", "switch_player", "", "At your free or kickout: who you aim at. Hold for all"],
		["Solo and go", "solo", "", "At a free: take it to yourself and run"],
	]],
	["Without the ball", [
		["Tackle", "tackle", "", "Once, when the ring is full and they flash white"],
		["Block a kick", "tackle", "", "In front of the kicker, once your ring turns white"],
		["Dive in goal", "tackle", "", "As a goalkeeper: steer to a side when they shoot"],
		["Stay in front", "jockey", "hold", "Shadow the carrier, to set up a tackle"],
		["Send a team-mate", "team_press", "hold", "They go for the ball while you cover the pass"],
		["Change player", "switch_player", "", "The one nearest the ball. At a restart, again for more"],
	]],
	["Under a high ball", [
		["Catch", "tackle", "", "At the arrows, once, while your ring is white"],
		["Punch", "pass", "", "Easier to time, but you don't keep the ball"],
	]],
]


## The control of a line in ALL: "F", "Hold left click".
static func press(action: String, how: String, is_keyboard: bool) -> String:
	match action:
		"move": return "WASD" if is_keyboard else "Left stick"
		"aim": return "Mouse" if is_keyboard else "Where you face"
		"team":
			var names := QuickTactics.ACTIONS.keys().map(func(a: String) -> String: return ControlNames.of(a, is_keyboard))
			return "D-pad " + " / ".join(names).replace("D-pad ", "") if "D-pad " in names[0] else " / ".join(names)
	var control := ControlNames.of(action, is_keyboard)
	if how != "":
		control = "%s %s" % [how, control]
	return control.left(1).to_upper() + control.substr(1)
