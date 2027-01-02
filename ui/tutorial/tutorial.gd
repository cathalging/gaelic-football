extends Control
## Tutorial / "How to Play" screen — a read-only reference reached from the main
## menu. Two tabs: every control (ControlsPage) and a Mechanics rundown explaining the systems behind those controls
## (tackling, shooting, carrying, etc.).
##
## The rundown is built in _ready() rather than baked into the .tscn so
## the strings stay readable and edit-friendly here, next to the source of truth
## (the input map and match-feel notes in CLAUDE.md). This screen owns no state;
## it backs out to the menu on the "pause"/"ui_cancel" action or the Back button.

## Each entry is a [heading, body] pair rendered as one block in the Mechanics tab.
const MECHANICS := [
	[
		"Carrying the ball",
		"You are allowed four steps with the ball, shown by the dots over your player. With all four red, the next step is a free to the other side. They only count when you are properly running: not while standing, jogging or charging a kick, nor in the first half second after you get the ball. Press [b]hop / solo[/b] to play the ball back to yourself and start the count again, as often as you like. It takes turns: first a hop, which costs nothing, then a solo, which slows you for a moment.",
	],
	[
		"Passing",
		"A quick [b]tap[/b] of pass plays a short, quick hand pass to a teammate in the direction you are aiming. For distance, [b]hold[/b] pass to wind up a kick — the power bar fills while you hold, and the ball travels further the longer you charge. Defenders get a tackle in faster while you charge a kick, but not for a hand pass, so use your hands under pressure. Passes can never score: the ball stops being a shot the moment it leaves your hands.",
	],
	[
		"One-twos and runners",
		"Hand pass, then press [b]sprint[/b] while the ball is on its way: you stay with your player, and the teammate gives it back once you have run on ahead of them and are free. To play it long, aim at a teammate and press [b]switch player[/b] while you have the ball. They run into space, with two blue arrows over them, for you to kick ahead of them. The other side does both too, so don't let a player go because they have passed.",
	],
	[
		"Shooting & the power bar",
		"[b]Hold shoot[/b] to kick for a point, or [b]hold go for goal[/b] to drive it low at the net. In the [color=#5CCC5C]green[/color] the kick goes where you aim. In the [color=#FFB81A]amber[/color] it starts to stray, and in the [color=#FF4040]red[/color] it can go well wide. Kick passes work the same way. Dots beside the landing ring show how far off it could go.",
	],
	[
		"Lining up a shot",
		"Within 50 m of goal, holding either button keeps your player running the way they were going, and the camera pulls back. The stick then slides your aim up and down the goal; a mouse aims as ever. Play slows a little for everybody, for about a second. Defenders get a tackle in much faster, so find some room, or [b]dash[/b] to pull out of the shot. A kick let go at once is a wild one: the dots beside the ring close in as you take your time.",
	],
	[
		"Straight or curled",
		"Run at the posts for a straight shot. Run across them and it curls, bending back to where you aim. Running to your player's right takes the right foot, and to their left the left. On their strong foot that is the best shot there is from out wide, and it bends round defenders and the keeper. On the weak foot it can go anywhere. The words over the power bar say which it is.",
	],
	[
		"Points vs goals",
		"What you score is decided by the ball's actual arc as it crosses the goal line, not by which attempt you pressed. Over the crossbar = a [b]point[/b]; under the bar (into the net) = a [b]goal[/b]. The ball gains a ring when it is above crossbar height, and the crossbar is drawn in a warm colour, so you can read the height as it flies. There is a little leeway just outside the posts. Kick it over the bar from on or outside the [b]40 metre arc[/b], the curved line, and it is worth [b]two points[/b]: the landing ring turns orange with a 2. From out there a shot strays more, and most of all with somebody near you. A 45 is always worth one.",
	],
	[
		"Tackling",
		"Get near the carrier and a ring on them starts to fill. When it is full and they are in reach, they flash [b]white[/b]: press [b]tackle[/b] while it shows and the ball is yours. Press early and you stumble and lose the ring. [color=#FFB81A]Gold[/color] only knocks the ball loose: that is when you leave it late, or come from behind. The ring is fastest when you are straight in front of them, and slower the further round you are. A loose ball skids away towards where you are pushing, while you get your balance back, so it is a race. [b]Jockey[/b] (hold) helps you stay close and square.",
	],
	[
		"Pressing together",
		"Hold [b]send a team-mate[/b] and the nearest one goes straight at the ball, with blue arrows over them, while you get between the carrier and whoever wants the pass. Without it they stand off for a moment first. It costs you: whoever they were marking is free, and your team only has the breath for about three seconds of it. Let go to get it back, and pick your moment: near your own goal, or when they have nobody to pass to.",
	],
	[
		"Beating a tackle",
		"AI players fill a slower ring to tackle you, so turning your back buys you time. A defender about to tackle you glows [color=#FF4040]red[/color] with a [b]![/b] above them. You have about half a second to [b]dash[/b] and break the tackle, which leaves them behind, or to pass or shoot. Leave it and you lose the ball. AI players dash out of your tackles too while the ring is still filling, but not once it is full. The bar at their feet shows if they have a dash left. Get in front of them, or stay with them until it has run out.",
	],
	[
		"Shielding the ball",
		"Hold [b]jockey[/b] while you have the ball and you turn your back on whoever is closest. Nobody can tackle you through the thick blue arc, and your nearest teammate comes over for a hand pass, with blue arrows over them. It uses the same bar as a dash, and a full one lasts about two and a half seconds. After a second or so another defender comes round to the front, where the arc isn't, so don't stay too long. Charging a kick drops it. Stronger players hold out longer.",
	],
	[
		"Cutting out passes",
		"Stand or run in the way of a hand pass or a low kick and you cut it out, with no button to press. At the edge of your reach you only knock it down. Opponents do the same, and step into passes they read in time, so pass where the way is clear or kick it over them.",
	],
	[
		"Winning a high ball",
		"Four yellow arrows on the grass show where a high ball will land. Get there, and watch the ring closing on [b]your player[/b]. When it meets the still ring around them it turns [color=#5CE666]green[/color], the perfect moment to go up, but any press while it is [b]white[/b] can win it. Faint rings mean you aren't near enough. You get one press: [b]tackle[/b] to catch it, or [b]pass[/b] to punch it away, which is easier to time. The moment is each player's own: it comes sooner for somebody tall with a big jump, and sooner in front of where the ball lands than behind it. Green always beats white. If you are both green, the better placed player wins: on the spot, in front, and higher in the air. The arrows are green while that is you and red while it is them. If neither is green, the better timing wins.",
	],
	[
		"Moving the whole team",
		"You can change how your team plays without stopping the match. [b]Attack[/b] sends everybody forward and looks for the ball in behind, but leaves room at the back. [b]Press[/b] sends two at a time at whoever has the ball, which tires a team out. [b]Sit back[/b] keeps the half backs and midfielders at home and brings the forwards back to help, with fewer to aim at when you win it. Press the same one again to go back to your usual tactics. What is on is shown beside your name. In a Player Career that is up to your manager.",
	],
	[
		"Blocking a kick",
		"Standing in front of a kick doesn't stop it. Get in front of somebody drawing the leg back and a ring closes on [b]your player[/b]: press [b]tackle[/b] once when it turns [b]white[/b], and your arms are up as the ball is struck. Too early or too late and you are off balance for a moment. Low shots are the easiest to block. A point climbs over your hands unless you are close. Against a person there is no ring, so read them. AI players try to block your kicks too: when one goes early, hold on and then shoot past them.",
	],
	[
		"Beating the keeper",
		"The keeper stands between you and the goal and covers the middle, so a good shot goes low, just inside a post. What they can reach they stop, and there is no luck in it. From close in there is plenty to aim at, and from 16 metres only the very corner. [b]Run across the goal, or pass across it,[/b] and they are still on their way over when you shoot. A ball dropping under the bar only beats a keeper who is off their line. They can turn a shot round the post for a 45, or spill it in front of goal, so follow it in.",
	],
	[
		"Sprint & switching on defence",
		"[b]Sprint[/b] is a dash burst that uses one block of the stamina bar at your player's feet. You need a [color=#5CE666]green[/color] block to dash. The bar refills by itself all the time, even while you run and for teammates you aren't controlling. A player you switch to or pass to always has a dash ready. On defence, [b]switch player[/b] hands you whoever is nearest the ball, so you can chase down the play without micromanaging the whole team.",
	],
	[
		"Players who stand out",
		"The badge over your player and whoever has the ball says what they are known for. [b]Flyers[/b] run and dash faster. [b]Powerhouses[/b], the broad ones, are slow to be tackled and quick to tackle, but dash a little slower. [b]Ball winners[/b] get tackles ready quicker. [b]Sharpshooters[/b] and [b]playmakers[/b] have more green on the power bar, for shots and for kick passes, and stray less. [b]Engines[/b] dash again sooner, and [b]high fielders[/b] get up higher for a high ball. Nobody is best at everything, so get the ball to the right player.",
	],
	[
		"Set pieces & kickouts",
		"When you take a free, sideline or kickout, there is no countdown — the set piece arms immediately, so aim and go. To pass, put the [b]crosshair[/b] where you want the ball and hold [b]pass[/b]: the kick reaches farther and farther, so let go as the ring gets to the crosshair, when it turns green, or sooner for a shorter one. Shots are as they are in open play. At a free you can also press [b]solo[/b] to play it to yourself and run. Your teammates take up places that suit where the kick is from, and wait. Aim at one of them, and blue dots show where they would run: press [b]switch player[/b] to send them, or hold it to send everybody. After about three seconds they go back, and you can send them again. A kickout has to leave the 40 m arc before your team can play it, so the shortest one drops just outside. When the AI takes one, it waits a beat before kicking to give you time to react and set up. A long pass from outside the 45, caught without a bounce inside the 20 m line, is a [b]mark[/b]: a free from there.",
	],
]


