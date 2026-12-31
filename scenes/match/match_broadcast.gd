class_name MatchBroadcast
extends Node
## MatchBroadcast — sends the match running here to the other computers it is played from, and
## gives what people press there to their seats. GuestMatch is the other end.
##
## Every step it sends a MatchSnapshot, which may get lost. What happens once, such as a sound or
## a message on the HUD, goes as a cue, which always arrives, with the step it belongs to. A new
## way to show something needs its method in CUES and a `cued` signal where it is done.
##
## What is said, by the "is" of the message:
##   guest to host: ready, hold, order, speed; and packets of InputFrames
##   host to guest: cue, line_up, held, team, go, full_time, over; and packets of MatchSnapshots

## Node in the match scene → what a cue can ask of it.
const CUES: Dictionary[String, Array] = {
	"HUD": [&"show_event", &"show_event_to", &"set_status", &"clear_status", &"update_score", &"show_card", &"show_absences",
			&"show_goal", &"hide_goal", &"say", &"show_quick"],
	"MatchAudio": [&"play"],
	"Impacts": [&"hit"],
	"CrowdAudio": [&"react_score", &"react_save", &"react_wide", &"react_foul", &"react_break",
			&"react_win", &"react_won_ball", &"react_start", &"clap_on", &"hold_breath", &"set_stakes"],
	"Crowd": [&"cheer", &"stir"],
	"BroadcastCamera": [&"add_shake", &"move_in", &"pull_back"],
	"PenaltyView": [&"open", &"close"],
	"Ceremony": [&"show_parade", &"show_half_time", &"show_huddles", &"show_ending", &"fade_out", &"go_on",
			&"show_goal", &"end_goal"],
}
## Longest to wait for a computer that is still loading.
const LOADING_SECONDS := 20.0

var _scene: Node2D
var _line: MatchLine
var _step := 0
## Who has the match stopped, and whether it is because they are still loading.
var _holds: Dictionary[int, bool] = {}
var _is_over := false
## Those who are loading the match to come back to it.
var _returning: Dictionary[int, String] = {}


func _init(scene: Node2D, line: MatchLine) -> void:
	_scene = scene
	_line = line


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	process_physics_priority = 999   # at the end of the step, before the next frames are taken
	for node_name in CUES:
		_scene.get_node(node_name).connect(&"cued", _on_cued.bind(node_name))
	_line.heard.connect(_on_heard)
	_line.fast_heard.connect(_on_frames)
	_line.dropped.connect(_on_dropped)
	_line.returned.connect(func(peer: int, called: String) -> void: _returning[peer] = called)
	var listener := PauseListener.new()
	listener.pressed.connect(func() -> void:
		if not _scene.get_node("%MatchMenu").visible:
			_scene._open_menu())
	add_child(listener)
	for peer in _line.others:
		_holds[peer] = true
	if not _holds.is_empty():
		_stop()
		get_tree().create_timer(LOADING_SECONDS).timeout.connect(_give_up_waiting)


func _physics_process(_delta: float) -> void:
	if get_tree().paused:
		return
	_step += 1
	for slot: PlayerInput in _scene._slots:
		if slot is FrameInput:
			(slot as FrameInput).step = _step
	var speed := maxi(roundi(Engine.time_scale), 1)
	if _step % speed == 0:
		var shot: MatchSnapshot = _scene.snapshot()
		shot.step = _step
		shot.speed = speed
		_line.send_fast_to_all(shot.to_bytes())
		_line.flush()


# ── Stopping and starting ─────────────────────────────────────────────────────

## Somebody opens their menu, or closes it. The match runs while nobody holds it.
func hold(peer: int, on: bool) -> void:
	if on:
		_holds[peer] = false
	else:
		_holds.erase(peer)
	if _holds.is_empty():
		if get_tree().paused:
			_line.send_all({"is": "go"})
			_scene.get_node("HUD").hide_pause()
			_scene.carry_on()
	else:
		_stop()


func _stop() -> void:
	get_tree().paused = true
	var text := _why_stopped()
	_scene.get_node("HUD").show_pause(text)
	var report := CareerStore.pack(_scene._report())
	for peer in _line.others:
		_line.send(peer, {"is": "held", "why": text, "yours": _holds.get(peer, true) == false,
				"score": _scene._score_line(), "team": _team_data_for(peer)}, report)


func _why_stopped() -> String:
	var loading: Array[String] = []
	var in_menu: Array[String] = []
	for peer in _holds:
		if peer != MatchLine.HOST:
			(loading if _holds[peer] else in_menu).append(_line.others.get(peer, "?"))
		else:
			in_menu.append(_host_name())
	if not loading.is_empty():
		return "Waiting for %s" % " and ".join(loading)
	return "Paused by %s" % " and ".join(in_menu)


func _host_name() -> String:
	return _line.my_name if _line.my_name != "" else "the host"


func _give_up_waiting() -> void:
	for peer in _holds.keys():
		if _holds[peer]:
			hold(peer, false)


# ── Telling ───────────────────────────────────────────────────────────────────

func _on_cued(what: StringName, args: Array, node_name: String) -> void:
	# The reason for a stop is sent with it, and is true at once.
	if not get_tree().paused:
		_line.send_all(_cue(node_name, what, args))


