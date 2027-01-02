class_name CareerSession
extends RefCounted
## CareerSession — who is playing a shared career from which computer, and what the computers say
## to each other. The host has the career and decides everything. A guest has a copy to look at,
## sends what they want to do, and changes the copy only when the host says so.
##
## It changes no career itself: CareerManager listens to the signals and does that.
##
## What is said, by the "is" of the message:
##   guest to host: hello, take, decide, result, read, resync, meet, leave
##   host to guest: lobby, no, career, decided, played, closing, progress, asked, off, start, gone, still_on, back
##
## A match played live (see Meetings) goes over the same connection. Everybody in it has a number:
## 0 for the computer that runs it, then one for each of the others. When a guest runs it, the host
## passes on what they say to each other, with the number of who said it or who it is for. What is
## said is in MatchBroadcast.

# For the host.
signal guests_changed
## A guest wants a manager who is already in the career, or a club nobody runs.
signal seat_wanted(peer: int, seat: int)
signal club_wanted(peer: int, club_id: int, manager_name: String)
## A guest wants to join a Player Career with a new player at a club.
signal player_wanted(peer: int, club_id: int, form: PlayerForm)
signal decision_sent(manager: ManagerData, decision: ManagerDecision)
signal result_sent(manager: ManagerData, home_id: int, away_id: int, result: Dictionary)
signal message_read(manager: ManagerData, message_id: int)
signal career_wanted(peer: int)
signal guest_left(manager: ManagerData)
## A guest proposes a live match, or answers. `how` is what Meetings has them say.
signal meeting_said(manager: ManagerData, how: String)
## A live match that a guest was running is over, with or without a result.
signal match_left(runner: ManagerData)
## A guest has left a match that goes on, and is still connected.
signal match_quit(manager: ManagerData)

# For a guest.
signal lobby_opened(lobby: SessionLobby)
## The host won't have it, and why.
signal refused(why: String)
signal career_arrived(text: String, seat: int, is_new_week: bool)
signal decided(seat: int, decision: ManagerDecision)
signal match_played(seat: int, home_id: int, away_id: int, result: Dictionary)
signal round_closing
signal progress_made(progress: float)
signal asked_to_meet(by: String, how: String)
signal meeting_off(why: String)
## The match this person was in goes on without them, and they can go back to it.
signal match_still_on
## A live match starts, which the line says whether to run or to show.
signal match_started(config: MatchConfig, with: MatchLine)
## The connection is gone, and why.
signal ended(why: String)

## Raise this when a message changes, so that two versions of the game don't misunderstand each other.
const PROTOCOL := 45
const CODE_LENGTH := 6
const _CODE_LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"   # none that look alike
const _LONGEST_LIST := 512

var is_host := false
## What a guest has to type in, so that nobody else on the network can walk in.
var code := ""
## A guest with a club. CareerManager sets it.
var is_playing := false

var _link := CareerLink.new()
var _my_code := ""
var _players: Dictionary[int, ManagerData] = {}   # by peer; null = still choosing
var _is_over := false
var _tables: Array[Table] = []
## For a guest in a live match.
var _line: MatchLine = null


## The computers in one live match, for the host: its peers by their number in the match. This
## computer is peer 0.
class Table:
	var peers: Array[int] = []   # -1 for one that has left
	var line: MatchLine = null   # if this computer is in it
	## Who is at each of them, their names, and the match as it was sent, for somebody who comes back.
	var managers: Array[ManagerData] = []
	var names: Array[String] = []
	var match_text := ""


# ── Host ───────────────────────────────────────────────────────────────────────

func host(port: int = CareerLink.PORT) -> Error:
	is_host = true
	code = make_code()
	_link.peer_left.connect(_on_guest_left)
	_link.received.connect(_on_heard_from_guest)
	_link.fast_received.connect(_on_fast_from_guest)
	return _link.host(Managers.MOST, port)


static func make_code() -> String:
	var out := ""
	for i in CODE_LENGTH:
		out += _CODE_LETTERS[randi() % _CODE_LETTERS.length()]
	return out


## Whether somebody at another computer is playing this manager.
func is_away(manager: ManagerData) -> bool:
	return manager != null and manager in _players.values()


func guest_count() -> int:
	return _players.values().filter(func(m: ManagerData) -> bool: return m != null).size()


func open_lobby(peer: int, lobby: SessionLobby) -> void:
	_link.send(peer, {"is": "lobby", "lobby": lobby.to_data()})


