extends CenterContainer
## Before a match with several people's players in it: asks each in turn to press something on what
## they will play with. The computer plays for anyone who sits it out.
##
## Like the Quick Play lobby, it reads raw keys and buttons, because it has to know which device
## pressed them.

## Everyone has answered. There is a slot for each person who plays, with their player_id.
signal chosen(slots: Array[MatchPlayerSlot])
## They changed their minds, or nobody wants to play.
signal cancelled

var _players: Array[PlayerData] = []
var _slots: Array[MatchPlayerSlot] = []
var _asked := 0


func ask(players: Array[PlayerData]) -> void:
	_players = players
	_slots.clear()
	_asked = 0
	visible = true
	get_viewport().gui_release_focus()   # Space and A are for joining here
	_refresh()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()   # first, as the last answer leaves this screen
		match event.button_index:
			JOY_BUTTON_A:
				_take(false, event.device)
			JOY_BUTTON_X:
				_next()
			JOY_BUTTON_B:
				_cancel()
	elif event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		match event.physical_keycode if event.physical_keycode != 0 else event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				_take(true, 0)
			KEY_X:
				_next()
			KEY_ESCAPE:
				_cancel()


## The device is theirs, unless somebody has it already.
func _take(is_keyboard: bool, device: int) -> void:
	if _slots.size() == MatchConfig.MAX_SEATS or _slots.any(func(s: MatchPlayerSlot) -> bool:
			return s.is_keyboard == is_keyboard and (is_keyboard or s.device_id == device)):
		%Problem.text = "Somebody is playing with that already."
		return
	UiAudio.play(&"accept")
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = is_keyboard
	slot.device_id = device
	slot.player_id = _players[_asked].id
	_slots.append(slot)
	_next()


func _next() -> void:
	_asked += 1
	if _asked < _players.size():
		_refresh()
		return
	if _slots.is_empty():
		_cancel()
		return
	visible = false
	chosen.emit(_slots)


func _cancel() -> void:
	UiAudio.play(&"back")
	visible = false
	cancelled.emit()


func _refresh() -> void:
	%Whose.text = "%s, what are you playing with?" % _players[_asked].display_name.get_slice(" ", 0)
	%Problem.text = ""
	var lines: Array[String] = []
	for i in _players.size():
		var answer := "…"
		if i < _asked:
			answer = "The computer plays for them"
			for s in _slots:
				if s.player_id == _players[i].id:
					answer = "Keyboard and mouse" if s.is_keyboard else "Controller %d" % (s.device_id + 1)
		lines.append("%s: %s" % [_players[i].display_name, answer])
	%People.text = "\n".join(lines)


func _on_sit_out_pressed() -> void:
	_next()


func _on_cancel_pressed() -> void:
	_cancel()
