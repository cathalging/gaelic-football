extends VBoxContainer
## What to say to the team at half time, or how it went down.

signal talked(talk: int)


func show_squad(squad: MatchSquad) -> void:
	var lead := squad.half_time.x
	var better := squad.half_time.y
	%Facts.text = "At half time you were %s, against a team that is %s." % [
			"level" if lead == 0 else "%d %s %s" % [absi(lead), "point" if absi(lead) == 1 else "points", "ahead" if lead > 0 else "behind"],
			"about as good as yours" if better == 0 else "%d rating %s %s than yours" % [absi(better),
			"point" if absi(better) == 1 else "points", "weaker" if better > 0 else "stronger"]]
	for old in %Talks.get_children():
		%Talks.remove_child(old)
		old.queue_free()
	%Said.visible = squad.talk != -1
	%Help.visible = squad.talk == -1
	if squad.talk != -1:
		var did: Array = HalfTimeTalk.reaction(squad.talk, lead, better)
		%Said.text = "\"%s.\"\n\n%s\n\n%s" % [HalfTimeTalk.TALKS[squad.talk][0], did[1],
				"It made no difference." if did[0] == 0 else "They play %d%% %s from here on." % [
				absi(did[0]), "better" if did[0] > 0 else "worse"]]
		return
	for i in HalfTimeTalk.TALKS.size():
		var button := Button.new()
		button.text = HalfTimeTalk.TALKS[i][0]
		button.custom_minimum_size.y = 70
		button.pressed.connect(talked.emit.bind(i))
		%Talks.add_child(button)
		var help := Label.new()
		help.theme_type_variation = &"SmallLabel"
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.text = HalfTimeTalk.TALKS[i][1]
		%Talks.add_child(help)


func can_talk() -> bool:
	return %Talks.get_child_count() > 0


## Put a controller on the first thing to say.
func focus_first() -> void:
	if can_talk():
		(%Talks.get_child(0) as Button).grab_focus()