func refuse(peer: int, why: String) -> void:
	_link.send(peer, {"is": "no", "why": why})


## Say no for good, and hang up.
func _send_away(peer: int, why: String) -> void:
	_link.send(peer, {"is": "no", "why": why, "for_good": true})
	_link.drop(peer)


## Those who are in but have no manager yet, who should see what is left to choose from.
func choosing() -> Array[int]:
	var out: Array[int] = []
	for peer in _players:
		if _players[peer] == null:
			out.append(peer)
	return out


## A guest is this manager from now on. Send them the career next.
func give_seat(peer: int, manager: ManagerData) -> void:
	_players[peer] = manager
	guests_changed.emit()


## Another career takes the place of this one, with the same people in the same order. Send it next.
func follow(old: Array[ManagerData], new: Array[ManagerData]) -> void:
	for peer in _players:
		if _players[peer] != null:
			_players[peer] = new[old.find(_players[peer])]


## Send everyone the whole career, as a new week needs, and whenever it changes in a way that
## isn't a decision. Someone whose manager is gone from it is sent away.
func send_career(career: Career, is_new_week: bool, only_to: int = 0) -> void:
	if guest_count() == 0:
		return
	var text := CareerStore.to_text(career)
	for peer: int in _players.keys():
		var manager := _players[peer]
		if manager == null or (only_to != 0 and peer != only_to):
			continue
		var seat := career.managers.find(manager)
		if seat == -1:
			_players.erase(peer)
			_send_away(peer, "The host has taken you out of the career.")
			guests_changed.emit()
		else:
			_link.send(peer, {"is": "career", "seat": seat, "new_week": is_new_week}, text)


func tell_decision(seat: int, d: ManagerDecision) -> void:
	_tell_everyone({"is": "decided", "seat": seat, "kind": d.kind, "numbers": d.numbers,
			"words": d.words, "season": d.season, "week": d.week})


## Tell everyone a result, and who played it. Call it before WeekRules.file_report() takes the report out.
func tell_result(seat: int, home_id: int, away_id: int, result: Dictionary) -> void:
	var message := _result_message("played", home_id, away_id, result)
	message["seat"] = seat
	_tell_everyone(message, CareerStore.pack(result["report"]))


func tell_closing() -> void:
	_tell_everyone({"is": "closing"})


func tell_progress(progress: float) -> void:
	_tell_everyone({"is": "progress", "progress": progress})


func _tell_everyone(message: Dictionary, text: String = "") -> void:
	for peer in _players:
		if _players[peer] != null:
			_link.send(peer, message, text)


func _on_guest_left(peer: int) -> void:
	_leave_table(peer)
	var manager: ManagerData = _players.get(peer)
	_players.erase(peer)
	if manager != null:
		guest_left.emit(manager)
	guests_changed.emit()


func _on_heard_from_guest(peer: int, message: Dictionary, text: String) -> void:
	var what: Variant = message.get("is")
	if not _players.has(peer):   # nothing else counts until they have said the code
		if what is String and what == "hello":
			_welcome(peer, message)
		return
	var manager := _players[peer]
	if manager == null:
		if what is String and what == "take" and _whole(message, "seat") >= 0:
			seat_wanted.emit(peer, _whole(message, "seat"))
		elif what is String and what == "take" and message.get("player") is Dictionary:
			var form := PlayerForm.from_data(message["player"])
			if form != null:
				player_wanted.emit(peer, _whole(message, "club"), form)
		elif what is String and what == "take":
			club_wanted.emit(peer, _whole(message, "club"), str(message.get("name", "")))
		return
	match what:
		"decide":
			var d := _decision_in(message)
			if d != null:
				decision_sent.emit(manager, d)
		"result":
			var result := _result_in(message, text)
			if not result.is_empty():
				result_sent.emit(manager, _whole(message, "home"), _whole(message, "away"), result)
		"read":
			message_read.emit(manager, _whole(message, "id"))
		"resync":
			career_wanted.emit(peer)
		"meet":
			meeting_said.emit(manager, str(message.get("how", "")))
		"leave":
			_leave_table(peer)
			if can_return(manager):
				match_quit.emit(manager)
		_:
			_pass_on(peer, message, text)


func _welcome(peer: int, message: Dictionary) -> void:
	var why := GameVersion.refusal(message, _whole(message, "protocol") == PROTOCOL
			and _whole(message, "version") == CareerStore.VERSION)
	if why == "" and str(message.get("code", "")).to_upper().strip_edges() != code:
		why = "That is not the host's code."
	if why != "":
		_send_away(peer, why)
		return
	_players[peer] = null
	guests_changed.emit()


