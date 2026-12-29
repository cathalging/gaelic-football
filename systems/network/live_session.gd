class_name LiveSession
extends Node
## LiveSession — a match played live from several computers, outside any career: who is there, which
## team each is on, and starting the match. It lasts from the lobby through as many matches as they
## like, so GameManager holds it. The host decides everything.
##
## What is said, by the "is" of the message, besides what MatchLine passes on during a match:
##   guest to host: hello, team
##   host to guest: no, lobby, start

## Somebody came, went or changed team, or a guest is in.
signal changed
## The connection is gone, or never was, and why.
signal ended(why: String)
## For a guest: the host has started a match.
signal match_started(config: MatchConfig, with: MatchLine)

## Raise this when a message, MatchSnapshot or InputFrame changes.
const PROTOCOL := 18
const NAME_LENGTH := 16


## Somebody at one of the computers.
class Person:
	var peer := MatchLine.HOST
	var called := ""
	var team := 0


## What friends type in to join, for the host.
var code := ""
var people: Array[Person] = []
## This computer's place in `people`, or -1 before the host has let us in.
var me := -1

var _link := CareerLink.new()
var _is_host := false
var _my_name := ""
var _my_code := ""
## What the match being played is sent over, or null before the first.
var line: MatchLine = null
## For the host: the match being played, and who has left it.
var _config: MatchConfig = null
var _gone: Array[Person] = []
var _is_over := false


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS   # the others don't stop when a match here is paused
	process_physics_priority = -1000     # what they press is wanted before the step it is for


func _process(_delta: float) -> void:
	_link.poll()


func _physics_process(_delta: float) -> void:
	_link.poll()


func _exit_tree() -> void:
	_is_over = true
	_link.close()


func is_host() -> bool:
	return _is_host


## Leave, and tell whoever is there.
func close() -> void:
	queue_free()


# ── Host ──────────────────────────────────────────────────────────────────────

func host(my_name: String, port: int = CareerLink.PORT) -> Error:
	_is_host = true
	code = CareerSession.make_code()
	me = 0
	people = [_person(MatchLine.HOST, my_name, 0)]
	_link.received.connect(_on_heard_from_guest)
	_link.fast_received.connect(_on_fast)
	_link.peer_left.connect(_on_guest_left)
	return _link.host(MatchConfig.MAX_SEATS - 1, port)


## A match with everybody who is here, and a line for it. Choose the clubs, then tell_start().
func make_match() -> MatchConfig:
	var config := MatchConfig.new()
	config.mode = MatchConfig.Mode.MULTI
	config.match_seed = randi()
	for p in people:
		var seat := MatchPlayerSlot.new()
		seat.peer = p.peer
		seat.person = p.called
		seat.team = p.team
		seat.is_keyboard = true
		seat.any_device = true
		config.slots.append(seat)
	line = _make_line(MatchLine.HOST)
	line.my_name = people[me].called
	for p in people:
		if p.peer != MatchLine.HOST:
			line.others[p.peer] = p.called
	return config


func tell_start(config: MatchConfig) -> void:
	_config = config
	_gone.clear()
	var text := CareerStore.pack(config)
	for i in people.size():
		if people[i].peer != MatchLine.HOST:
			_link.send(people[i].peer, {"is": "start", "seat": i}, text)


## Whoever left the match that is on has joined again, going by their name: put them back in their seat.
## Returns false if nobody of that name did.
func _bring_back(peer: int, called: String) -> bool:
	if line == null or line.is_over or _config == null:
		return false
	for old in _gone:
		if old.called.to_lower() == called.to_lower():
			_gone.erase(old)
			for i in _config.slots.size():
				if _config.slots[i].peer == old.peer:
					_config.slots[i].peer = peer
					people.append(_person(peer, old.called, old.team))
					_tell_lobby()
					_link.send(peer, {"is": "start", "seat": i}, CareerStore.pack(_config))
					line.bring_back(peer, old.called)
					return true
	return false


func _on_heard_from_guest(peer: int, message: Dictionary, text: String) -> void:
	var person := _find(peer)
	match message.get("is"):
		"hello":
			if person == null:
				_welcome(peer, message)
		"team":
			if person != null:
				set_team(people.find(person), 1 if message.get("team") == 1.0 else 0)
		_:
			if person != null and line != null:
				line.heard.emit(peer, message, text)