func _cue(node_name: String, what: StringName, args: Array) -> Dictionary:
	return {"is": "cue", "step": _step + 1, "of": node_name, "do": what, "with": args}


## Who is in each place now, after a substitution.
func tell_line_up() -> void:
	_line.send_all(_line_up())


func _line_up() -> Dictionary:
	var teams: Array[Array] = []   # by shirt, as nobody has an id outside a career
	var away: Array[Array] = []
	var hurt: Array[Array] = []
	for squad: MatchSquad in _scene._squads:
		teams.append(squad.players.map(squad.shirt_of))
		away.append(squad.away.keys().map(func(p: PlayerData) -> Array: return [squad.shirt_of(p), squad.away[p]]))
		hurt.append(squad.hurt.map(squad.shirt_of))
	return {"is": "line_up", "step": _step + 1, "teams": teams, "away": away, "hurt": hurt}


## The team whose manager is at a computer, or -1.
func _team_of(peer: int) -> int:
	return GameManager.match_config.manager_peers.find(peer)


## Their team as it is now, for them to change, or {}.
func _team_data_for(peer: int) -> Dictionary:
	var team := _team_of(peer)
	if team == -1:
		team = _scene.captains_team_at(peer)
	return (_scene._squads[team] as MatchSquad).to_data() if team != -1 else {}


## `seconds` is how long there is to celebrate before the report.
func tell_full_time(result: Dictionary, seconds: float) -> void:
	_is_over = true
	_line.is_over = true
	_line.send_all({"is": "full_time", "score": _scene._score_line() + MatchEnding.text(result),
			"seconds": seconds},
			CareerStore.pack(result["report"]))


## The host leaves, so the match is over for everybody.
func finish() -> void:
	_line.is_over = true
	if not _is_over:
		_line.send_all({"is": "over"})


# ── Hearing ───────────────────────────────────────────────────────────────────

func _on_heard(peer: int, message: Dictionary, _text: String) -> void:
	if not _line.others.has(peer) or _is_over:
		return
	match message.get("is"):
		"ready":
			if _holds.get(peer, false):
				hold(peer, false)
			if _returning.has(peer):
				_bring_back(peer)
		"hold":
			hold(peer, message.get("on") == true)
		"order":
			_take_order(peer, message)
		"speed":
			if _scene._watched and message.get("speed") in WatchBar.SPEEDS.map(func(n: int) -> float: return n):
				_scene.show_speed(int(message["speed"]))


## A manager at another computer changes their team.
func _take_order(peer: int, message: Dictionary) -> void:
	var numbers: Array[int] = []
	var team := _team_of(peer)
	if team == -1 and message.get("kind") == MatchSquad.HALF_TIME_TALK:
		team = _scene.captains_team_at(peer)   # who may say something, and nothing else
	if team == -1 or not message.get("kind") is String or not message.get("numbers") is Array \
			or message["numbers"].size() > MatchSnapshot.PLAYERS:
		return
	for n: Variant in message["numbers"]:
		if not n is float:
			return
		numbers.append(int(n))
	_scene.give_order(team, message["kind"], numbers)
	_line.send(peer, {"is": "team", "team": _team_data_for(peer)})


func _on_frames(peer: int, data: PackedByteArray) -> void:
	for slot in _seats_of(peer):
		slot.take(InputFrame.read_all(data))


## Somebody who had gone is here again. Tell them what they missed, and give them back what was theirs.
func _bring_back(peer: int) -> void:
	var slots := GameManager.match_config.slots
	for i in slots.size():
		if slots[i].peer == peer:
			_scene.return_seat(i)
	var team := _team_of(peer)
	if team != -1:
		_scene._squads[team].has_assistant = not GameManager.match_config.slots_for_team(team).is_empty()
		_line.send(peer, {"is": "team", "team": _team_data_for(peer)})
	_line.send(peer, _line_up())
	for cue: Array in _scene.get_node("HUD").as_it_is():
		_line.send(peer, _cue("HUD", cue[0], cue[1]))
	_line.send(peer, _cue("CrowdAudio", &"set_stakes", [_scene.get_node("CrowdAudio").stakes]))
	var penalty: PenaltyView = _scene.get_node("PenaltyView")
	if penalty.is_open:
		_line.send(peer, _cue("PenaltyView", &"open", penalty.as_it_is()))
	if not _scene._halftime_pause:
		_line.send(peer, _cue("Ceremony", &"go_on", []))
	if get_tree().paused:
		_stop()
	_scene.get_node("HUD").show_event("%s is back" % _returning[peer], 3.0)
	_returning.erase(peer)


func _on_dropped(peer: int, called: String) -> void:
	_returning.erase(peer)
	for slot in _seats_of(peer):
		_scene.remove_seat(slot)
	if _team_of(peer) != -1:
		_scene._squads[_team_of(peer)].has_assistant = true
	if _is_over:
		return
	hold(peer, false)
	_scene.get_node("HUD").show_event("%s has gone\nThe computer takes over" % called, 4.0)


func _seats_of(peer: int) -> Array[FrameInput]:
	var out: Array[FrameInput] = []
	for slot: PlayerInput in _scene._slots:
		if slot is FrameInput and slot.peer == peer:
			out.append(slot)
	return out