const HIGHLIGHT := ControlNames.COLOUR   # the pixel font has no bold, so it is gold
const SCROLL_SPEED := 900.0   # px/s while up or down is held


func _ready() -> void:
	%MechanicsText.text = _build_mechanics_bbcode()
	%BackButton.grab_focus()


## Up and down scroll the open tab, so that a controller or the keyboard can read it all.
func _process(delta: float) -> void:
	var page := %Tabs.get_current_tab_control() as ScrollContainer
	page.scroll_vertical += roundi(Input.get_axis("ui_up", "ui_down") * SCROLL_SPEED * delta)


## Left and right change tab. The Back button keeps the focus throughout.
func _input(event: InputEvent) -> void:
	for action: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		if event.is_action_pressed(action):
			if action == "ui_left":
				%Tabs.select_previous_available()
			elif action == "ui_right":
				%Tabs.select_next_available()
			get_viewport().set_input_as_handled()


func _on_back_pressed() -> void:
	GameManager.return_to_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		GameManager.return_to_main_menu()


## Render the mechanics as headed paragraphs separated by blank lines.
func _build_mechanics_bbcode() -> String:
	var blocks := PackedStringArray()
	for entry in MECHANICS:
		blocks.append("[font_size=42][b]%s[/b][/font_size]\n%s" % [entry[0], entry[1]])
	return "\n\n".join(blocks).replace("[b]", "[color=#%s]" % HIGHLIGHT.to_html(false)) \
			.replace("[/b]", "[/color]")
