extends SceneTree
## Plays every answer of every longer story in a Player Career, and checks what kind of person the answers make.
## Run: godot --headless --path . -s tests/story_lines_test_cli.gd
## Exits with code 1 if any check fails.

const PARTS := 5

var _failures := 0
var _finished := 0


func _initialize() -> void:
	_check_rows()
	_check_every_way()
	_check_silence()
	_check_moving()
	_check_persona()
	_check("every part ran to the end", _finished == PARTS)
	print("Story checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _new_career() -> Career:
	return PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0, LookData.new())


## Every step can be reached, leads on to a later one, and the story ends.
func _check_rows() -> void:
	var names := {}
	for row in StoryLines.STORIES:
		_check("%s is there once" % row[0], not names.has(row[0]))
		names[row[0]] = true
		var reached := {0: true}
		var fine := true
		for i in row[3].size():
			fine = fine and reached.has(i) and not row[3][i][3].is_empty()
			for option: Array in row[3][i][3]:
				if option[3] == StoryLines.END:
					continue
				fine = fine and option[3] > i and option[3] < row[3].size() and option[4] >= 1
				reached[option[3]] = true
		_check("%s goes somewhere" % row[0], fine)
	_finished += 1


func _begin(career: Career, row: Array) -> void:
	var life := career.player_life
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	if row[2] == "veteran":
		career.managed_club.squad[3].age = PlayerGrowth.RETIRES_AT - 1
	var them := PlayerEvents.who(career, row[2], rng) if row[2] != "" else null
	life.story = row[0]
	life.story_step = 0
	life.story_about = them.id if them != null else 0
	life.stories_told.append(row[0])
	StoryLines._ask(career)


## Take each way through each story, by step.
func _check_every_way() -> void:
	for row in StoryLines.STORIES:
		for step in row[3].size():
			for choice in row[3][step][3].size():
				var career := _new_career()
				_begin(career, row)
				career.player_life.story_step = step
				career.inbox.clear()
				StoryLines._ask(career)
				var m := career.inbox[0]
				var way := "%s, step %d, answer %d" % [row[0], step, choice]
				var ok: bool = m.sender != "" and m.choices.size() == row[3][step][3].size() and Inbox.answer(career, m.id, choice)
				ok = ok and "{" not in m.title + m.text and "%" not in m.title + m.text
				var next: int = row[3][step][3][choice][3]
				if next == StoryLines.END:
					ok = ok and career.player_life.story == ""
				else:
					for week in row[3][step][3][choice][4]:
						ok = ok and career.inbox[0] == m
						StoryLines.after_week(career, null)
					ok = ok and career.inbox[0] != m and career.inbox[0].kind == Inbox.STORY and career.player_life.story_step == next
				var text := CareerStore.to_text(career)
				ok = ok and CareerStore.to_text(CareerStore.from_text(text)) == text
				if not ok:
					_check(way, false)
	_check("every answer of every story works", _failures == 0)
	_finished += 1


## Saying nothing ends it.
func _check_silence() -> void:
	var career := _new_career()
	_begin(career, StoryLines.STORIES[0])
	_check("a story waits for an answer", StoryLines.after_week(career, null) and career.player_life.story != "")
	for i in 3:
		Inbox.after_week(career)
	StoryLines.after_week(career, null)
	_check("and ends without one", career.player_life.story == "" and career.player_life.stories_told.size() == 1)
	_finished += 1


func _check_moving() -> void:
	var career := _new_career()
	var clubs := career.clubs.filter(func(c: ClubData) -> bool: return c != career.managed_club)
	for row in StoryLines.STORIES:
		if row[0] in ["pitch", "peg"]:
			_begin(career, row)
			PlayerDeals._arrive(career, clubs.pop_front())
			_check("%s %s" % [row[0], "goes with them" if row[0] == "pitch" else "stays behind"],
					(career.player_life.story != "") == (row[0] == "pitch") and Inbox.can_answer(career.inbox[0]) == (row[0] == "pitch"))
			StoryLines._end(career.player_life)
	_finished += 1


func _check_persona() -> void:
	var rng := RandomNumberGenerator.new()
	for row: Array in [[PlayerEvents.Change.TRUST, Persona.Kind.PROFESSIONAL], [PlayerEvents.Change.FAME, Persona.Kind.SHOWMAN],
			[PlayerEvents.Change.SQUAD, Persona.Kind.HEART]]:
		var career := _new_career()
		Persona.after_week(career, rng)
		_check("nobody knows what a newcomer is like", Persona.of(career.player_life) == Persona.Kind.NONE)
		for i in 6:
			PlayerEvents.apply(career, {row[0]: 4, PlayerEvents.Change.ENERGY: -5})
		Persona.after_week(career, rng)
		_check("answers make them %s" % Persona.KINDS[row[1]][0].to_lower(), Persona.of(career.player_life) == row[1])
		var text := CareerStore.to_text(career)
		_check("which is saved exactly", CareerStore.to_text(CareerStore.from_text(text)) == text)
	_finished += 1


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