func _welcome(peer: int, message: Dictionary) -> void:
	var why := GameVersion.refusal(message, message.get("protocol") == float(PROTOCOL)
			and message.get("version") == float(CareerStore.VERSION))
	if why == "" and str(message.get("code", "")).to_upper().strip_edges() != code:
		why = "That is not the host's code."
	elif why == "" and people.size() >= MatchConfig.MAX_SEATS:
		why = "The match is full."
	if why != "":
		_link.send(peer, {"is": "no", "why": why})
		_link.drop(peer)
		return
	if _bring_back(peer, _person(peer, str(message.get("name", "")), 0).called):
		return
	var away := people.filter(func(p: Person) -> bool: return p.team == 1).size()
	people.append(_person(peer, str(message.get("name", "")), 1 if away * 2 < people.size() else 0))
	_tell_lobby()


## Move somebody to a team. A guest can only move themselves, and asks the host.
func set_team(index: int, team: int) -> void:
	if not _is_host:
		if index == me:
			_link.send(CareerLink.HOST, {"is": "team", "team": team})
	elif index >= 0 and index < people.size() and people[index].team != team:
		people[index].team = team
		_tell_lobby()


func _tell_lobby() -> void:
	var list := people.map(func(p: Person) -> Dictionary: return {"name": p.called, "team": p.team})
	for i in people.size():
		if people[i].peer != MatchLine.HOST:
			_link.send(people[i].peer, {"is": "lobby", "people": list, "you": i})
	changed.emit()


func _on_guest_left(peer: int) -> void:
	var person := _find(peer)
	if person == null:
		return
	people.erase(person)
	_gone.append(person)
	if line != null:
		line.drop(peer)
	_tell_lobby()


func _find(peer: int) -> Person:
	for p in people:
		if p.peer == peer:
			return p
	return null


# ── Guest ─────────────────────────────────────────────────────────────────────

func join(address: String, with_code: String, my_name: String) -> Error:
	_my_name = my_name
	_my_code = with_code
	_link.peer_joined.connect(func(_peer: int) -> void:
		_link.send(CareerLink.HOST, GameVersion.introduce({"is": "hello", "protocol": PROTOCOL,
				"version": CareerStore.VERSION, "code": _my_code, "name": _my_name})))
	_link.received.connect(_on_heard_from_host)
	_link.fast_received.connect(_on_fast)
	_link.lost.connect(func() -> void:
		_end("Lost the connection to the host." if _link.was_connected()
				else _link.why_not_connected("Is the host waiting")))
	return _link.join(address)


func _on_heard_from_host(_peer: int, message: Dictionary, text: String) -> void:
	match message.get("is"):
		"no":
			_end(str(message.get("why", "")))
		"lobby":
			_read_lobby(message)
		"start":
			var config := CareerStore.unpack(text) as MatchConfig
			var seat: Variant = message.get("seat")
			if config != null and seat is float and int(seat) in range(config.slots.size()):
				line = _make_line(config.slots[int(seat)].peer)
				match_started.emit(config, line)
		_:
			if line != null:
				line.heard.emit(MatchLine.HOST, message, text)


func _read_lobby(message: Dictionary) -> void:
	var list: Variant = message.get("people")
	var place: Variant = message.get("you")
	if not list is Array or not place is float or place < 0 or place >= list.size():
		return
	people.clear()
	for entry: Variant in list:
		if entry is Dictionary:
			people.append(_person(-1, str(entry.get("name", "")), 1 if entry.get("team") == 1.0 else 0))
	me = int(place)
	changed.emit()


func _end(why: String) -> void:
	if _is_over:
		return
	_is_over = true
	ended.emit(why)
	if line != null:
		line.lost.emit(why)


# ── Both ──────────────────────────────────────────────────────────────────────

func _on_fast(peer: int, data: PackedByteArray) -> void:
	if line != null and (not _is_host or _find(peer) != null):
		line.fast_heard.emit(peer if _is_host else MatchLine.HOST, data)


func _make_line(this_computer: int) -> MatchLine:
	var out := MatchLine.new(func(peer: int, message: Dictionary, text: String) -> void:
			_link.send(_link_peer(peer), message, text),
		func(peer: int, data: PackedByteArray) -> void: _link.send_fast(_link_peer(peer), data),
		_link.flush)
	out.me = this_computer
	return out


static func _link_peer(peer: int) -> int:
	return CareerLink.HOST if peer == MatchLine.HOST else peer


static func _person(peer: int, called: String, team: int) -> Person:
	var out := Person.new()
	out.peer = peer
	out.called = called.strip_edges().left(NAME_LENGTH)
	if out.called == "":
		out.called = "Host" if peer == MatchLine.HOST else "Friend"
	out.team = team
	return out