# ── Guest ──────────────────────────────────────────────────────────────────────

func join(address: String, with_code: String) -> Error:
	_my_code = with_code
	_link.peer_joined.connect(func(_peer: int) -> void:
		_link.send(CareerLink.HOST, GameVersion.introduce({"is": "hello", "protocol": PROTOCOL,
				"version": CareerStore.VERSION, "code": _my_code})))
	_link.received.connect(_on_heard_from_host)
	_link.fast_received.connect(_on_fast_from_host)
	_link.lost.connect(func() -> void:
		_end("Lost the connection to the host.", _link.why_not_connected("Is the host sharing the career")))
	return _link.join(address)


func take_seat(seat: int) -> void:
	_link.send(CareerLink.HOST, {"is": "take", "seat": seat})


func take_club(club_id: int, manager_name: String) -> void:
	_link.send(CareerLink.HOST, {"is": "take", "club": club_id, "name": manager_name})


func take_player(club_id: int, form: PlayerForm) -> void:
	_link.send(CareerLink.HOST, {"is": "take", "club": club_id, "player": form.to_data()})


func send_decision(d: ManagerDecision) -> void:
	_link.send(CareerLink.HOST, {"is": "decide", "kind": d.kind, "numbers": d.numbers, "words": d.words})


func send_result(home_id: int, away_id: int, result: Dictionary) -> void:
	_link.send(CareerLink.HOST, _result_message("result", home_id, away_id, result),
			CareerStore.pack(result["report"]))


func send_read(message_id: int) -> void:
	_link.send(CareerLink.HOST, {"is": "read", "id": message_id})


## This copy no longer matches the host's.
func ask_for_career() -> void:
	_link.send(CareerLink.HOST, {"is": "resync"})


func _on_heard_from_host(_peer: int, message: Dictionary, text: String) -> void:
	match message.get("is"):
		"lobby":
			if message.get("lobby") is Dictionary:
				lobby_opened.emit(SessionLobby.from_data(message["lobby"]))
		"no":
			if message.get("for_good") == true:
				_end(str(message.get("why", "")), "")
			else:
				refused.emit(str(message.get("why", "")))
		"career":
			career_arrived.emit(text, _whole(message, "seat"), message.get("new_week") == true)
		"decided":
			var d := _decision_in(message)
			if d != null:
				decided.emit(_whole(message, "seat"), d)
		"played":
			var result := _result_in(message, text)
			if not result.is_empty():
				match_played.emit(_whole(message, "seat"), _whole(message, "home"), _whole(message, "away"), result)
		"closing":
			round_closing.emit()
		"progress":
			progress_made.emit(float(str(message.get("progress", 0.0))))
		"asked":
			asked_to_meet.emit(str(message.get("by", "")), str(message.get("how", "")))
		"off":
			meeting_off.emit(str(message.get("why", "")))
		"still_on":
			match_still_on.emit()
		"start":
			_join_match(message, text)
		"gone":
			if _line != null:
				_line.drop(_whole(message, "from"))
		"back":
			if _line != null and _line.is_host():
				_line.bring_back(_whole(message, "from"), str(message.get("name", "")))
		_:
			if _line != null:
				_line.heard.emit(maxi(_whole(message, "from"), MatchLine.HOST), message, text)


## `why_not` is for when there never was a connection.
func _end(why: String, why_not: String) -> void:
	if not _is_over:
		_is_over = true
		ended.emit(why if _link.was_connected() else why_not)


func say_to_meet(how: String) -> void:
	_link.send(CareerLink.HOST, {"is": "meet", "how": how})


## A guest is out of the live match they were in, whether they ran it or not.
func leave_match() -> void:
	_line = null
	_link.send(CareerLink.HOST, {"is": "leave"})


