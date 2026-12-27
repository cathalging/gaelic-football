extends HBoxContainer
## What to tell the team before the match: how things stand on the right, and what can be said on the left.

signal talked(talk: int)
## They have read how it went.
signal closed


func show_career(career: Career) -> void:
	var manager := career.managers[career.seat]
	var rival := ManManagement.rival_of(career)
	var can_talk := ManManagement.can_talk_to_team(career)
	%Talks.visible = can_talk
	%Heading.text = "Before you play %s" % rival.club_name if rival != null else "No match this week"
	%Said.visible = not can_talk
	%Done.visible = manager.team_talk != -1
	%Said.text = "There is nobody to play, so there is nothing to say."
	if manager.team_talk != -1:
		var did := manager.team_talk_did
		%Said.text = "\"%s.\"\n\n%s" % [ManManagement.TEAM_TALKS[manager.team_talk][0],
				"It worked. They will play %d%% better in this match." % did if did > 0 else (
				"It didn't work. They will play %d%% worse in this match." % -did if did < 0 \
				else "It made no difference.")]
	for child in %Talks.get_children():
		%Talks.remove_child(child)
		child.queue_free()
	if can_talk:
		for i in ManManagement.TEAM_TALKS.size():
			_add_talk(i)
	if rival != null:
		_show_facts(career, rival)
	%Facts.visible = rival != null


func _add_talk(talk: int) -> void:
	var button := Button.new()
	button.text = ManManagement.TEAM_TALKS[talk][0]
	button.custom_minimum_size.y = 70
	button.pressed.connect(func() -> void:
		talked.emit(talk)   # comes back through show_career()
		focus_first())
	%Talks.add_child(button)
	var help := Label.new()
	help.theme_type_variation = &"SmallLabel"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = ManManagement.TEAM_TALKS[talk][1]
	%Talks.add_child(help)


func _show_facts(career: Career, rival: ClubData) -> void:
	var club := career.managed_club
	var last := Press.last_match(career)
	var outcome := LeagueRules.outcome(last, club) if last != null else 0
	%Facts.text = "Team ratings: %s %d, %s %d.\n\nThe mood in your team: %s.\n\nYour last match: %s." % [
			club.club_name, SquadRules.team_rating(club), rival.club_name, SquadRules.team_rating(rival),
			PlayerWords.mood_text(ManManagement.team_morale(club)).to_lower(),
			"none yet this season" if last == null else ["defeat", "a draw", "a win"][outcome + 1] + " against %s" \
			% Press.other_side(last, club).club_name]


## Put a controller on the first thing to say. Call when the panel comes into view.
func focus_first() -> void:
	if %Talks.visible:
		(%Talks.get_child(0) as Button).grab_focus()
	elif %Done.visible:
		%Done.grab_focus()


func _on_done_pressed() -> void:
	closed.emit()
