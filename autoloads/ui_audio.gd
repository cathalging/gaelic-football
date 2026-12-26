extends Node
## UiAudio — menu sounds. Every button in the game gets them by itself: a tick when a key or
## stick moves the focus to it, and a note when it is pressed. A button whose name starts with
## "Back" gets the going-back note, as does any return to the main menu.
##
## An autoload because the sound has to outlive the menu that made it. Screens that read keys
## themselves instead of using buttons call play().

const BUS := &"Effects"
const LEVELS := {&"move": -20.0, &"accept": -16.0, &"back": -16.0}

const _MOVES: Array[StringName] = [
	&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev",
]
const _MOVE_WINDOW := 100   # ms after a direction is pressed that a change of focus is its doing

var _players: Dictionary = {}   # sound → AudioStreamPlayer
var _moved_at := -1000
var _back_frame := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound: StringName in LEVELS:
		var player := AudioStreamPlayer.new()
		player.stream = SoundTakes.stream("ui_%s" % sound)
		player.volume_db = LEVELS[sound]
		player.bus = BUS
		_players[sound] = player
		add_child(player)
	get_tree().node_added.connect(_on_node_added)
	GameManager.state_changed.connect(_on_state_changed)


## Play &"move", &"accept" or &"back".
func play(sound: StringName) -> void:
	if sound == &"back":
		_back_frame = Engine.get_process_frames()
	(_players[sound] as AudioStreamPlayer).play()


func _input(event: InputEvent) -> void:
	for action in _MOVES:
		if event.is_action_pressed(action, true):
			_moved_at = Time.get_ticks_msec()
			return


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var button := node as BaseButton
		if button.focus_entered.is_connected(_on_focused):
			return   # moved within the tree
		button.focus_entered.connect(_on_focused)
		button.pressed.connect(_on_pressed.bind(button))


## Only a move the person made ticks: a screen putting the focus on its first button doesn't.
func _on_focused() -> void:
	if Time.get_ticks_msec() - _moved_at <= _MOVE_WINDOW:
		play(&"move")


func _on_pressed(button: BaseButton) -> void:
	if button.name.begins_with("Back"):
		play(&"back")
	elif _back_frame != Engine.get_process_frames():
		play(&"accept")


func _on_state_changed(state: GameManager.State) -> void:
	if state == GameManager.State.MAIN_MENU:
		play(&"back")
