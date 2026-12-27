class_name CareerSession
extends RefCounted
## CareerSession — who is playing a shared career from which computer, and what the computers say
## to each other. The host has the career and decides everything. A guest has a copy to look at,
## sends what they want to do, and changes the copy only when the host says so.
##
## It changes no career itself: CareerManager listens to the signals and does that.
##
## What is said, by the "is" of the message:
##   guest to host: hello, take, decide, result, read, resync
##   host to guest: lobby, no, career, decided, played, closing, progress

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

# For a guest.
signal lobby_opened(lobby: SessionLobby)
## The host won't have it, and why.
signal refused(why: String)
signal career_arrived(text: String, seat: int, is_new_week: bool)
signal decided(seat: int, decision: ManagerDecision)
signal match_played(seat: int, home_id: int, away_id: int, result: Dictionary)
signal round_closing
signal progress_made(progress: float)
## The connection is gone, and why.
signal ended(why: String)

## Raise this when a message changes, so that two versions of the game don't misunderstand each other.
const PROTOCOL := 3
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


# ── Host ───────────────────────────────────────────────────────────────────────

func host(port: int = CareerLink.PORT) -> Error:
	is_host = true
	code = make_code()
	_link.peer_left.connect(_on_guest_left)
	_link.received.connect(_on_heard_from_guest)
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


func _welcome(peer: int, message: Dictionary) -> void:
	var why := ""
	if _whole(message, "protocol") != PROTOCOL or _whole(message, "version") != CareerStore.VERSION:
		why = "You and the host have different versions of the game."
	elif str(message.get("code", "")).to_upper().strip_edges() != code:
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
		_link.send(CareerLink.HOST, {"is": "hello", "protocol": PROTOCOL,
				"version": CareerStore.VERSION, "code": _my_code}))
	_link.received.connect(_on_heard_from_host)
	_link.lost.connect(_end.bind("Lost the connection to the host.",
			"Nobody answered at that address. Is the host sharing the career, and is the address right?"))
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


## `why_not` is for when there never was a connection.
func _end(why: String, why_not: String) -> void:
	if not _is_over:
		_is_over = true
		ended.emit(why if _link.was_connected() else why_not)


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
