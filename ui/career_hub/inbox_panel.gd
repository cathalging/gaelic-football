extends HBoxContainer
## The manager's messages: the list on the left, and the one pointed at on the right with its
## answers.

signal message_read(message_id: int)
signal answered(message_id: int, choice: int)

var _career: Career = null
var _shown_id := 0


func _ready() -> void:
	%TextScroll.get_v_scroll_bar().changed.connect(_on_text_resized)
	%TextScroll.gui_input.connect(_on_text_input)


## Text too long for the panel can be pointed at, so that keys and controllers can scroll it.
func _on_text_resized() -> void:
	var bar: VScrollBar = %TextScroll.get_v_scroll_bar()
	%TextScroll.focus_mode = Control.FOCUS_ALL if bar.max_value > bar.page else Control.FOCUS_NONE


func _on_text_input(event: InputEvent) -> void:
	var by := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	var before: int = %TextScroll.scroll_vertical
	%TextScroll.scroll_vertical += by * 60
	if %TextScroll.scroll_vertical != before:   # at either end the focus moves on instead
		%TextScroll.accept_event()


func show_career(career: Career) -> void:
	_career = career
	# Filling the page again takes the focus from the message or the answer that was pressed.
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var had_focus := focus != null and is_ancestor_of(focus)
	for row in %Messages.get_children():
		%Messages.remove_child(row)
		row.queue_free()
	for m in career.inbox:
		%Messages.add_child(_row(m))
	if Inbox.by_id(career, _shown_id) == null and not career.inbox.is_empty():
		_shown_id = career.inbox[0].id
	_refresh()
	if had_focus and is_visible_in_tree():
		_focus_shown()


## Point at the message on show.
func _focus_shown() -> void:
	for row: Button in %Messages.get_children():
		if row.get_meta("id") == _shown_id:
			row.grab_focus()


## Open the newest message. Call when the panel comes into view.
func open_latest() -> void:
	if %Messages.get_child_count() > 0:
		_show_message(_career.inbox[0].id)


## Open one message, ready to answer.
func open_message(id: int) -> void:
	_on_row_pressed(id)


func _row(m: InboxMessage) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"SmallButton"
	button.toggle_mode = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta("id", m.id)
	button.focus_entered.connect(_show_message.bind(m.id))
	button.pressed.connect(_on_row_pressed.bind(m.id))
	return button


func _show_message(id: int) -> void:
	_shown_id = id
	%TextScroll.scroll_vertical = 0
	message_read.emit(id)
	_refresh()


func _refresh() -> void:
	for row: Button in %Messages.get_children():
		var listed := Inbox.by_id(_career, row.get_meta("id"))
		var mark := "! " if Inbox.can_answer(listed) else ("" if listed.is_read else "* ")
		row.text = mark + listed.title
		row.set_pressed_no_signal(listed.id == _shown_id)
	for button in %Answers.get_children():
		%Answers.remove_child(button)
		button.queue_free()
	var m := Inbox.by_id(_career, _shown_id)
	%Date.text = "" if m == null else "%s %d" % [
			Calendar.date_text(_career, m.day if m.day >= 0 else Calendar.day_of(_career, m.week), m.season), m.season]
	%MessageTitle.text = "No messages yet" if m == null else m.title
	%Text.text = "" if m == null else m.text
	if m == null or m.choices.is_empty():
		return
	if not Inbox.can_answer(m):
		%Text.text += "\n\n%s" % ("You answered: %s." % m.choices[m.chosen] if m.chosen != -1 \
				else "You did not answer in time.")
		return
	for i in m.choices.size():
		var button := Button.new()
		button.text = m.choices[i]
		button.custom_minimum_size.y = 60
		button.pressed.connect(func() -> void: answered.emit(m.id, i))
		%Answers.add_child(button)


func _on_row_pressed(id: int) -> void:
	_show_message(id)
	if %Answers.get_child_count() > 0:
		(%Answers.get_child(0) as Button).grab_focus()
