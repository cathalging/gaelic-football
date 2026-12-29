class_name MatchLine
extends RefCounted
## MatchLine — what the computers playing one live match say to each other, whoever carries it:
## LiveSession for a match on its own, CareerSession for one in a shared career. The session that
## makes one fills in how to send, and emits the signals for what it hears.
##
## The host's computer runs the match (MatchBroadcast). The others show it (GuestMatch).

signal heard(peer: int, message: Dictionary, text: String)
## Only worth having now; see CareerLink.send_fast().
signal fast_heard(peer: int, data: PackedByteArray)
## Somebody's computer, and their name, has gone from the match.
signal dropped(peer: int, called: String)
## They are on their way back to it, and will say when they are ready.
signal returned(peer: int, called: String)
## The host has gone, and why.
signal lost(why: String)

## The computer that runs the match, in MatchPlayerSlot.peer and everywhere else here.
const HOST := 0

## Which one this computer is, as in MatchPlayerSlot.peer.
var me := HOST
## The name of the person here, where it is known.
var my_name := ""
## The names of the people at the other computers, by peer. Only the host has it.
var others: Dictionary[int, String] = {}
## The match has a result, or was given up. Only the host knows.
var is_over := false

var _send: Callable
var _send_fast: Callable
var _flush: Callable


func _init(send_with: Callable, send_fast_with: Callable, flush_with: Callable) -> void:
	_send = send_with
	_send_fast = send_fast_with
	_flush = flush_with


func is_host() -> bool:
	return me == HOST


## Send a message to one computer; to the host, for a guest. `text` can be long.
func send(peer: int, message: Dictionary, text: String = "") -> void:
	_send.call(peer, message, text)


func send_all(message: Dictionary, text: String = "") -> void:
	for peer in others:
		send(peer, message, text)


func send_fast(peer: int, data: PackedByteArray) -> void:
	_send_fast.call(peer, data)


func send_fast_to_all(data: PackedByteArray) -> void:
	for peer in others:
		send_fast(peer, data)


## Get what was sent on its way at once.
func flush() -> void:
	_flush.call()


## For the session: a guest has gone.
func drop(peer: int) -> void:
	if others.has(peer):
		var called := others[peer]
		others.erase(peer)
		dropped.emit(peer, called)


## For the session: a guest who had gone is back.
func bring_back(peer: int, called: String) -> void:
	others[peer] = called
	returned.emit(peer, called)
