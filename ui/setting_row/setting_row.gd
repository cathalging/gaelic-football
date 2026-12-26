class_name SettingRow
extends PanelContainer
## SettingRow — one line of a settings screen: a name, and a value to step through.
##
## The row takes the focus as a whole. Left and right (keys, D-pad or stick) change the
## value and accept steps on to the next one. With a mouse, click the arrows, or drag the
## slider if `as_slider` is set.

## The value was changed by the player, to this place in `options`.
signal changed(index: int)

@export var title := ""
@export var options: PackedStringArray = []
## Show a slider instead of arrows, for amounts such as a volume.
@export var as_slider := false

## The chosen place in `options`. Setting it from code does not emit `changed`.
var selected := 0:
	set(value):
		selected = clampi(value, 0, maxi(options.size() - 1, 0))
		_refresh()

## A row that can't be changed now is greyed out, but can still be read.
var locked := false:
	set(value):
		locked = value
		_refresh()

@onready var _title: Label = %Title
@onready var _value: Label = %Value
@onready var _slider: HSlider = %Slider
@onready var _previous: Button = %Previous
@onready var _next: Button = %Next


func _ready() -> void:
	focus_entered.connect(_show_focus)
	focus_exited.connect(_show_focus)
	mouse_entered.connect(grab_focus)
	_show_focus()
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	_title.text = title
	_value.text = options[selected] if selected < options.size() else ""
	_slider.visible   = as_slider
	_previous.visible = not as_slider
	_next.visible     = not as_slider
	_slider.max_value = maxi(options.size() - 1, 1)
	_slider.set_value_no_signal(selected)
	_slider.editable   = not locked
	_previous.disabled = locked or selected == 0
	_next.disabled     = locked or selected >= options.size() - 1
	modulate.a = 0.55 if locked else 1.0


func _gui_input(event: InputEvent) -> void:
	var before := selected
	if _pressed(event, "ui_left"):
		_step(-1)
	elif _pressed(event, "ui_right"):
		_step(1)
	elif event.is_action_pressed("ui_accept") and not as_slider:
		_choose((selected + 1) % maxi(options.size(), 1))
	else:
		return
	accept_event()
	if selected != before:
		UiAudio.play(&"move")


## True if `event` presses `action`. A key may repeat, but a stick, which sends an event for
## every small movement, counts once per push.
func _pressed(event: InputEvent, action: String) -> bool:
	if event is InputEventJoypadMotion:
		return event.is_action_pressed(action) and Input.is_action_just_pressed(action)
	return event.is_action_pressed(action, true)


func _step(by: int) -> void:
	_choose(clampi(selected + by, 0, options.size() - 1))


func _choose(index: int) -> void:
	if locked or index == selected:
		return
	selected = index
	changed.emit(selected)


func _show_focus() -> void:
	if has_focus() and (Input.is_action_pressed("ui_up") or Input.is_action_pressed("ui_down")):
		UiAudio.play(&"move")   # the same tick that buttons give
	theme_type_variation = &"FocusedRow" if has_focus() else &"SettingRow"


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)


func _on_slider_value_changed(value: float) -> void:
	if int(value) != selected:
		UiAudio.play(&"move")
	_choose(int(value))
