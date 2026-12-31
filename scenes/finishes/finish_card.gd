class_name FinishCard
extends CanvasLayer
## FinishCard — what a classic finish came to: the medal, what the next one takes, and how it really ended.

signal again_requested
signal next_requested
signal leave_requested

## Seconds the buttons ignore presses, so that one meant for the match doesn't skip it.
const GUARD := 0.6
const MEDAL_SIZE := 156.0


func _ready() -> void:
	visible = false


func open(finish: Finish, medal: Finish.Medal, is_best: bool, score: String, level: Difficulty.Level) -> void:
	%Medal.medal = medal
	%Medal.custom_minimum_size = Vector2.ONE * MEDAL_SIZE
	%Result.text = Finish.MEDAL_NAMES[medal] + ("!" if medal != Finish.Medal.NONE else "")
	%Score.text = score
	%Note.text = "Your best yet on %s" % Difficulty.NAMES[level] if is_best else ""
	%Note.visible = is_best
	var next := mini(medal + 1, Finish.Medal.GOLD) as Finish.Medal
	%Target.text = "" if medal == Finish.Medal.GOLD else "For %s: %s" % [Finish.MEDAL_NAMES[next].to_lower(),
			finish.target(next).to_lower()]
	%Target.visible = medal != Finish.Medal.GOLD
	%History.text = "%s: %s" % [finish.match_name, finish.history]
	visible = true
	UiAudio.play(&"accept" if medal != Finish.Medal.NONE else &"back")
	_set_disabled(true)
	await get_tree().create_timer(GUARD).timeout
	_set_disabled(false)
	(%Next if medal == Finish.Medal.GOLD else %Again).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and not %Again.disabled and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		leave_requested.emit()


func _set_disabled(on: bool) -> void:
	for button: Button in [%Again, %Next, %Leave]:
		button.disabled = on


func _on_again_pressed() -> void:
	again_requested.emit()


func _on_next_pressed() -> void:
	next_requested.emit()


func _on_leave_pressed() -> void:
	leave_requested.emit()
