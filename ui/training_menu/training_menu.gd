class_name TrainingMenu
extends CanvasLayer
## The list of drills over the paused training ground, with what each one teaches. The training
## ground opens it and is told what was pressed.

signal resumed
signal leave_requested
signal chosen(index: int)
## Something was pressed or moved while the menu was open, when the match gets no input.
signal input_seen(event: InputEvent)

## Seconds the buttons ignore presses after a drill is done, so that one meant for the drill
## doesn't start the next.
const GUARD := 0.6

var _drills: Array[Drill] = []
var _progress: TrainingProgress = null
var _is_keyboard := true
var _shown := 0
var _can_resume := false


func _ready() -> void:
	visible = false


## Show the drills. `current` is the one being practised, or null. `is_finished` when it has just
## been done, which moves on to the next.
func open(drills: Array[Drill], current: Drill, progress: TrainingProgress, is_keyboard: bool,
		is_finished: bool) -> void:
	_drills = drills
	_progress = progress
	_is_keyboard = is_keyboard
	_can_resume = current != null
	if %List.get_child_count() == 0:
		_build_list()
	_refresh_list()
	%BackToDrillButton.visible = _can_resume
	%Note.text = "%s done!" % current.title if is_finished else ""
	visible = true
	var next := _next_after(drills.find(current))
	if current != null and not is_finished:
		_show(drills.find(current))
		%BackToDrillButton.grab_focus()
		return
	_show(next)
	(%List.get_child(next) as Button).grab_focus()
	if is_finished:
		_set_buttons_disabled(true)
		await get_tree().create_timer(GUARD).timeout
		_set_buttons_disabled(false)
		(%List.get_child(next) as Button).grab_focus()


## This is a session in a Player Career, with one drill and this many tries left.
func show_session(tries_left: int) -> void:
	%Best.text = "You have %d tries. The more of them go right, the more you improve this week." % tries_left
	%Note.text = "Leaving ends the session" if _can_resume else ""
	%LeaveButton.text = "End the session" if _can_resume else "Back"
	(%List.get_child(0) as Button).text = "Start"
	(%List.get_child(0) as Button).visible = not _can_resume


## The controls in the text are for this device.
func set_device(is_keyboard: bool) -> void:
	_is_keyboard = is_keyboard
	if visible:
		_show(_shown)


func close() -> void:
	if visible:
		visible = false
		resumed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	input_seen.emit(event)
	if not (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		return
	get_viewport().set_input_as_handled()
	if _can_resume:
		close()
	else:
		leave_requested.emit()


func _build_list() -> void:
	for i in _drills.size():
		var button := Button.new()
		button.text = _drills[i].title
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.theme_type_variation = &"SmallButton"
		button.focus_entered.connect(_show.bind(i))
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(_on_drill_pressed.bind(i))
		%List.add_child(button)
		var mark := Label.new()
		mark.name = "Mark"
		mark.theme_type_variation = &"SmallLabel"
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.offset_right = -20.0
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.text = "Done"
		button.add_child(mark)


func _refresh_list() -> void:
	for i in _drills.size():
		%List.get_child(i).get_node("Mark").visible = _progress.is_done(_drills[i].id)


func _set_buttons_disabled(on: bool) -> void:
	for button: Button in %List.get_children() + [%BackToDrillButton, %LeaveButton]:
		button.disabled = on


## The first drill not done yet, from the one after `index` round to it, or just the one after.
func _next_after(index: int) -> int:
	for i in _drills.size():
		var place := (index + 1 + i) % _drills.size()
		if not _progress.is_done(_drills[place].id):
			return place
	return (index + 1) % _drills.size()


func _show(index: int) -> void:
	_shown = index
	var d := _drills[index]
	%Title.text = d.title
	%Aim.text = d.aim
	var lines: PackedStringArray = []
	for line in d.how:
		var words := ControlNames.fill_in(line, _is_keyboard)
		lines.append(words)
	%How.text = "\n\n".join(lines)
	var best := _progress.best(d.id)
	%Best.text = "Do it %d times to finish the drill." % d.goal \
			+ ("  Your best is %d in a row." % best if best > 0 else "")


func _on_drill_pressed(index: int) -> void:
	visible = false
	chosen.emit(index)


func _on_leave_pressed() -> void:
	leave_requested.emit()
