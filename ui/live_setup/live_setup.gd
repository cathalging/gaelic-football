extends Control
## A match with friends at their own computers: wait for them or join one, then choose teams. The
## friends stay connected (GameManager.live_session) from match to match, until somebody leaves.

const TEAM_NAMES: Array[String] = ["HOME", "AWAY"]
const TEAM_COLOURS: Array[Color] = [Color(0.40, 0.62, 1.0), Color(1.0, 0.42, 0.42)]

@onready var _lists: Array[VBoxContainer] = [%HomeList, %AwayList]


func _ready() -> void:
	var settings := GameManager.settings
	%Name.text = settings.manager_name
	%Address.text = settings.friend_address
	%Code.text = settings.friend_code
	%Difficulty.options = PackedStringArray(Difficulty.NAMES)
	%Difficulty.selected = settings.difficulty
	%HomeTitle.modulate = TEAM_COLOURS[0]
	%AwayTitle.modulate = TEAM_COLOURS[1]
	%Status.text = GameManager.parting_words
	GameManager.parting_words = ""
	_follow_session()
	_refresh()
	if %Choice.visible:
		%Host.grab_focus()
	elif %Start.visible:   # back from a match with friends
		%Start.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UiAudio.play(&"back")
		_on_back_pressed()


func _follow_session() -> void:
	var session := GameManager.live_session
	if session != null:
		session.changed.connect(_refresh)
		session.ended.connect(_on_ended)


func _on_ended(why: String) -> void:
	%Status.text = why
	_refresh()
	%Join.grab_focus()


# ── Getting together ──────────────────────────────────────────────────────────

func _on_host_pressed() -> void:
	_keep_name()
	var err := GameManager.new_live_session().host(%Name.text)
	if err != OK:
		GameManager.close_live_session()
		_on_ended("Could not wait for friends (%s). Is a career already being shared from here?" % error_string(err))
		return
	%Status.text = ""
	_follow_session()
	_refresh()
	%Start.grab_focus()


func _on_join_pressed() -> void:
	_keep_name()
	GameManager.settings.friend_address = %Address.text.strip_edges()
	GameManager.settings.friend_code = %Code.text.strip_edges()
	GameManager.settings.save()
	if GameManager.new_live_session().join(%Address.text, %Code.text, %Name.text) != OK:
		GameManager.close_live_session()
		_on_ended("That address doesn't look right.")
		return
	%Status.text = "Connecting…"
	_follow_session()
	_refresh()


func _on_field_submitted(_text: String) -> void:
	_on_join_pressed()


func _keep_name() -> void:
	GameManager.settings.manager_name = %Name.text.strip_edges()
	GameManager.settings.save()


# ── The lobby ─────────────────────────────────────────────────────────────────

func _on_switch_pressed() -> void:
	var session := GameManager.live_session
	session.set_team(session.me, 1 - session.people[session.me].team)


func _on_start_pressed() -> void:
	GameManager.start_live_match()


func _on_difficulty_changed(index: int) -> void:
	GameManager.settings.difficulty = index as Difficulty.Level
	GameManager.settings.save()


func _on_back_pressed() -> void:
	if GameManager.live_session != null:
		GameManager.close_live_session()
		%Status.text = ""
		_refresh()
		%Host.grab_focus()
	else:
		GameManager.open_match_setup()


func _refresh() -> void:
	var session := GameManager.live_session
	var is_in := session != null and session.me != -1
	var was_out: bool = not %Lobby.visible
	%Choice.visible = not is_in
	%Lobby.visible = is_in
	%Join.disabled = session != null and not is_in
	%Host.disabled = %Join.disabled
	if not is_in:
		return
	for list in _lists:
		for child in list.get_children():
			child.queue_free()
	for i in session.people.size():
		var row := PanelContainer.new()
		if i == session.me:
			row.theme_type_variation = &"HighlightPanel"
		var label := Label.new()
		label.text = session.people[i].called
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(label)
		_lists[session.people[i].team].add_child(row)
	%Switch.text = "Play for %s" % TEAM_NAMES[1 - session.people[session.me].team].to_lower()
	%Start.visible = session.is_host()
	%DifficultyPanel.visible = session.is_host()
	%Invite.visible = session.is_host()
	if session.is_host():
		var addresses := CareerLink.own_addresses()
		%Invite.text = "Friends choose Quick Play, then Friend's Computer.\nAddress %s   Code %s" % [
				" or ".join(addresses.slice(0, 2)) if not addresses.is_empty() else "unknown", session.code]
		%Status.text = "Friends in another house need a tunnel to your PC, which the READ ME explains. Windows may ask to let the game through its firewall." \
				if session.people.size() == 1 else ""
	else:
		%Status.text = "The host starts the match."
		if was_out:
			%Switch.grab_focus()
