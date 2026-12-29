class_name HalfTimeTalk
extends RefCounted
## HalfTimeTalk — what a manager can say to the team at half time, and what it does. The right thing follows from the
## score and from which team is the stronger, so nothing about it is luck. Teams run by the computer say nothing.

## What is said, and when it is for.
const TALKS: Array[Array] = [
	["That isn't good enough", "For a team that should be winning and isn't. Unfair on a weaker one."],
	["We can still win this", "For a team that is behind against a stronger one."],
	["More of the same", "For a team that is ahead, or holding its own."],
	["Don't dare ease off", "For a team that is well ahead."],
]
## Points on the scoreboard that make a lead a big one.
const WELL_AHEAD := 7
## Rating points that make one team the stronger.
const _GAP := 3


## What it does to a team `lead` points ahead whose rating is `better` points above the other's: how much better
## or worse they play from here, in percent, and how it went down.
static func reaction(talk: int, lead: int, better: int) -> Array:
	match talk:
		0:
			if lead > 0:
				return [-2, "They are winning. Nobody knew where to look."]
			return [3, "They knew it themselves. They were out the door before you were finished."] if better > -_GAP \
					else [-2, "They are giving it everything they have."]
		1:
			if lead < 0:
				return [3, "Heads came up, one after another. They believe you."] if better <= -_GAP \
						else [1, "They think so too."]
			return [1, "They don't feel beaten."] if lead == 0 else [0, "They are already winning."]
		2:
			if lead >= WELL_AHEAD:
				return [1, "They are very pleased with themselves."]
			if lead > 0 or lead == 0 and better <= -_GAP:
				return [3, "Everybody knows their job. They can't wait to get back out."]
			return [1, "They took it well."] if lead == 0 else [-2, "More of losing?"]
	if lead >= WELL_AHEAD:
		return [3, "No smiles going back out. They mean to finish it."]
	return [1, "They hadn't planned to."] if lead > 0 else [-1, "Ease off from what?"]
