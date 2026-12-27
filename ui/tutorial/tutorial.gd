extends Control
## Tutorial / "How to Play" screen — a read-only reference reached from the main
## menu. Two tabs: a Controls grid (keyboard + controller for every named input
## action) and a Mechanics rundown explaining the systems behind those controls
## (tackling, shooting, carrying, etc.).
##
## The content is built in _ready() rather than baked into the .tscn so
## the strings stay readable and edit-friendly here, next to the source of truth
## (the input map and match-feel notes in CLAUDE.md). This screen owns no state;
## it backs out to the menu on the "pause"/"ui_cancel" action or the Back button.

## One control row: action name, keyboard binding, controller binding, and notes.
const CONTROLS := [
	["Move", "WASD", "Left stick / D-pad", "Run your player around the pitch."],
	["Pass", "Left click", "A button", "Tap for a hand pass. Hold for a kick pass: the longer you hold, the farther it goes."],
	["Shoot", "Right click", "B button", "Hold and let go to kick for a point. The longer you hold, the more power."],
	["Go for goal", "Space", "Right bumper", "With the ball: hold and let go to drive a low shot at the net."],
	["Sprint", "Shift", "Right trigger", "A dash burst. You can always dash, but it is weaker when the stamina bar at your player's feet has no green block."],
	["Hop / solo", "C", "X button", "Play the ball back to yourself and start your four steps again. It takes turns: a hop, then a solo, which slows you for a moment."],
	["Tackle", "F", "Right bumper", "Get close to the carrier, wait for the ring on them to fill, and press when they flash white."],
	["Catch / punch", "F / left click", "Right bumper / A", "Under a high ball: press once while the ring closing on your player is white. Tackle catches it, pass punches it away."],
	["Jockey", "E (hold)", "Left trigger (hold)", "Defender only. Shadow the carrier at contain speed, staying square to set up a tackle."],
	["Switch player", "Q", "Left bumper", "On defence, take control of the player nearest the ball. With the ball, send the teammate you are aiming at on a run."],
	["Pause", "Esc", "Start", "Pause the match / back out of menus."],
	["Aim", "Mouse position", "Player's facing", "No button — passes and shots go where you aim. Mouse aims at the cursor; gamepad aims where the player faces."],
]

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
		"Get near the carrier and a ring on them starts to fill. When it is full and they are in reach, they flash [b]white[/b]: press [b]tackle[/b] then to win the ball. Press early and you stumble and lose the ring. Press late, on [color=#FFB81A]gold[/color], and you only knock the ball loose. The ring is fastest when you are straight in front of them, and gets slower with a shorter white the further round you are. From behind you can only knock it loose. A loose ball skids away from you while you get your balance back, so it is a race. [b]Jockey[/b] (hold) helps you stay close and square.",
	],
	[
		"Beating a tackle",
		"AI players fill a slower ring to tackle you, so turning your back shields the ball. A defender about to tackle you glows [color=#FF4040]red[/color] with a [b]![/b] above them. You have about half a second to [b]dash[/b] and break the tackle, which leaves them behind, or to pass or shoot. AI players break your tackles with a dash too, so press as soon as they flash white, or stay with them until they have no dash left.",
	],
	[
		"Cutting out passes",
		"Stand or run in the way of a hand pass or a low kick and you cut it out, with no button to press. At the edge of your reach you only knock it down. Opponents do the same, and step into passes they read in time, so pass where the way is clear or kick it over them.",
	],
	[
		"Winning a high ball",
		"Four yellow arrows on the grass show where a high ball will land. Get there, and watch the ring closing on [b]your player[/b]. When it meets the still ring around them is the perfect moment to go up, but any press while it is [b]white[/b] can win it. Faint rings mean you aren't near enough. You get one press: [b]tackle[/b] to catch it, or [b]pass[/b] to punch it away, which is easier to time. The moment is each player's own: it comes sooner for somebody tall with a big jump, and sooner in front of where the ball lands than behind it. If you both time it well, the best timing wins, helped by being on the spot, in front, and higher in the air.",
	],
	[
		"Charging down a shot",
		"Tackling and blocking are separate. Even when the tackle ring is not full, getting square in front of a shooter lets you [b]charge down[/b] the shot head-on — a front-on block that does not need the timing a tackle does.",
	],
	[
		"Sprint & switching on defence",
		"[b]Sprint[/b] is a dash burst that uses one block of the stamina bar at your player's feet. The bar refills by itself, even while you run. You can always dash, but with no [color=#5CE666]green[/color] block left it is shorter and slower. A player you switch to or pass to always has a full dash ready. On defence, [b]switch player[/b] hands you whoever is nearest the ball, so you can chase down the play without micromanaging the whole team.",
	],
	[
		"Set pieces & kickouts",
		"When you take a free, sideline or kickout, there is no countdown — the set piece arms immediately, so aim and go. At a free you can also press [b]solo[/b] to play it to yourself and run. A kickout has to leave the 40 m arc before your team can play it, so the shortest one drops just outside. When the AI takes one, it waits a beat before kicking to give you time to react and set up. A long pass from outside the 45, caught without a bounce inside the 20 m line, is a [b]mark[/b]: a free from there.",
	],
]


const HIGHLIGHT := Color8(255, 200, 60)   # the pixel font has no bold, so it is gold
const SCROLL_SPEED := 900.0   # px/s while up or down is held


func _ready() -> void:
	_build_controls()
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


## Fill the Controls tab with four columns: action, key, controller button and notes.
func _build_controls() -> void:
	for heading: String in ["Action", "Keyboard", "Controller", "What it does"]:
		_add_cell(heading, true)
	for row: Array in CONTROLS:
		for i in row.size():
			_add_cell(row[i], i == 0)


func _add_cell(text: String, highlighted: bool) -> void:
	var label := Label.new()
	label.text = text
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if highlighted:
		label.add_theme_color_override("font_color", HIGHLIGHT)
	if %ControlsGrid.get_child_count() % 4 == 3:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%ControlsGrid.add_child(label)


## Render the mechanics as headed paragraphs separated by blank lines.
func _build_mechanics_bbcode() -> String:
	var blocks := PackedStringArray()
	for entry in MECHANICS:
		blocks.append("[font_size=42][b]%s[/b][/font_size]\n%s" % [entry[0], entry[1]])
	return "\n\n".join(blocks).replace("[b]", "[color=#%s]" % HIGHLIGHT.to_html(false)) \
			.replace("[/b]", "[/color]")
