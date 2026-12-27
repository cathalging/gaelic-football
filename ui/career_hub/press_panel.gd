extends HBoxContainer
## The press: a reporter's questions with the manager's answers to pick from, and beside them what the
## papers have made of it all.

signal answered(choice: int)
signal skipped
## They have read what came of it.
signal closed

var _career: Career = null
## What came of the last answer, until another manager or week is shown.
var _reaction := ""
var _shown_for := []


func show_career(career: Career) -> void:
	_career = career
	var showing := [career.seat, career.season, career.current_round]
	if showing != _shown_for:
		_shown_for = showing
		_reaction = ""
	var manager := career.managers[career.seat]
	%Reaction.text = _reaction
	%Reaction.visible = _reaction != ""
	%Interview.visible = manager.interview != null
	%Nobody.visible = manager.interview == null
	%Done.visible = manager.interview == null and _reaction != ""
	%Nobody.text = "That's the interview over. The headlines are on the right." if _reaction != "" \
			else "Nobody wants a word this week. Reporters come before big matches, after big results, and whenever they are short of a story."
	if manager.interview != null:
		_show_question(manager)
	%Standing.text = "%s." % Press.standing_text(manager)
	%StandingBar.value = manager.press
	%Cuttings.text = "\n\n".join(manager.cuttings) if not manager.cuttings.is_empty() else "Nothing about you yet."
	%Pledge.visible = manager.has_pledged


func _show_question(manager: ManagerData) -> void:
	var interview := manager.interview
	var at := interview.answers.size()
	%Portrait.show_look(People.look_of(interview.journalist), People.clothes_of(interview.journalist))
	%Journalist.text = interview.journalist
	%Outlet.text = "%s   Question %d of %d" % [interview.outlet, at + 1, interview.questions.size()]
	%Question.text = Press.question_text(_career, interview, at)
	for child in %Answers.get_children():
		%Answers.remove_child(child)
		child.queue_free()
	var answers := Press.answers_to(interview, at)
	for i in answers.size():
		var button := Button.new()
		button.text = Press.fill_in(_career, answers[i][0], interview, at)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 76
		button.pressed.connect(_on_answer_pressed.bind(i))
		%Answers.add_child(button)


## Put a controller on the first answer. Call when the panel comes into view.
func focus_first() -> void:
	if %Interview.visible:
		(%Answers.get_child(0) as Button).grab_focus()
	elif %Done.visible:
		%Done.grab_focus()


func _on_answer_pressed(choice: int) -> void:
	var manager := _career.managers[_career.seat]
	var interview := manager.interview
	var at := interview.answers.size()
	var answer: Array = Press.answers_to(interview, at)[choice]
	_reaction = "\"%s\"\n%s." % [Press.fill_in(_career, answer[0], interview, at),
			Press.effects_text(answer[1], manager, Press.fill_in(_career, "{player}", interview, at), "opposition")]
	answered.emit(choice)   # comes back through show_career()
	focus_first()


func _on_skip_pressed() -> void:
	_reaction = "Your assistant went instead, and said nothing at all for ten minutes. The press noticed."
	skipped.emit()
	focus_first()


func _on_done_pressed() -> void:
	closed.emit()
