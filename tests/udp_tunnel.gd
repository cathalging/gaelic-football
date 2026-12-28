extends RefCounted
## Stands in for a tunnel service such as playit.gg: whatever comes to `port` goes on to the game's
## own port, and the answers go back. It works on a thread, so that it adds no delay worth counting.

var port := 0
## Bytes in the biggest packet so far. A real tunnel wraps each one, so they need some room under 1500.
var biggest := 0

var _outside := UDPServer.new()
var _to := 0
var _thread := Thread.new()
var _is_open := true


func open(game_port: int) -> void:
	_to = game_port
	_outside.listen(0, "127.0.0.1")
	port = _outside.get_local_port()
	_thread.start(_carry)


func close() -> void:
	_is_open = false
	_thread.wait_to_finish()


func _carry() -> void:
	var pairs: Array[Array] = []   # each friend's side, and the side towards the game
	while _is_open:
		_outside.poll()
		while _outside.is_connection_available():
			var inside := PacketPeerUDP.new()
			inside.bind(0, "127.0.0.1", 1 << 20)   # room for a whole career at once
			inside.connect_to_host("127.0.0.1", _to)
			pairs.append([_outside.take_connection(), inside])
		for pair in pairs:
			_pass_on(pair[0], pair[1])
			_pass_on(pair[1], pair[0])
		OS.delay_usec(300)
	_outside.stop()


func _pass_on(from: PacketPeerUDP, to: PacketPeerUDP) -> void:
	while from.get_available_packet_count() > 0:
		var packet := from.get_packet()
		biggest = maxi(biggest, packet.size())
		to.put_packet(packet)
