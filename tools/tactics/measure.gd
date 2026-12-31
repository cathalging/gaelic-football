extends SceneTree
## Measures what tactical choices do, for TacticsEffects. Each is played by MatchRunner against a
## team balanced in everything, half the matches at home. Prints one line a match with the numbers
## of TacticsEffects.NUMBERS, for summarise.py to turn into TacticsEffects.MEASURED.
##   godot --headless --path . -s tools/tactics/measure.gd -- 24 0 "choice 0 2" "formation 1" "duty 1 1"
## "style 2" is a TeamStyle with its habits, and "quick 1" a QuickTactics for the whole match. The first two are how many matches and the number of the first. Measure "balanced" as well, to
## compare with. A match takes about 6 s, so run four at once and play at least 96 of each.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for key in args.slice(2):
		for i in range(int(args[1]), int(args[1]) + int(args[0])):
			print("%s,%s" % [key, ",".join(_play(key, i).map(func(x: float) -> String: return "%.2f" % x))])
	quit()


func _play(key: String, number: int) -> Array[float]:
	var us := _team(1, key)
	var them := _team(2, "balanced")
	var side := number % 2
	var report: MatchReport = MatchRunner.simulate(us if side == 0 else them,
			them if side == 0 else us, 5000 + number)["report"]
	var a := report.teams[side]
	var b := report.teams[1 - side]
	var goals := report.total(side, &"goals")
	var goals_against := report.total(1 - side, &"goals")
	var shots := report.total(side, &"shots")
	return [goals * 3 + report.total(side, &"points"),
			goals_against * 3 + report.total(1 - side, &"points"), goals, goals_against, shots,
			report.total(1 - side, &"shots"), a.hand_passes, a.kick_passes, a.balls_won,
			a.balls_won_high, b.balls_won, report.total(side, &"fouls"), a.kickouts_kept(),
			report.home_possession if side == 0 else 100 - report.home_possession, a.quick_scores,
			float(a.shot_metres) / maxi(shots, 1), a.energy]


func _team(id: int, key: String) -> ClubData:
	var club := ClubData.new()
	club.id = id
	club.tactics = TacticsData.new()
	for part in key.split("+"):
		var words := part.split(" ")
		match words[0]:
			"choice":
				TacticsChoices.apply(club.tactics, int(words[1]), int(words[2]))
			"formation":
				TacticsEdits.apply(club.tactics, TacticsEdits.SET_FORMATION, [int(words[1])])
			"duty":
				var places := Formation.places_of(club.tactics)
				for i in range(1, Formation.SIZE):
					if Formation.line_of(i, places[i]) == int(words[1]):
						TacticsEdits.apply(club.tactics, TacticsEdits.SET_DUTY, [i, int(words[2])])
			"style":
				TeamStyle.give(club.tactics, int(words[1]) as TeamStyle.Kind)
				TeamStyle.add_habits(club.tactics, [])
				if club.tactics.long_ball > 0.0:
					club.tactics.target_man = 14   # the players are all the same
			"quick":
				QuickTactics.apply(club.tactics, int(words[1]) as QuickTactics.Kind)
			"set":   # any number of TacticsData, to try out: "set long_kickouts 0.3"
				club.tactics.set(words[1], str_to_var(words[2]))
	return club
