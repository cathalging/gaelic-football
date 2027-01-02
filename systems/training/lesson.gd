class_name Lesson
extends RefCounted
## Lesson — one control taught in the guided first match (see FirstMatch, which knows when each one
## comes up and when it has been done). Only words and settings.

var id: StringName
var title := ""
## What to say when the match stops for it. Controls go in braces (see ControlNames).
var how := ""
## What to say at the button that carries on, which is also the control itself.
var press := ""
## The input action that carries on, and does the thing.
var action := ""
## In one line, for while it is still to be done.
var hint := ""
## When `hint` is any use.
var moments: Array[ControlGuide.Moment] = []
## It is about pressing at the right instant. The match stops at that instant the first time, and
## doing it then doesn't count: the next one has to be timed.
var is_timed := false
## It may not come up in a match, so it isn't counted.
var is_extra := false


## Every lesson. Where several come up at once, the first is taught.
static func all() -> Array[Lesson]:
	const M := ControlGuide.Moment
	return [
		_timed(&"catch", "Catch a high ball", "tackle",
				"Get to the yellow arrows on the grass, where the ball will land. A ring closes on your player, and when it turns white, as now, it is time to go up. Green, as it meets the still ring, is best of all. You get one press.",
				"Press {tackle} now to catch it", "Get to the arrows, and press {tackle} once when your ring turns white", [M.HIGH_BALL]),
		_timed(&"dash", "Break a tackle", "sprint",
				"A red glow and a ! mean this defender is about to tackle you. A dash takes you clear. So does getting the ball away in time.",
				"Press {sprint} now to dash", "When a defender glows red with a !, press {sprint} to dash clear", [M.ON_BALL]),
		_timed(&"tackle", "Tackle", "tackle",
				"A ring fills on the player with the ball while you are near them, fastest from straight in front. When they flash white, as now, press once and the ball is yours. Too early and you stumble. Gold, late or from behind, only knocks it loose.",
				"Press {tackle} now to win the ball", "Get in front of the player with the ball, and press {tackle} when they flash white", [M.DEFENDING]),
		_of(&"free", "Take a free", "shoot",
				"Hold {shoot} to kick it over the bar. To pass, put the crosshair where you want the ball and hold {pass}. If you are far out, {solo} plays it to yourself, and you run on with nobody near you.",
				"Press {shoot}, {pass} or {solo}", "{shoot} or {pass} to kick it, or {solo} to run on with it", [M.FREE, M.SOLO_FREE], true),
		_of(&"kickout", "Take a kickout", "pass",
				"Put the crosshair where you want the ball and hold {pass}. The kick reaches farther the longer you hold, so let go as the ring gets to the crosshair, or sooner for a shorter one.",
				"Hold {pass} to kick it", "Put the crosshair on a team-mate, hold {pass} and let go as the ring reaches it", [M.KICKOUT]),
		_of(&"restart_runs", "Send the runs", "switch_player",
				"Your team-mates have taken up places to suit this kick, and wait for you. {aim_at} one of them, and blue dots show where they would run. Press {switch_player} to send them, or hold it to send everybody. Then kick it to whoever gets free.",
				"Press {switch_player} to send them", "{aim_at} a team-mate and press {switch_player} to send them, or hold it to send everybody", [M.FREE, M.SOLO_FREE, M.KICKOUT], true),
		_of(&"goal", "Go for a goal", "goal",
				"You are close enough. {goal} keeps the ball low, at the net, and a goal is worth three points. Hold it and aim just inside a post. The keeper covers the middle, and the closer you are, the less they can reach.",
				"Hold {goal} to shoot", "Close to goal, hold {goal} and aim for a corner", [M.ON_BALL, M.SHOOTING]),
		_of(&"point", "Kick a point", "shoot",
				"You are in range. Run at the posts and hold {shoot}. {line_up}. Let go in the green, when the ring between the posts is white. Defenders tackle quicker while you hold it.",
				"Hold {shoot} to shoot", "In range, hold {shoot} and let go in the green when the ring is white", [M.ON_BALL, M.SHOOTING]),
		_of(&"solo", "Hop and solo", "solo",
				"The dots over your player are your steps, and you are allowed four. Play the ball back to yourself before a fifth and they start again. It is a hop, then a solo, in turn.",
				"Press {solo} to hop", "Press {solo} before the four dots over you are used up", [M.ON_BALL]),
		_of(&"hand_pass", "Hand pass", "pass",
				"There is a team-mate near you. {aim}, and tap {pass}. The faint dots show where it will go. A hand pass is quick, and always goes where you aim.",
				"Tap {pass} to hand pass", "{aim_at} a team-mate near you, and tap {pass}", [M.ON_BALL]),
		_of(&"kick_pass", "Kick pass", "pass",
				"This time, find somebody farther away. {aim}, hold {pass} and let go when the ring is on them. In the green it goes where you aim.",
				"Hold {pass} to kick", "{aim_at} a team-mate farther off, hold {pass}, and let go when the ring is on them", [M.ON_BALL, M.KICKING]),
		_of(&"shield", "Shield the ball", "jockey",
				"There is a defender on you. Hold {jockey} and you turn your back on them, and nobody can tackle you through the blue arc. It uses the bar at your feet, as a dash does, and a second defender will come round to the front. Your nearest team-mate comes over, with blue arrows over them, so tap {pass} to them.",
				"Hold {jockey} to shield the ball", "With a defender on you, hold {jockey} to keep your back to them", [M.ON_BALL]),
		_of(&"one_two", "Play a one-two", "pass",
				"Tap {pass} to a team-mate near you, then press {sprint} straight away and run on past your marker. They give it back once you are ahead of them and free.",
				"Tap {pass}, then {sprint}", "Tap {pass}, then {sprint} straight away, and run on to get it back", [M.ON_BALL, M.TEAM_BALL, M.LOOSE_BALL]),
		_of(&"runner", "Send a runner", "switch_player",
				"{aim_at} a team-mate ahead of you and press {switch_player}. They run into space, with blue arrows over them. Kick the ball ahead of them.",
				"Press {switch_player} to send them", "{aim_at} a team-mate ahead of you, and press {switch_player}", [M.ON_BALL]),
		_of(&"switch", "Change player", "switch_player",
				"They have the ball, and you have a team-mate nearer to it. Take over that player instead of running all the way.",
				"Press {switch_player} to change player", "Press {switch_player} to take the player nearest the ball", [M.DEFENDING]),
		_of(&"team_press", "Send a team-mate", "team_press",
				"You don't have to chase the ball yourself. Hold {team_press} and a team-mate goes straight at it, with blue arrows over them, while you get in the way of the pass. They have the breath for about three seconds, and it leaves a player free, so pick your moment.",
				"Hold {team_press} to send them", "Hold {team_press} to send a team-mate at the ball, and cover the pass", [M.DEFENDING]),
		_of(&"quick", "Move the whole team", "quick_press",
				"You can change how your team plays without stopping. {quick_press} has them press the ball, {quick_sit_back} sits them back and {quick_attack} sends them forward. Press the same again to go back to normal.",
				"Press {quick_press} to press the ball", "Press {quick_attack}, {quick_press} or {quick_sit_back} to attack, press or sit back", [M.DEFENDING, M.TEAM_BALL]),
	]


## The card at the start, which isn't a lesson.
static func welcome() -> Lesson:
	return _of(&"welcome", "Your first match", "ui_accept",
			"A real match, on Easy. You attack to the right, and control the player with the arrow over them. Move with {move}.\n\nThe match stops whenever there is something new to learn. Press the control it names, and you carry on by doing it.",
			"Press {ui_accept} to start", "", [])


static func _of(the_id: StringName, name: String, control: String, words: String, carry_on: String,
		reminder: String, useful: Array, extra := false) -> Lesson:
	var out := Lesson.new()
	out.id = the_id
	out.title = name
	out.action = control
	out.how = words
	out.press = carry_on
	out.hint = reminder
	out.moments.assign(useful)
	out.is_extra = extra
	return out


static func _timed(the_id: StringName, name: String, control: String, words: String, carry_on: String,
		reminder: String, useful: Array) -> Lesson:
	var out := _of(the_id, name, control, words, carry_on, reminder, useful)
	out.is_timed = true
	return out
