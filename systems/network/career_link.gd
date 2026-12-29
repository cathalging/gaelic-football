class_name CareerLink
extends RefCounted
## CareerLink — carries messages between the computers sharing a career, straight from one to the
## other with Godot's ENet. It knows nothing about careers: CareerSession says what is sent.
##
## A message is a Dictionary of plain data, with any long text kept apart. Nothing received is
## trusted: a packet that isn't a sensible message is dropped, and objects are never decoded.
## Call poll() every frame.

signal peer_joined(peer: int)
signal peer_left(peer: int)
signal received(peer: int, message: Dictionary, text: String)
## Bytes sent with send_fast(), in order but with some missing. They can be anything at all.
signal fast_received(peer: int, data: PackedByteArray)
## A guest's connection failed or was cut.
signal lost

const PORT := 24642
const HOST := 1   ## the host's peer number, for a guest
const FAST_LIMIT := 1200   ## bytes that go in one piece over any network
const _CONNECT_SECONDS := 10.0
## How long a silent computer is waited for, at least and at most. Windows stops a game while its
## window is dragged, and that alone shouldn't cut anybody off.
const _PATIENCE: Array[int] = [20_000, 40_000]   # ms
## Most bytes a message can unpack to. A guest has little to say; the host sends whole careers.
const _MOST_FROM_GUEST := 4 << 20
const _MOST_FROM_HOST := 64 << 20

var _peer := ENetMultiplayerPeer.new()
var _is_host := false
var _is_connected := false
var _there: Dictionary[int, bool] = {}   # the guests, for the host
var _give_up_at := 0
var _lookup := IP.RESOLVER_INVALID_ID   # a name being looked up, for a guest
var _port := PORT
var _is_name_unknown := false


## Wait for others to join. Returns an Error, for instance if the port is in use.
func host(most_guests: int, port: int = PORT) -> Error:
	_is_host = true
	var err := _peer.create_server(port, most_guests)
	if err == OK:
		_peer.peer_connected.connect(func(peer: int) -> void:
			_there[peer] = true
			_be_patient_with(peer)
			peer_joined.emit(peer))
		_peer.peer_disconnected.connect(func(peer: int) -> void:
			_there.erase(peer)
			peer_left.emit(peer))
	return err


## Join a host. `address` is an IP address or name, with ":port" after it if it isn't the usual.
func join(address: String) -> Error:
	var parts := split_address(address)
	if parts.is_empty():
		return ERR_INVALID_PARAMETER
	address = parts[0]
	_port = parts[1]
	_give_up_at = Time.get_ticks_msec() + int(_CONNECT_SECONDS * 1000.0)
	if address.is_valid_ip_address():
		return _peer.create_client(address, _port)
	# ENet would hold up the whole game while it looked a name up. The host only listens where IPv4
	# is sure to reach, and a tunnel's name can have an IPv6 address as well.
	_lookup = IP.resolve_hostname_queue_item(address, IP.TYPE_IPV4)
	return OK if _lookup != IP.RESOLVER_INVALID_ID else ERR_CANT_RESOLVE


## The name or IP address, and the port, in what somebody typed or pasted. Empty if it is neither.
static func split_address(typed: String) -> Array:
	var address := typed.strip_edges()
	if "://" in address:
		address = address.get_slice("://", 1)
	address = address.trim_suffix("/")
	var port := PORT
	if address.count(":") == 1:
		var number := address.get_slice(":", 1).strip_edges()
		if not number.is_valid_int():
			return []
		port = number.to_int()
		address = address.get_slice(":", 0).strip_edges()
	if address == "" or " " in address or "/" in address or port < 1 or port > 65535:
		return []
	if ":" in address and not address.is_valid_ip_address():
		return []
	return [address, port]


## Go on to connect once the name has been looked up.
func _follow_lookup() -> void:
	var status := IP.get_resolve_item_status(_lookup)
	if status == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() <= _give_up_at:
		return
	var found := IP.get_resolve_item_address(_lookup) if status == IP.RESOLVER_STATUS_DONE else ""
	_forget_lookup()
	if found != "":
		_give_up_at = Time.get_ticks_msec() + int(_CONNECT_SECONDS * 1000.0)
	else:
		_is_name_unknown = true
	if found == "" or _peer.create_client(found, _port) != OK:
		lost.emit()


