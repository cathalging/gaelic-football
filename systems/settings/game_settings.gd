class_name GameSettings
extends RefCounted
## GameSettings — the player's choices on the settings screen, kept between sessions in
## user://settings.cfg. GameManager owns the one in use. After changing a value, call save()
## and the matching apply method. Settings belong to this computer, not to a career.

const PATH := "user://settings.cfg"
const DEFAULT_WINDOW := Vector2i(1280, 720)
const WINDOW_SIZES: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440),
	Vector2i(3200, 1800), Vector2i(3840, 2160),
]
## Audio buses with a volume setting. A bus that doesn't exist is skipped.
const BUSES: Array[StringName] = [&"Master", &"Effects", &"Crowd"]

var difficulty := Difficulty.Level.NORMAL
## Show what can be pressed along the bottom of a match (see ControlBar): never, until each control has been
## learnt, or always.
enum Reminders { OFF, UNTIL_LEARNT, ALWAYS }
var reminders := Reminders.UNTIL_LEARNT
## Which have been learnt. In a file of its own; one made here is never saved.
var hints := HintProgress.new()
## Shake controllers when players meet (see MatchImpacts).
var rumble := true
## Lines of commentary during a match (see CommentaryBar): none, only for goals and other big moments, or all.
enum Talk { OFF, BIG, ALL }
var commentary := Talk.ALL
## Say what each page of a career is for the first time it is opened, and what is worth a look in the first
## weeks (see CareerGuide). `seen_pages` is what has been said already.
var career_tips := true
var seen_pages: Array[String] = []
var fullscreen := false
var window_size := DEFAULT_WINDOW
var volumes: Dictionary[StringName, float] = {&"Master": 1.0, &"Effects": 1.0, &"Crowd": 1.0}

## What was typed last to join a friend's career, or to start one.
var friend_address := ""
## The code that went with it, to come back after losing the connection.
var friend_code := ""
var manager_name := ""


## The saved settings, or the defaults for anything missing or unreadable.
static func load_saved(path: String = PATH) -> GameSettings:
	var s := GameSettings.new()
	if path == PATH:
		s.hints = HintProgress.load_saved()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return s
	# Saved by name, so adding a level later doesn't change what a player chose.
	s.difficulty = Difficulty.Level.get(file.get_value("match", "difficulty", ""), Difficulty.Level.NORMAL)
	# It used to be only on or off.
	var usual := "UNTIL_LEARNT" if file.get_value("match", "control_bar", true) != false else "OFF"
	s.reminders = Reminders.get(file.get_value("match", "reminders", usual), Reminders.UNTIL_LEARNT)
	s.rumble = file.get_value("match", "rumble", true) != false
	s.commentary = Talk.get(file.get_value("match", "commentary", "ALL"), Talk.ALL)
	s.career_tips = file.get_value("careers", "tips", true) != false
	var seen: Variant = file.get_value("careers", "seen", [])
	if seen is Array:
		for page: Variant in seen:
			s.seen_pages.append(str(page))
	s.fullscreen = file.get_value("display", "fullscreen", false) == true
	var saved_size: Variant = file.get_value("display", "window_size", DEFAULT_WINDOW)
	if saved_size is Vector2i and saved_size in WINDOW_SIZES:
		s.window_size = saved_size
	for bus in BUSES:
		var volume: Variant = file.get_value("volume", bus, 1.0)
		if volume is float or volume is int:
			s.volumes[bus] = clampf(volume, 0.0, 1.0)
	s.friend_address = str(file.get_value("friends", "address", ""))
	s.friend_code = str(file.get_value("friends", "code", ""))
	s.manager_name = str(file.get_value("friends", "name", ""))
	return s


func save(path: String = PATH) -> void:
	var file := ConfigFile.new()
	file.set_value("match", "difficulty", Difficulty.Level.find_key(difficulty))
	file.set_value("match", "reminders", Reminders.find_key(reminders))
	file.set_value("match", "rumble", rumble)
	file.set_value("match", "commentary", Talk.find_key(commentary))
	file.set_value("careers", "tips", career_tips)
	file.set_value("careers", "seen", Array(seen_pages))
	file.set_value("display", "fullscreen", fullscreen)
	file.set_value("display", "window_size", window_size)
	for bus in BUSES:
		file.set_value("volume", bus, volumes[bus])
	file.set_value("friends", "address", friend_address)
	file.set_value("friends", "code", friend_code)
	file.set_value("friends", "name", manager_name)
	var err := file.save(path)
	if err != OK:
		push_error("GameSettings: could not save %s (%s)" % [path, error_string(err)])


## Somebody has opened this page of a career. True if it is their first time and it should be explained.
func see_page(key: String) -> bool:
	if key in seen_pages:
		return false
	seen_pages.append(key)
	save()
	return career_tips


## Turn the tips in careers on or off. Turned on, they start again from the first.
func set_career_tips(on: bool) -> void:
	career_tips = on
	if on:
		seen_pages.clear()
	save()


## Window sizes that fit on the screen the game is on, title bar included.
func sizes_that_fit(window: Window) -> Array[Vector2i]:
	var room := DisplayServer.screen_get_usable_rect(window.current_screen).size
	var out: Array[Vector2i] = []
	for s in WINDOW_SIZES:
		if s == DEFAULT_WINDOW or (s.x < room.x and s.y < room.y):
			out.append(s)
	return out


## False when the game can't change its window: inside the editor's Game tab, or headless.
static func can_change_window() -> bool:
	return not Engine.is_embedded_in_editor() and DisplayServer.get_name() != "headless"


func apply_display(window: Window) -> void:
	if not can_change_window():
		return
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		return
	window.mode = Window.MODE_WINDOWED
	window.size = window_size if window_size in sizes_that_fit(window) else DEFAULT_WINDOW
	window.move_to_center()


func apply_volumes() -> void:
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index == -1:
			continue
		var volume := volumes[bus]
		AudioServer.set_bus_mute(index, volume <= 0.0)
		# Squared, because half the loudness is much less than half the signal. 1 is 0 dB.
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume * volume, 0.0001)))
