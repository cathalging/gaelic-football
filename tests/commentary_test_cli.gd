extends SceneTree
## Checks the commentary: every line that can be said, what is said of each moment, and that a played match
## is the same with it as without.
##   godot --headless --fixed-fps 60 --path . -s tests/commentary_test_cli.gd
## With `-- lines` it plays a whole match and prints what was said and when.

const LONGEST := 80

var _failures := 0
var _said: Array[String] = []
var _weights: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_lines()
	_check_words()
	_check_scores()
	_check_others()
	_check_clock()
	_check_verdicts()
	await _check_bar()
	_check_settings()
	await _check_match()
	print("Commentary checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)


## Every line, filled in with long names.
func _check_lines() -> void:
	var known := {"who": "Ó Súilleabháin", "other": "Ó Súilleabháin", "team": "Roscommon", "rival": "Westmeath",
			"gap": "seven points", "count": "seven", "nth": "seventh", "left": "five"}
	var bad: Array[String] = []
	var seen: Dictionary[String, bool] = {}
	for kind in CommentaryLines.LINES:
		for line: String in CommentaryLines.LINES[kind]:
			var text := line.format(known)
			if text.length() > LONGEST or "{" in text or seen.has(line) or "—" in line:
				bad.append(line)
			seen[line] = true
			for word in line.to_lower().split(" "):
				if word.trim_suffix(".").trim_suffix(",") in ["he", "she", "him", "her", "his", "hers"]:
					bad.append(line)
	_check("%d lines, all short, different and filled in (%s)" % [seen.size(), bad], bad.is_empty())


func _check_words() -> void:
	_check("players go by surname, or by number", Commentary.called("Con Ó Sé") == "Ó Sé"
			and Commentary.called("No. 14") == "number 14" and Commentary.called("") == "")
	_check("a gap in words", Commentary.gap_words(1) == "a point" and Commentary.gap_words(4) == "four points")
	_check("every sentence has a capital", Commentary._with_capitals("two! number 4. so close.") == "Two! Number 4. So close.")


func _begin(occasion: MatchOccasion = null) -> Commentary:
	var c := Commentary.new("Kerry", "Dublin", occasion, 5)
	c.said.connect(func(text: String, _team: int, weight: Commentary.Weight) -> void:
		_said.append(text)
		_weights.append(weight))
	_said.clear()
	_weights.clear()
	return c


func _player(team: int, called := "Con Murphy") -> PlayerMatchStats:
	var s := PlayerMatchStats.new()
	s.team = team
	s.player_name = called
	return s


func _score(c: Commentary, by: PlayerMatchStats, worth := 1, from := Commentary.From.PLAY, set_up_by := "") -> void:
	if worth == 3:
		by.goals += 1
	else:
		by.points += worth
		by.two_pointers += int(worth == 2)
	c.scored(by.team, by, worth, from, set_up_by)


## Whether the last thing said is a line for `kind`.
func _was(kind: StringName) -> bool:
	if _said.is_empty():
		return false
	for line: String in CommentaryLines.LINES[kind]:
		var pattern := RegEx.new()
		var text := line.to_lower()
		for sign: String in [".", "?"]:
			text = text.replace(sign, "\\" + sign)
		for part: String in ["who", "other", "team", "rival", "gap", "count", "nth", "left"]:
			text = text.replace("{%s}" % part, ".+")
		pattern.compile("^%s$" % text)
		if pattern.search(_said[-1].to_lower()) != null:
			return true
	return false


func _check_is(what: String, kind: StringName) -> void:
	_check("%s: \"%s\"" % [what, _said[-1] if not _said.is_empty() else ""], _was(kind))


func _check_scores() -> void:
	var c := _begin()
	var home := _player(0)
	var away := _player(1, "Seán Burke")
	_score(c, home)
	_check_is("the first score", &"first")
	c.minute_began(Commentary.SLOW_START)
	_score(c, away)
	_check_is("the other side's first", &"off_the_mark")
	_score(c, _player(1, "Pat Daly"))
	_check_is("into the lead", &"lead")
	_score(c, home)
	_check_is("level", &"level")
	_score(c, home)
	_check_is("into the lead again", &"lead")
	for i in 2:
		_score(c, _player(0, "Player Number%d" % i))
	_check_is("four in a row", &"run")
	_score(c, _player(1, "Pat Daly"), 2, Commentary.From.FREE)
	_check_is("a two-pointer from a free", &"two_free")
	_score(c, away, 3, Commentary.From.PENALTY)
	_check_is("a penalty", &"goal_penalty")
	_check("goals are big", _weights[-1] == Commentary.Weight.BIG)
	_score(c, away, 3)
	_check_is("a second goal", &"goal_again")
	c.scored(0, away, 3, Commentary.From.PLAY, "")
	_check_is("one in their own net", &"goal_odd")

	c = _begin()
	_score(c, home)
	_score(c, away)
	_check_is("nobody waited for an answer at once", &"level")

	c = _begin()
	c._lead = -1
	c._scores = [8, 9]
	c.minute_began(58)
	_score(c, home)
	_check_is("a late leveller", &"late_level")
	_check("which is big", _weights[-1] == Commentary.Weight.BIG)
	_score(c, _player(0, "Pat Daly"))
	_check_is("and a late lead", &"late_lead")
	_score(c, _player(1, "Pat Daly"), 3)
	_check_is("and a goal that turns it", &"goal_turns")
	c = _begin()
	c._lead = -5
	c._scores = [3, 9]
	c.minute_began(56)
	_score(c, _player(0), 2)
	_check_is("a late score that isn't enough", &"late_gap")


func _check_others() -> void:
	var c := _begin()
	var keeper := _player(0, "Tom Kane")
	keeper.saves = 1
	c.saved(keeper, true, Commentary.From.PLAY)
	_check_is("a great save", &"save_great")
	keeper.saves = 3
	c.saved(keeper, true, Commentary.From.PLAY)
	_check_is("a third save", &"save_again")
	c.saved(keeper, true, Commentary.From.PENALTY)
	_check_is("a penalty saved", &"save_penalty")
	for i in 3:
		c.wide(_player(1), true, Commentary.From.PLAY)
	_check_is("a near miss", &"wide_close")
	c.wide(_player(1), true, Commentary.From.PLAY)
	_check_is("a fourth wide", &"wides")
	c._lead = 1
	c._minute = 59
	c.wide(_player(1), false, Commentary.From.PLAY)
	_check_is("a late wide by the side behind", &"wide_late")
	c.blocked(_player(0))
	_check_is("a block", &"block")
	c._minute = 60   # when nothing is left out
	c.won_ball(_player(0), true)
	_check_is("a ball won near goal", &"cleared")
	c.shootout_kick(_player(0), _player(1, "Tom Kane"), false, true)
	_check("a penalty saved in a shoot-out is about the keeper: \"%s\"" % _said[-1],
			_was(&"shootout_saved"))
	# Nothing is said twice in a row.
	c = _begin()
	var is_repeated := false
	for i in 60:
		c.penalty_given(0)
		is_repeated = is_repeated or (_said.size() > 1 and _said[-1] == _said[-2])
	_check("no line is said twice in a row", not is_repeated)


func _check_clock() -> void:
	var o := MatchOccasion.new()
	o.is_derby = true
	_begin(o).started(1)
	_check_is("a derby starts", &"start_derby")
	o.is_final = true
	_begin(o).started(1)
	_check_is("a final starts", &"start_final")
	var c := _begin()
	c.started(2)
	_check_is("a level second half", &"second_level")
	c._scored_at = [50, 50]
	c.minute_began(51)
	_check_is("ten minutes left", &"time_level")
	c._lead = 1
	c.minute_began(56)
	_check("five left, a point in it: \"%s\"" % _said[-1], _was(&"time_close") and "five" in _said[-1].to_lower())
	var before := _said.size()
	c._lead = 9
	c.minute_began(59)
	_check("nothing when it is won", _said.size() == before)
	c = _begin()
	for minute in range(2, 30):
		c.minute_began(minute)
	_check("a long wait for a score is mentioned once", _said.size() == 1 and _was(&"drought"))


func _check_verdicts() -> void:
	var c := _begin()
	_said.append(c.verdict(-1))
	_check_is("a draw", &"end_draw")
	c._lead = 1
	_said.append(c.verdict(0))
	_check_is("a point in it", &"end_point")
	c._lead = -14
	_said.append(c.verdict(1))
	_check_is("a hammering", &"end_rout")
	c._furthest_behind = [0, 8]
	_said.append(c.verdict(1))
	_check("a comeback: \"%s\"" % _said[-1], _was(&"end_comeback") and "eight" in _said[-1])


func _check_bar() -> void:
	var bar := CommentaryBar.new()
	root.add_child(bar)
	const W := Commentary.Weight
	_check("a small line is said when it is quiet", bar.say("One", Color.WHITE, W.SMALL))
	await _seconds(1.0)
	_check("and comes up", bar.shown() == "One")
	_check("another small one waits for quiet", not bar.say("Two", Color.WHITE, W.SMALL))
	_check("a bigger one cuts in", bar.say("Three", Color.WHITE, W.USUAL))
	await _seconds(1.0)
	_check("one as big lets it be read", not bar.say("Four", Color.WHITE, W.USUAL) and bar.shown() == "Three")
	bar.say("Penalty!", Color.WHITE, W.BIG)
	_check("a big one never waits, even for another", bar.say("Goal!", Color.WHITE, W.BIG))
	await _seconds(6.5)
	_check("it goes by itself", bar.shown() == "")
	bar.level = GameSettings.Talk.BIG
	_check("only big moments, if that is what they want", not bar.say("Five", Color.WHITE, W.USUAL)
			and bar.say("Six", Color.WHITE, W.BIG))
	bar.level = GameSettings.Talk.OFF
	_check("or nothing", not bar.say("Seven", Color.WHITE, W.BIG))
	Engine.time_scale = 4.0
	bar.level = GameSettings.Talk.ALL
	bar._age = INF
	bar.say("Eight", Color.WHITE, W.BIG)
	await _seconds(1.5)
	_check("a line stays as long at four times the speed", bar.shown() == "Eight")
	Engine.time_scale = 1.0
	bar.free()


func _seconds(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await process_frame


func _check_settings() -> void:
	const PATH := "user://commentary_test.cfg"
	var s := GameSettings.new()
	_check("all of it to begin with", s.commentary == GameSettings.Talk.ALL)
	s.commentary = GameSettings.Talk.BIG
	s.save(PATH)
	_check("the setting is kept", GameSettings.load_saved(PATH).commentary == GameSettings.Talk.BIG)
	DirAccess.remove_absolute(PATH)


## The same minutes with and without anybody commentating, and how much is said.
func _check_match() -> void:
	var is_whole := "lines" in OS.get_cmdline_user_args()
	var with_it := await _play(is_whole, true)
	if is_whole:
		return
	var without := await _play(false, false)
	_check("a match is the same without it", with_it == without)


## The match to play: 7, or what comes after "lines".
func _seed() -> int:
	var last := OS.get_cmdline_user_args().slice(-1)
	return int(last[0]) if not last.is_empty() and last[0].is_valid_int() else 7


func _play(is_whole: bool, has_commentary: bool) -> Array:
	await _seconds(0.2)   # so that nothing is left of the match before
	var game := root.get_node("GameManager")
	var cfg := MatchConfig.new()
	cfg.match_seed = _seed()
	cfg.home_club = Appearance.exhibition_club(0)
	cfg.away_club = Appearance.exhibition_club(1)
	cfg.occasion = MatchOccasion.new()
	cfg.occasion.is_derby = true
	var names: Array[String] = ["Murphy", "Kelly", "Byrne", "Walsh", "Daly", "Burke", "Nolan", "Ó Sé", "Keane", "Doyle"]
	for club: ClubData in [cfg.home_club, cfg.away_club]:
		for i in club.squad.size():
			club.squad[i].id = i + 1 + 100 * int(club == cfg.away_club)
			club.squad[i].display_name = "%s %s" % ["Con" if i % 2 == 0 else "Pat", names[i % 10]]
	game.match_config = cfg
	var scene: Node = (load("res://scenes/match/MatchScene.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var bar: CommentaryBar = scene.get_node("HUD").commentary
	if not has_commentary:
		scene._commentary.said.disconnect(scene._hud.say)
		bar.silence()
	var shown: Array[String] = [""]
	var lines := 0
	var steps := 0
	while not scene._full_time and (is_whole or steps < 60 * 45):
		await physics_frame
		steps += 1
		if bar.shown() != shown[0]:
			shown[0] = bar.shown()
			if shown[0] != "":
				lines += 1
				if is_whole:
					print("%4d s  %2d'  %s %s  %s" % [steps / 60, scene._recorder.minute, scene._scores()[0],
							scene._scores()[1], shown[0]])
	if is_whole:
		print("%d lines in %d s. Board: %s" % [lines, steps / 60, scene.get_node("BreakBoard/%Note").text])
	elif has_commentary:
		_check("%d lines in 45 s of a match" % lines, lines >= 1 and lines <= 12)
	var out := [scene._scores(), scene._ball.global_position,
			scene._all_players().map(func(ai: AIPlayer) -> Vector2: return ai.global_position)]
	scene.free()
	return out