func _join_match(message: Dictionary, text: String) -> void:
	var config := CareerStore.unpack(text) as MatchConfig
	var names: Variant = message.get("names")
	var me := _whole(message, "me")
	if config == null or not names is Array or me < 0 or me >= names.size():
		return
	var line: MatchLine
	if me == MatchLine.HOST:   # what is said to one of the others goes by way of the host
		line = MatchLine.new(func(number: int, what: Dictionary, long: String) -> void:
				var addressed := what.duplicate()
				addressed["to"] = number
				_link.send(CareerLink.HOST, addressed, long),
			func(number: int, data: PackedByteArray) -> void:
				_link.send_fast(CareerLink.HOST, _numbered(data, number)),
			_link.flush)
		for i in range(1, names.size()):
			line.others[i] = str(names[i])
	else:
		line = MatchLine.new(func(_number: int, what: Dictionary, long: String) -> void:
				_link.send(CareerLink.HOST, what, long),
			func(_number: int, data: PackedByteArray) -> void: _link.send_fast(CareerLink.HOST, data),
			_link.flush)
	line.me = me
	line.my_name = str(names[me])
	_line = line
	match_started.emit(config, line)


func _on_fast_from_host(_peer: int, data: PackedByteArray) -> void:
	if _line == null:
		return
	if _line.is_host():
		if not data.is_empty():
			_line.fast_heard.emit(data[-1], data.slice(0, -1))
	else:
		_line.fast_heard.emit(MatchLine.HOST, data)


# ── Live matches, for the host ─────────────────────────────────────────────────

func ask_to_meet(manager: ManagerData, by: String, how: String) -> void:
	_link.send(peer_of(manager), {"is": "asked", "by": by, "how": how})


func tell_off(manager: ManagerData, why: String) -> void:
	_link.send(peer_of(manager), {"is": "off", "why": why})


## The computer a manager is at: 0 for this one, and otherwise a peer.
func peer_of(manager: ManagerData) -> int:
	var peer: Variant = _players.find_key(manager)
	return peer if peer != null else 0


## Start a live match between the computers of `peers`, the first of which runs it. The seats in
## `config` have places in `peers` as their numbers. Returns the line for this computer if it is one of
## them, else null.
func start_match(config: MatchConfig, peers: Array[int], names: Array[String]) -> MatchLine:
	var table := Table.new()
	table.peers = peers.duplicate()
	table.names = names.duplicate()
	for peer in peers:
		table.managers.append(_players.get(peer))
	_tables = _tables.filter(func(t: Table) -> bool:   # what they were in before is over
		return not t.peers.any(func(p: int) -> bool: return p in peers))
	for number in peers.size():
		if peers[number] != 0:
			continue
		table.line = MatchLine.new(func(to: int, what: Dictionary, long: String) -> void:
				_link.send(table.peers[to], what, long),
			func(to: int, data: PackedByteArray) -> void: _link.send_fast(table.peers[to], data),
			_link.flush)
		table.line.me = number
		table.line.my_name = names[number]
	if peers[0] == 0:
		for number in range(1, peers.size()):
			table.line.others[number] = names[number]
	_tables.append(table)
	return table.line


## Send everybody else in a match that start_match() made to it.
func tell_start(config: MatchConfig, peers: Array[int], names: Array[String]) -> void:
	var text := CareerStore.pack(config)
	for t in _tables:
		if t.peers == peers:
			t.match_text = text
	for number in peers.size():
		if peers[number] != 0:
			_link.send(peers[number], {"is": "start", "me": number, "names": names}, text)


## Whether a guest was in a match that goes on without them.
func can_return(manager: ManagerData) -> bool:
	return _table_left_by(manager) != null


func tell_still_on(manager: ManagerData) -> void:
	_link.send(peer_of(manager), {"is": "still_on"})


## Put a guest back in the match they had left. Returns false if there is none.
func bring_back(manager: ManagerData) -> bool:
	var table := _table_left_by(manager)
	var peer := peer_of(manager)
	if table == null or peer == 0:
		return false
	var number := table.managers.find(manager)
	table.peers[number] = peer
	_link.send(peer, {"is": "start", "me": number, "names": table.names}, table.match_text)
	if table.peers[0] == 0:
		table.line.bring_back(number, table.names[number])
	else:
		_link.send(table.peers[0], {"is": "back", "from": number, "name": table.names[number]})
	return true


func _table_left_by(manager: ManagerData) -> Table:
	for t in _tables:
		var number := t.managers.find(manager) if manager != null else -1
		if number > 0 and t.peers[number] == -1 and t.match_text != "":
			return t
	return null


## The match this computer was in is over, or was left.
func close_match(line: MatchLine) -> void:
	_tables = _tables.filter(func(t: Table) -> bool: return t.line != line)


func _table_of(peer: int) -> Table:
	for t in _tables:
		if peer in t.peers:
			return t
	return null


