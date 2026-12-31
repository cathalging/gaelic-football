class_name GameDrill
extends Drill
## A small game: score, or stop the other side from scoring.

const TIME_LIMIT := 45.0

var _defending := false


static func attack() -> GameDrill:
	var d := GameDrill.new()
	d.id = &"attack"
	d.title = "Three on three: attack"
	d.aim = "Score before they win the ball"
	d.goal = 3
	d.hint = "Pass before the tackle comes, and dash with {sprint} when a defender glows red"
	d.how = [
		"Everything together. You always control whoever has the ball.",
		"Pass before the tackle comes, solo before your steps run out, and dash when a defender glows red.",
		"A point is worth 1 and a goal 3. Here either will do.",
	]
	return d


static func defend() -> GameDrill:
	var d := GameDrill.new()
	d._defending = true
	d.hint = "{switch_player} takes the team-mate nearest the ball. {tackle} on the white"
	d.id = &"defend"
	d.title = "Three on three: defend"
	d.aim = "Win the ball before they score"
	d.goal = 3
	d.how = [
		"Press {switch_player} to take over the team-mate nearest the ball.",
		"Or hold {team_press} to send a team-mate at the ball while you mark somebody.",
		"Stay between them and the goal, let them come to you, and tackle on the white with {tackle}.",
		"A kick takes them time to charge, and your ring fills faster while they do.",
	]
	return d


func set_up() -> void:
	# Each side's inside forwards and the backs who mark them.
	if _defending:
		ground.field([3, 2, 4], [13, 14, 15])
	else:
		ground.field([14, 13, 15], [2, 3, 4])
	var end := -1.0 if _defending else 1.0
	for i in 3:
		var y := (i - 1) * 170.0
		var attacker := ground.away(13 + i) if _defending else ground.home(13 + i)
		var marker := ground.home(2 + i) if _defending else ground.away(2 + i)
		var at := _around(Vector2(end * (400.0 + (0.0 if i == 1 else 130.0)), y), Vector2(25.0, 25.0))
		ground.place(attacker, at)
		ground.place(marker, at + Vector2(end * 85.0, 0.0))
		if i == 1:
			ground.give_ball(attacker)


func step(_delta: float) -> void:
	if elapsed > TIME_LIMIT:
		ground.fail("Out of time")


func on_score(by_us: bool, is_goal: bool) -> void:
	if by_us:
		ground.succeed("Goal!" if is_goal else "Point!")
	else:
		ground.fail("They scored")


func on_gathered(by: AIPlayer) -> void:
	var ours := by.team == ground.trainee.team
	if _defending and ours:
		ground.succeed("Your ball!")
	elif not _defending and not ours:
		ground.fail("They won it")


func on_out() -> void:
	if _defending:
		ground.succeed("Out of play. Well defended!")
	else:
		ground.fail("Out of play")
