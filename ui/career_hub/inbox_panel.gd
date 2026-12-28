extends HBoxContainer
## The manager's messages: the list on the left, by who sent them, and the one pointed at on the right with
## its answers.

signal message_read(message_id: int)
signal answered(message_id: int, choice: int)

## The folders, and whose messages are in each. The first two are everything and what needs an answer.
const FOLDERS: Array[String] = ["All", "Answer", "Team", "Office", "News"]
const _TEAM: Array[String] = [Inbox.PLAYER, People.MANAGER, People.ASSISTANT, People.PHYSIO, People.PSYCHOLOGIST, People.SCOUT, People.ACADEMY]
const _OFFICE: Array[String] = [People.CHAIR, People.SECRETARY, People.SUPPORTER]
const ROW_HEIGHT := 92

var _career: Career = null
var _folder := 0
var _shown_id := 0


func _ready() -> void:
	%TextScroll.get_v_scroll_bar().changed.connect(_on_text_resized)
	%TextScroll.gui_input.connect(_on_text_input)
	for i in FOLDERS.size():
		var button := Button.new()
		button.theme_type_variation = &"SmallButton"
		button.toggle_mode = true
		button.text = FOLDERS[i]
		button.pressed.connect(_on_folder_pressed.bind(i))
		%Folders.add_child(button)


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
	var listed := career.inbox.filter(_is_in_folder)
	for m: InboxMessage in listed:
		%Messages.add_child(_row(m))
	if not listed.any(func(m: InboxMessage) -> bool: return m.id == _shown_id):
		_shown_id = listed[0].id if not listed.is_empty() else 0
	%Folders.visible = career.inbox.any(func(m: InboxMessage) -> bool: return m.sender_job != "")
	for i in FOLDERS.size():
		(%Folders.get_child(i) as Button).set_pressed_no_signal(i == _folder)
	_refresh()
	if had_focus and is_visible_in_tree():
		_focus_shown()


func _is_in_folder(m: InboxMessage) -> bool:
	match _folder:
		1: return Inbox.can_answer(m)
		2: return m.sender_job in _TEAM
		3: return m.sender_job in _OFFICE
		4: return m.sender_job == People.GAMES
	return true


func _on_folder_pressed(folder: int) -> void:
	_folder = folder
	show_career(_career)
	(%Folders.get_child(folder) as Button).grab_focus()


## Point at the message on show.
func _focus_shown() -> void:
	for row: Button in %Messages.get_children():
		if row.get_meta("id") == _shown_id:
			row.grab_focus()


## Open the newest message. Call when the panel comes into view.
func open_latest() -> void:
	if _folder != 0:
		_folder = 0
		show_career(_career)
	if %Messages.get_child_count() > 0:
		_show_message(_career.inbox[0].id)


## Open the newest message that wants an answer, if any does.
func open_question() -> void:
	for m in _career.inbox:
		if Inbox.can_answer(m):
			open_message(m.id)
			return


## Open one message, ready to answer.
func open_message(id: int) -> void:
	if _folder != 0:
		_folder = 0
		show_career(_career)
	_on_row_pressed(id)


## The title, over who sent it and when.
func _row(m: InboxMessage) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"SmallButton"
	button.toggle_mode = true
	button.set_meta("id", m.id)
	button.focus_entered.connect(_show_message.bind(m.id))
	button.pressed.connect(_on_row_pressed.bind(m.id))
	button.custom_minimum_size.y = ROW_HEIGHT
	var lines := VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	button.add_child(lines)
	for text: String in ["", "%s%s" % ["%s, " % m.sender if m.sender != "" else "", _date_of(m)]]:
		var label := Label.new()
		label.text = text
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text != "":
			label.theme_type_variation = &"SmallLabel"
		lines.add_child(label)
	button.set_meta("title", lines.get_child(0))
	return button


func _date_of(m: InboxMessage) -> String:
	return Calendar.date_text(_career, m.day if m.day >= 0 else Calendar.day_of(_career, m.week), m.season)


func _show_message(id: int) -> void:
	_shown_id = id
	%TextScroll.scroll_vertical = 0
	message_read.emit(id)
	_refresh()


func _refresh() -> void:
	for row: Button in %Messages.get_children():
		var listed := Inbox.by_id(_career, row.get_meta("id"))
		var mark := "! " if Inbox.can_answer(listed) else ("" if listed.is_read else "* ")
		(row.get_meta("title") as Label).text = mark + listed.title
		row.set_pressed_no_signal(listed.id == _shown_id)
	for button in %Answers.get_children():
		%Answers.remove_child(button)
		button.queue_free()
	var m := Inbox.by_id(_career, _shown_id)
	%Date.text = "" if m == null else "%s %d" % [_date_of(m), m.season]
	_show_sender(m)
	%MessageTitle.text = "Nothing here" if m == null else m.title
	%Text.text = "" if m == null else m.text
	if m == null or m.choices.is_empty():
		return
	if not Inbox.can_answer(m):
		%Text.text += "\n\n%s" % ("You answered: %s." % m.choices[m.chosen].trim_suffix(".") if m.chosen != -1 \
				else "You did not answer in time.")
		return
	for i in m.choices.size():
		var button := Button.new()
		button.text = m.choices[i]
		button.custom_minimum_size.y = 60 if m.choices.size() <= 3 else 50
		if m.choices.size() > 3:
			button.theme_type_variation = &"SmallButton"
		button.pressed.connect(func() -> void: answered.emit(m.id, i))
		%Answers.add_child(button)


func _show_sender(m: InboxMessage) -> void:
	%Sender.visible = m != null and m.sender != ""
	%Date.visible = not %Sender.visible
	if not %Sender.visible:
		return
	%SenderName.text = m.sender
	%SenderJob.text = "%s, %s" % [m.sender_job, %Date.text]
	var club := DecisionRules.club_by_id(_career, m.sender_club)
	var player := TransferRules.player_by_id(_career, m.sender_player) if m.sender_player != 0 else null
	if player != null:
		%Portrait.show_look(Appearance.look_of(player), Appearance.home_kit_of(club))
	else:
		%Portrait.show_look(People.look_of(m.sender), People.clothes_of(m.sender, club))


func _on_row_pressed(id: int) -> void:
	_show_message(id)
	if %Answers.get_child_count() > 0:
		(%Answers.get_child(0) as Button).grab_focus()