## Something said in a match goes to the scene here, or to the other computers in it.
func _pass_on(peer: int, message: Dictionary, text: String) -> void:
	var table := _table_of(peer)
	if table == null:
		return
	var number := table.peers.find(peer)
	if table.peers[0] == 0:
		table.line.heard.emit(number, message, text)
	elif number != 0:
		message["from"] = number
		_link.send(table.peers[0], message, text)
	else:
		var to := _whole(message, "to")
		message.erase("to")
		if to > 0 and to < table.peers.size() and table.peers[to] > 0:
			_link.send(table.peers[to], message, text)
		if message.get("is") == "over":
			_close_table(table)


func _on_fast_from_guest(peer: int, data: PackedByteArray) -> void:
	var table := _table_of(peer)
	if table == null or data.is_empty():
		return
	var number := table.peers.find(peer)
	if table.peers[0] == 0:
		table.line.fast_heard.emit(number, data)
		return
	if number != 0:
		_link.send_fast(table.peers[0], _numbered(data, number))
	elif data[-1] > 0 and data[-1] < table.peers.size() and table.peers[data[-1]] > 0:
		_link.send_fast(table.peers[data[-1]], data.slice(0, -1))
	_link.flush()


## Somebody has left a match, or their computer has gone.
func _leave_table(peer: int) -> void:
	var table := _table_of(peer)
	if table == null:
		return
	var number := table.peers.find(peer)
	if number == 0:
		for other in table.peers.slice(1):
			if other > 0:
				_link.send(other, {"is": "over"})
		_close_table(table)
		return
	table.peers[number] = -1
	if table.peers[0] == 0:
		table.line.drop(number)
	else:
		_link.send(table.peers[0], {"is": "gone", "from": number})


func _close_table(table: Table) -> void:
	_tables.erase(table)
	match_left.emit(_players.get(table.peers[0]))


static func _numbered(data: PackedByteArray, number: int) -> PackedByteArray:
	var out := data.duplicate()
	out.append(number)
	return out


# ── Both ───────────────────────────────────────────────────────────────────────

func poll() -> void:
	_link.poll()


func close() -> void:
	_is_over = true
	_link.close()


static func _result_message(what: String, home_id: int, away_id: int, result: Dictionary) -> Dictionary:
	var home: Dictionary = result["home_score"]
	var away: Dictionary = result["away_score"]
	return {"is": what, "home": home_id, "away": away_id,
			"score": [home["goals"], home["points"], away["goals"], away["points"]],
			"extra_time": result.get("extra_time", false), "penalties": result.get("penalties", [])}


## The result in a message, in the shape MatchEngine gives, or nothing if it makes no sense.
static func _result_in(message: Dictionary, text: String) -> Dictionary:
	var score: Variant = message.get("score")
	var report := CareerStore.unpack(text) as MatchReport
	if report == null or not score is Array or score.size() != 4:
		return {}
	var sums: Array[int] = []
	for n: Variant in score:
		if not (n is float or n is int) or n < 0 or n > 200:
			return {}
		sums.append(int(n))
	var penalties: Array[int] = []
	var kicks: Variant = message.get("penalties")
	if kicks is Array and kicks.size() == 2:
		for n: Variant in kicks:
			if not (n is float or n is int) or n < 0 or n > 200:
				return {}
			penalties.append(int(n))
		if penalties[0] == penalties[1]:
			return {}
	var last := MatchEnding.LAST_PERIOD if message.get("extra_time") is bool and message["extra_time"] \
			else MatchEnding.FULL_TIME
	return MatchEnding.note({"home_score": {"goals": sums[0], "points": sums[1]},
			"away_score": {"goals": sums[2], "points": sums[3]}, "report": report}, last, penalties)


## The decision in a message, without a club, or null if it makes no sense.
static func _decision_in(message: Dictionary) -> ManagerDecision:
	var numbers: Variant = message.get("numbers")
	var words: Variant = message.get("words")
	if not message.get("kind") is String or not numbers is Array or not words is Array \
			or numbers.size() > _LONGEST_LIST or words.size() > _LONGEST_LIST:
		return null
	var d := ManagerDecision.new()
	d.kind = message["kind"]
	for n: Variant in numbers:
		if not (n is float or n is int):
			return null
		d.numbers.append(int(n))
	for w: Variant in words:
		d.words.append(str(w).left(200))
	d.season = _whole(message, "season")
	d.week = _whole(message, "week")
	return d


## A whole number in a message, or -1.
static func _whole(message: Dictionary, key: String) -> int:
	var value: Variant = message.get(key)
	return int(value) if value is float or value is int else -1
