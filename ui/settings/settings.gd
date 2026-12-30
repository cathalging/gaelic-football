extends Control
## Settings — difficulty, display and volume. Every change takes effect and is saved at once
## (see GameSettings), so there is nothing to confirm on the way out.

const VOLUME_STEPS := 10
const REMINDERS: Array[String] = [
	"Nothing at the bottom of a match about what you can press.",
	"A line at the bottom of a match with what you can press. Each control goes once you know it.",
	"A line at the bottom of a match with everything you can press at that moment.",
]
const COMMENTARY: Array[String] = [
	"No commentary during a match.",
	"A line on screen for goals, penalties and close finishes.",
	"A line on screen about scores, saves and whatever else is worth a mention.",
]
const LOCKED_NOTE := "Run the game in its own window to change this."

var _settings: GameSettings = null
var _sizes: Array[Vector2i] = []

@onready var _volume_rows: Dictionary[StringName, SettingRow] = {
	&"Master": %MasterVolume, &"Effects": %EffectsVolume, &"Crowd": %CrowdVolume,
}


func _ready() -> void:
	_settings = GameManager.settings
	%Difficulty.options  = PackedStringArray(Difficulty.NAMES)
	%Difficulty.selected = _settings.difficulty
	%ControlBar.options  = PackedStringArray(["Off", "Until learnt", "Always"])
	%ControlBar.selected = _settings.reminders
	%Rumble.options      = PackedStringArray(["Off", "On"])
	%Rumble.selected     = 1 if _settings.rumble else 0
	%Commentary.options  = PackedStringArray(["Off", "Big moments", "All"])
	%Commentary.selected = _settings.commentary
	%CareerTips.options  = PackedStringArray(["Off", "On"])
	%CareerTips.selected = 1 if _settings.career_tips else 0
	_show_display()
	for bus in _volume_rows:
		_setup_volume(bus, _volume_rows[bus])
	for row: SettingRow in find_children("*", "SettingRow"):
		row.focus_entered.connect(_describe.bind(row))
	%BackButton.focus_entered.connect(func() -> void: %Description.text = "")
	%Difficulty.grab_focus()


func _show_display() -> void:
	_sizes = _settings.sizes_that_fit(get_window())
	var names := PackedStringArray()
	for s in _sizes:
		names.append("%d × %d" % [s.x, s.y])
	%Screen.options      = PackedStringArray(["Window", "Fullscreen"])
	%Screen.selected     = 1 if _settings.fullscreen else 0
	%Screen.locked       = not GameSettings.can_change_window()
	%WindowSize.options  = names
	%WindowSize.selected = maxi(_sizes.find(_settings.window_size), 0)
	%WindowSize.locked   = _settings.fullscreen or not GameSettings.can_change_window()


func _setup_volume(bus: StringName, row: SettingRow) -> void:
	var names := PackedStringArray()
	for i in VOLUME_STEPS + 1:
		names.append("%d%%" % (i * 100 / VOLUME_STEPS) if i > 0 else "Off")
	row.options  = names
	row.selected = roundi(_settings.volumes[bus] * VOLUME_STEPS)
	row.visible  = AudioServer.get_bus_index(bus) != -1
	row.changed.connect(_on_volume_changed.bind(bus))


## Explain the focused row at the foot of the screen.
func _describe(row: SettingRow) -> void:
	var text := ""
	if row == %Difficulty:
		text = Difficulty.DESCRIPTIONS[row.selected] \
				+ "\nIt changes how AI players on both teams react, never their speed, skill or luck."
	elif row == %ControlBar:
		text = REMINDERS[row.selected] + "\nEvery control is in the match menu too, under Controls."
	elif row == %Rumble:
		text = "Controllers shake when your player is tackled, blocks a kick or runs into somebody."
	elif row == %Commentary:
		text = COMMENTARY[row.selected]
	elif row == %CareerTips:
		text = "Says what each page of a career is for, the first time you open it.\nTurn it off and on again to start from the first tip."
	elif row == %Screen or row == %WindowSize:
		if not GameSettings.can_change_window():
			text = LOCKED_NOTE
		elif row.locked:
			text = "Fullscreen always fills the screen."
	%Description.text = text


func _on_difficulty_changed(index: int) -> void:
	_settings.difficulty = index as Difficulty.Level
	_settings.save()
	_describe(%Difficulty)


func _on_control_bar_changed(index: int) -> void:
	_settings.reminders = index as GameSettings.Reminders
	_settings.save()
	_describe(%ControlBar)


func _on_rumble_changed(index: int) -> void:
	_settings.rumble = index == 1
	_settings.save()


func _on_commentary_changed(index: int) -> void:
	_settings.commentary = index as GameSettings.Talk
	_settings.save()
	_describe(%Commentary)


func _on_career_tips_changed(index: int) -> void:
	_settings.set_career_tips(index == 1)


func _on_screen_changed(index: int) -> void:
	_settings.fullscreen = index == 1
	_change_display()


func _on_window_size_changed(index: int) -> void:
	_settings.window_size = _sizes[index]
	_change_display()


func _change_display() -> void:
	_settings.save()
	_settings.apply_display(get_window())
	_show_display()


func _on_volume_changed(index: int, bus: StringName) -> void:
	_settings.volumes[bus] = float(index) / VOLUME_STEPS
	_settings.save()
	_settings.apply_volumes()


func _on_back_pressed() -> void:
	GameManager.return_to_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		GameManager.return_to_main_menu()
