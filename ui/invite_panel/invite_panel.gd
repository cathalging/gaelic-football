class_name InvitePanel
extends ColorRect
## Over a career's home screen, asks whether to play a match live with somebody at another computer,
## and says how it goes with one that was proposed. The hub hands it CareerManager.invite.

## One of the things in Meetings: how they will take part, or NO.
signal answered(how: String)

const HOW_TEXT: Dictionary[String, String] = {
	Meetings.PLAY: "%s will be on the pitch.",
	Meetings.WATCH: "%s will manage from the sideline.",
}

@onready var _buttons: Array[Button] = [%Play, %Watch, %Start, %Close]


func show_invite(invite: MatchInvite, is_championship: bool = false) -> void:
	visible = invite != null
	if invite == null:
		return
	var is_question := invite.kind == MatchInvite.Kind.ASKED
	var can_sit_out := invite.can_sit_out()
	var is_still_on := invite.kind == MatchInvite.Kind.STILL_ON
	var is_guest := invite.how in [Meetings.TOGETHER, Meetings.COME]
	%Play.visible = (is_question and invite.how != Meetings.COME) or is_still_on
	%Play.text = "Go back" if is_still_on else "Play"
	%Watch.visible = is_question and (is_guest or not can_sit_out)
	%Watch.text = "Watch" if is_guest else "Manage"
	%Start.visible = invite.kind == MatchInvite.Kind.WAITING and can_sit_out
	match invite.kind:
		MatchInvite.Kind.ASKED:
			%Heading.text = "%s wants to play your match live" % invite.by
			%Detail.text = "%s, how will you take part?\n%s" % [invite.whom.manager_name,
					HOW_TEXT.get(invite.how, "%s will take part.") % invite.by]
			%Close.text = "Not live"
			if is_guest:
				var is_together := invite.how == Meetings.TOGETHER
				%Heading.text = "%s %s" % [invite.by, "wants you on the pitch" if is_together
						else "is about to play another of you"]
				%Detail.text = "%s, you have no match of your own. %s" % [Managers.called(invite.whom),
						"Play on %s's team, or watch?" % invite.by if is_together else "Do you want to watch?"]
				%Close.text = "Not now"
			elif can_sit_out:
				%Heading.text = "%s is starting your match" % invite.by
				%Detail.text = "%s, do you want to play in it?\nIf not, the computer plays for you." \
						% Managers.names_text(invite.everyone().map(Managers.called))
				%Close.text = "Sit it out"
		MatchInvite.Kind.WAITING:
			%Heading.text = "Waiting for an answer"
			%Detail.text = "The match starts as soon as everybody has answered." if can_sit_out \
					else "The match starts as soon as they accept."
			%Close.text = "Never mind"
		MatchInvite.Kind.OFF:
			%Heading.text = "No live match"
			%Detail.text = invite.why if can_sit_out or is_championship and not invite.is_needed \
					else "%s\n%s, or ask again." % [invite.why, "Simulate it" if is_championship
							else "Finish your week to have it simulated"]
			%Close.text = "OK"
		MatchInvite.Kind.STILL_ON:
			%Heading.text = "Your match is still on"
			%Detail.text = "The computer is playing for you until you are back." if can_sit_out \
					else "The computer is in charge until you are back."
			%Close.text = "Leave it"
	_keep_focus_inside()
	if invite.kind == MatchInvite.Kind.WAITING:
		%Close.grab_focus()   # pressing Play twice must not start it without them


## The arrows must not reach the screen behind.
func _keep_focus_inside() -> void:
	var shown := _buttons.filter(func(b: Button) -> bool: return b.visible)
	for i in shown.size():
		var button := shown[i] as Button
		var left := button.get_path_to(shown[maxi(i - 1, 0)])
		var right := button.get_path_to(shown[mini(i + 1, shown.size() - 1)])
		button.focus_neighbor_left = left
		button.focus_neighbor_right = right
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
		button.focus_previous = left
		button.focus_next = right
	(shown[0] as Button).grab_focus()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		answered.emit(Meetings.NO)


func _on_play_pressed() -> void:
	answered.emit(Meetings.PLAY)


func _on_watch_pressed() -> void:
	answered.emit(Meetings.WATCH)


func _on_start_pressed() -> void:
	answered.emit(Meetings.START)


func _on_close_pressed() -> void:
	answered.emit(Meetings.NO)
