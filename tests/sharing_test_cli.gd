extends SceneTree
## Checks a career shared between two computers, with two copies of the game on this one: the host
## runs this script, and starts it again as the guest. The guest uses the real screens to join.
## Run: godot --headless --fixed-fps 60 --path . -s tests/sharing_test_cli.gd
## Exits with code 1 if any check fails on either side. The player's own careers and settings are
## left alone. Give it `-- <folder>`, without --headless, to save pictures of the host's screens
## there, and `-- guest <folder>` is what the guest is started with.
##
## They only meet through the career, and through notes, where each leaves the other a word or a
## copy of its career to compare.

const UdpTunnel := preload("res://tests/udp_tunnel.gd")

var _patience := 60_000   # milliseconds to wait for the other side

# A test that extends this one has its own, so that both can run at once.
var _save := "user://sharing_test.json"
var _notes := "user://sharing_test_"
var _port := 24699
var _mode := 1   # a GameManager.CareerMode
var _failures := 0
## Set by the last line of each side's part, as a script error would only skip the rest of it.
var _is_finished := false
var _is_guest := false
var _pictures := ""
var _tunnel: UdpTunnel = null
# By node, because a script run with -s is compiled before the autoloads have names.
var _game: Node = null
var _careers: Node = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_is_guest = not args.is_empty() and args[0] == "guest"
	if _is_guest:
		args.remove_at(0)
	if not args.is_empty():
		_pictures = args[0]
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("GameManager")
	_careers = root.get_node("CareerManager")
	_game.career_mode = _mode
	if _is_guest:
		await _be_guest()
		_check("the guest ran to the end", _is_finished)
		if _tunnel != null:
			_tunnel.close()
			_check("packets leave a tunnel room to wrap them (%d bytes at most)" % _tunnel.biggest, _tunnel.biggest <= 1400)
	else:
		_clear_notes()
		await _be_host()
		_check("the host ran to the end", _is_finished)
		_clear_notes()
		DirAccess.remove_absolute(_save)
		print("Sharing checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


# ── The host ──────────────────────────────────────────────────────────────────

func _be_host() -> void:
	_careers.save_path = _save
	_careers._set_career(CareerFactory.create("Glenvarra", 7, Career.PRO))
	Managers.rename(_career(), 0, "Ann")
	_game.open_career_hub()
	await _frames(3)
	var hub := current_scene
	var overview: Node = hub.get_node("%OverviewPanel")
	hub.get_node("%ManagersButton").pressed.emit()
	_check("a career can be shared", _careers.start_sharing(_port) and _careers.sharing_code().length() == 6)
	_check("the page says how to join", _careers.sharing_code() in hub.get_node("%ManagersPanel/%SharingNote").text)
	await _picture("sharing")
	_leave_note("code", _careers.sharing_code())
	var guest := OS.create_process(OS.get_executable_path(), _guest_arguments())

	_check("a guest takes over a club", await _until(func() -> bool: return _careers.guest_count() == 1))
	var career := _career()
	var ben := career.managers[1]
	_check("as a manager of their own", career.managers.size() == 2 and ben.manager_name == "Ben"
			and not _careers.is_here(ben))
	_check("the host isn't asked whose turn it is", career.seat == 0 and not hub.get_node("%Handover").visible)
	await _picture("shared-managers")
	await _compare("decided", "what a guest decides happens on both sides")
	_check("the training they set", ben.club.training_intensity == SquadLife.Intensity.HARD)
	_careers.set_training(SquadLife.Intensity.LIGHT, 0)
	await _compare("host-decided", "what the host decides does too")

	# Ben plays his match, and waits. He changes his mind once.
	_check("a guest's match counts", await _until(func() -> bool: return ben.is_ready))
	var f := LeagueRules.club_fixture(career, ben.club, career.current_round)
	_check("with its report", f.played and f.report != null)
	await _compare("played", "and is the same on both sides")
	_check("a guest can go back to their week", await _until(func() -> bool: return not ben.is_ready))
	_leave_note("reopened", "")
	_check("and finish it again", await _until(func() -> bool: return ben.is_ready))
	var week := career.current_round
	_check("the week waits for the host", not _careers.is_closing_round())
	overview.get_node("%Simulate").pressed.emit()
	_check("and is played after them", await _until(func() -> bool: return career.current_round == week + 1))
	await _compare("new-week", "both have the new week")

	# The host finishes first this time.
	overview.get_node("%Simulate").pressed.emit()
	await _frames(3)
	_check("the host waits", career.seat == 0 and overview.get_node("%Match").text == "Waiting for Ben"
			and not overview.get_node("%Play").visible)
	await _picture("waiting")
	_leave_note("host-ready", "")
	_check("until the guest is done", await _until(func() -> bool: return career.current_round == week + 2))

	# Ben drops out, and is played here until he comes back.
	_leave_note("leave", "")
	_check("a guest leaves", await _until(func() -> bool: return _careers.guest_count() == 0))
	await _frames(2)
	_check("the host can play for them", _careers.managers_here().size() == 2)
	_leave_note("come-back", "")
	_check("they come back", await _until(func() -> bool: return _careers.guest_count() == 1))
	_check("to the same club", career.managers.size() == 2 and not _careers.is_here(ben))
	await _compare("back", "with the career as it is now")

	# A meeting between two computers, which they don't ask to play live (see live_career_test_cli.gd).
	while Managers.opponent_in(career, _careers.managed_fixture(), career.managed_club) == null:
		WeekRules.finish_week(career)
	career.managers.map(func(m: ManagerData) -> void: m.is_sacked = false)
	_careers._prepare_round()
	_careers._start_week()
	await _frames(2)
	_check("two managers apart can play each other", await _until(func() -> bool:
		return overview.get_node("%Play").visible and "another computer" in overview.get_node("%Detail").text))
	week = career.current_round
	overview.get_node("%Simulate").pressed.emit()
	_check("their match is simulated", await _until(func() -> bool: return career.current_round == week + 1))
	await _compare("met", "with the same result for both")

	_careers.stop_sharing()
	_check("the guest is told it is over", await _until(func() -> bool:
		return not OS.is_process_running(guest)))
	_check("and had nothing to complain of", OS.get_process_exit_code(guest) == 0)
	_check("the host carries on", _careers.managers_here().size() == 2 and not _careers.is_sharing())
	_is_finished = true


func _guest_arguments() -> PackedStringArray:
	var out := PackedStringArray(["--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"-s", get_script().resource_path])
	out.append_array(["--rendering-driver", "opengl3", "--audio-driver", "Dummy"] if _pictures != "" else ["--headless"])
	out.append_array(["--", "guest"])
	if _pictures != "":
		out.append(_pictures)
	return out


## Wait for the guest's copy of the career, and hold it against this one.
func _compare(note: String, what: String) -> void:
	var came: bool = await _until(func() -> bool: return _has_note(note))
	_check(what, came and _read_note(note) == _text_of_career())
	_leave_note(note + "-seen", "")


# ── The guest ─────────────────────────────────────────────────────────────────

## What a guest types: a name and another port than the game's, as a tunnel gives.
func _address() -> String:
	if _tunnel == null:
		_tunnel = UdpTunnel.new()
		_tunnel.open(_port)
	return "localhost:%d" % _tunnel.port


func _be_guest() -> void:
	var settings: GameSettings = _game.settings
	var typed := [settings.friend_address, settings.manager_name]
	await _send_nonsense()
	await _play_as_guest()
	settings.friend_address = typed[0]
	settings.manager_name = typed[1]
	settings.save()


## Someone who doesn't know the code gets nowhere, and neither do messages that make no sense.
func _send_nonsense() -> void:
	var link := CareerLink.new()
	var heard: Array[Dictionary] = []
	link.received.connect(func(_peer: int, message: Dictionary, _text: String) -> void: heard.append(message))
	link.join("127.0.0.1:%d" % _port)
	await _until(func() -> bool:
		link.poll()
		return link.was_connected())
	link._peer.put_packet("nonsense".to_utf8_buffer())
	link._peer.put_packet(PackedByteArray([255, 255, 255, 255, 1, 2, 3]))
	link.send(CareerLink.HOST, {"is": "decide", "kind": DecisionRules.READY, "numbers": [1], "words": []})
	link.send(CareerLink.HOST, {"is": "take", "seat": 0})
	link.send(CareerLink.HOST, {"is": ["hello"]})
	for i in 60:
		link.poll()
		await create_timer(0.005).timeout
	_check("strangers are told nothing", heard.is_empty())
	link.send(CareerLink.HOST, {"is": "hello", "protocol": CareerSession.PROTOCOL,
			"version": CareerStore.VERSION, "game": "0.0", "game_label": "0.0 (abc1234)"})
	await _until(func() -> bool:
		link.poll()
		return not heard.is_empty())
	_check("another version of the game is refused, and both are named", not heard.is_empty()
			and "0.0 (abc1234)" in str(heard[0].get("why")) and GameVersion.label() in str(heard[0].get("why")))
	link.close()


func _play_as_guest() -> void:
	_game.start_manager_career()
	await _frames(3)
	current_scene.get_node("%JoinFriend").pressed.emit()
	await _picture("join")
	var view: Node = current_scene.get_node("%JoinView")
	for wrong: Array in [["", "doesn't look right"], ["name.ply.gg:port", "doesn't look right"],
			["nobody.invalid:24642", "No computer has that name"]]:
		view.get_node("%Address").text = wrong[0]
		view.get_node("%Connect").pressed.emit()
		_check("told what is wrong with the address \"%s\"" % wrong[0], await _until(func() -> bool:
			return wrong[1] in view.get_node("%Status").text and not view.get_node("%Connect").disabled))
	view.get_node("%Address").text = " udp://%s/ " % _address()
	view.get_node("%Code").text = "WRONG1"
	view.get_node("%Connect").pressed.emit()
	_check("a wrong code is refused", await _until(func() -> bool:
		return view.get_node("%Status").text == "That is not the host's code."))
	_check("and can be put right", not view.get_node("%Connect").disabled)
	view.get_node("%Code").text = _read_note("code").to_lower()
	view.get_node("%Connect").pressed.emit()
	_check("the right one opens the lobby", await _until(func() -> bool: return view.get_node("%Lobby").visible))
	_check("where the host's own club is taken", view.get_node("%Seats").get_child_count() == 1
			and view.get_node("%Seats").get_child(0).disabled)
	view.get_node("%Name").text = "Ben"
	await _picture("lobby-online")
	var club: String = view._choices[0].club_name
	view.get_node("%Take").pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "CareerHub")
	await _frames(3)
	var hub := current_scene
	var overview: Node = hub.get_node("%OverviewPanel")
	_check("they are in charge of the club they chose", _career().managed_club.club_name == club
			and hub.get_node("%ClubName").text == club and not hub.get_node("%Handover").visible)
	_check("and can't change who plays", not hub.get_node("%ManagersPanel/%AddRow").visible)
	await _picture("guest")

	# Decisions that aren't allowed, and ones that are.
	_careers.decide(ManagerDecision.make(DecisionRules.BID, _career().managed_club, [-5]))
	_careers.decide(ManagerDecision.make("no such thing", _career().managed_club, [1, 2, 3], ["x"]))
	var first: PlayerData = _career().managed_club.squad[0]
	_careers.swap_players(0, 1)
	_careers.change_tactics("save_tactics", [] as Array[int], ["Mine"] as Array[String])
	if not _career().inbox.is_empty():
		_careers.mark_read(_career().inbox[0].id)
	# Last, because its arrival is what shows that everything before it has been done too.
	_careers.set_training(SquadLife.Intensity.HARD, 1)
	await _until(func() -> bool:
		return _career().managed_club.training_intensity == SquadLife.Intensity.HARD)
	_check("their team changes", _career().managed_club.squad[1] == first)
	await _show_host("decided")
	await _until(func() -> bool:
		return _career().managers[0].club.training_intensity == SquadLife.Intensity.LIGHT)
	await _show_host("host-decided")

	overview.get_node("%Play").pressed.emit()
	await _frames(3)
	_check("they can play their match", current_scene.name == "MatchScene")
	var f: FixtureData = _careers._playing
	root.get_node("MatchEngine").report_play_result(MatchSimulator.simulate(f.home, f.away, 1))
	await _until(func() -> bool: return _career().managers[1].is_ready)
	current_scene._leave()
	await _frames(3)
	overview = current_scene.get_node("%OverviewPanel")
	_check("and then wait", overview.get_node("%Match").text == "Waiting for Ann")
	await _picture("guest-waiting")
	await _show_host("played")
	overview.get_node("%Simulate").pressed.emit()
	await _until(func() -> bool: return _has_note("reopened"))
	var week := _career().current_round
	_careers.finish_turn()
	await _until(func() -> bool: return _career().current_round == week + 1)
	await _frames(2)
	_check("the page moves to the new week", overview.get_node("%Match").text != "Waiting for Ann")
	await _show_host("new-week")
	await _until(func() -> bool: return _has_note("host-ready"))
	_careers.finish_turn()
	await _until(func() -> bool: return _has_note("leave") and _career().current_round == week + 2)
	current_scene._on_menu_pressed()
	await _frames(3)
	_check("leaving goes to the menu", current_scene.name == "MainMenu" and _career() == null)

	await _until(func() -> bool: return _has_note("come-back"))
	_game.start_manager_career()
	await _frames(3)
	current_scene.get_node("%JoinFriend").pressed.emit()
	view = current_scene.get_node("%JoinView")
	_check("the address is remembered", _address() in view.get_node("%Address").text)
	view.get_node("%Code").text = _read_note("code")
	view.get_node("%Connect").pressed.emit()
	await _until(func() -> bool: return view.get_node("%Lobby").visible)
	_check("their own manager is free", not view.get_node("%Seats").get_child(1).disabled)
	view.get_node("%Seats").get_child(1).pressed.emit()
	await _until(func() -> bool: return current_scene != null and current_scene.name == "CareerHub")
	await _frames(3)
	await _show_host("back")

	await _until(func() -> bool:
		return Managers.opponent_in(_career(), _careers.managed_fixture(), _career().managed_club) != null)
	week = _career().current_round
	_careers.finish_turn()
	await _until(func() -> bool: return _career().current_round == week + 1)
	await _show_host("met")
	await _until(func() -> bool: return _career() == null)
	await _frames(3)
	_check("they are told why it ended", current_scene.name == "CareerStart"
			and "Lost the connection" in current_scene.get_node("%JoinView/%Status").text)
	_is_finished = true


## Give the host this copy of the career, and wait until it has looked.
func _show_host(note: String) -> void:
	_leave_note(note, _text_of_career())
	await _until(func() -> bool: return _has_note(note + "-seen"))


# ── Getting about ─────────────────────────────────────────────────────────────

func _career() -> Career:
	return _careers.active_career


## The career as it would be saved, but for whose turn it is, which is each computer's own.
func _text_of_career() -> String:
	var career := _career()
	var seat := career.seat
	career.seat = 0
	var text := CareerStore.to_text(career)
	career.seat = seat
	return text


## Written in full before it gets its name, so that nobody reads half of it.
func _leave_note(note: String, text: String) -> void:
	var file := FileAccess.open(_notes + note + ".new", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute(_notes + note + ".new", _notes + note)


func _has_note(note: String) -> bool:
	return FileAccess.file_exists(_notes + note)


func _read_note(note: String) -> String:
	return FileAccess.get_file_as_string(_notes + note)


func _clear_notes() -> void:
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with(_notes.get_file()):
			DirAccess.remove_absolute("user://" + file)


## Wait for something the other side does. Returns false if it never happens.
func _until(happened: Callable) -> bool:
	var stop := Time.get_ticks_msec() + _patience
	while Time.get_ticks_msec() < stop:
		if happened.call():
			return true
		await process_frame
		OS.delay_msec(1)
	return false


func _picture(title: String) -> void:
	if _pictures == "":
		return
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png(_pictures.path_join(title + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s %s%s" % ["ok   " if passed else "FAIL ", "(guest) " if _is_guest else "", what])
	if not passed:
		_failures += 1