func _forget_lookup() -> void:
	if _lookup != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_lookup)
		_lookup = IP.RESOLVER_INVALID_ID


## Why a guest never got through. `asking` is what else to check about the host, as a question.
func why_not_connected(asking: String) -> String:
	if _is_name_unknown:
		return "No computer has that name. Check the address for typing mistakes, and that you are online."
	return "Nobody answered at that address. %s, and is the address right?" % asking


## Whether a guest ever got through to the host.
func was_connected() -> bool:
	return _is_connected


func poll() -> void:
	if _lookup != IP.RESOLVER_INVALID_ID:
		_follow_lookup()
	if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_peer.poll()
	var status := _peer.get_connection_status()
	if not _is_host:
		if status == MultiplayerPeer.CONNECTION_CONNECTED and not _is_connected:
			_is_connected = true
			_be_patient_with(HOST)
			peer_joined.emit(HOST)
	while _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
			and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var is_fast := _peer.get_packet_mode() != MultiplayerPeer.TRANSFER_MODE_RELIABLE
		var packet := _peer.get_packet()
		if is_fast:
			fast_received.emit(from, packet)
		else:
			_unpack(from, packet)
	if not _is_host:
		status = _peer.get_connection_status()
		if status == MultiplayerPeer.CONNECTION_DISCONNECTED \
				or (not _is_connected and Time.get_ticks_msec() > _give_up_at):
			_peer.close()
			lost.emit()


func _be_patient_with(peer: int) -> void:
	_peer.get_peer(peer).set_timeout(0, _PATIENCE[0], _PATIENCE[1])


## Send a message to one peer.
func send(peer: int, message: Dictionary, text: String = "") -> void:
	if not _can_send_to(peer):
		return
	var plain := ("%s\n%s" % [JSON.stringify(message), text]).to_utf8_buffer()
	var packet := PackedByteArray()
	packet.resize(4)
	packet.encode_u32(0, plain.size())
	packet.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	_peer.set_target_peer(peer)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(packet)


## Send bytes that are only worth having now, such as where everybody is in a match. What is lost
## on the way isn't sent again. Keep them under FAST_LIMIT.
func send_fast(peer: int, data: PackedByteArray) -> void:
	if not _can_send_to(peer):
		return
	_peer.set_target_peer(peer)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(data)


func _can_send_to(peer: int) -> bool:
	return _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
			and (not _is_host or _there.has(peer))


## Send what is waiting to go now, and not at the next poll().
func flush() -> void:
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED and _peer.host != null:
		_peer.host.flush()


## Send a guest away once what was sent to them has arrived.
func drop(peer: int) -> void:
	var there := _peer.get_peer(peer) if _peer.host != null else null
	if there != null:
		there.peer_disconnect_later()


func close() -> void:
	_forget_lookup()
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		if _peer.host != null:
			_peer.host.flush()
		_peer.close()


func _unpack(from: int, packet: PackedByteArray) -> void:
	if packet.size() < 5:
		return
	var size := packet.decode_u32(0)
	if size < 2 or size > (_MOST_FROM_GUEST if _is_host else _MOST_FROM_HOST):
		return
	var plain := packet.slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD).get_string_from_utf8()
	var line := plain.find("\n")
	var json := JSON.new()
	if line > 0 and json.parse(plain.left(line)) == OK and json.data is Dictionary:
		received.emit(from, json.data, plain.substr(line + 1))


## This computer's addresses that others on the same network could reach, likeliest first.
static func own_addresses() -> Array[String]:
	var out: Array[String] = []
	for prefix: String in ["192.168.", "10.", "100.", "172."]:   # 100. is a private network such as Tailscale
		for address in IP.get_local_addresses():
			if address.begins_with(prefix) and address.count(".") == 3:
				out.append(address)
	return out
