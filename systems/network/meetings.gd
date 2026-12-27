class_name Meetings
extends RefCounted
## Meetings — people at different computers who are in the same match of a shared career, agreeing
## whether to play it live. Only the host has one. One of them proposes it, the others are asked, and
## it starts when all have said how they will take part.
##
## It knows nothing about the network or the screens: CareerManager passes on what it says.

## `whom` is asked by `by`, who has chosen `how` for themselves.
signal asked(whom: ManagerData, by: ManagerData, how: String)
## `whom` was waiting for a match that won't happen, and why.
signal called_off(whom: ManagerData, why: String)
signal agreed(meeting: Meeting)

## What somebody can say: they play, they manage from the sideline, or they would rather not.
const PLAY := "play"
const WATCH := "watch"
const NO := "no"

const WAIT_FOR_THEM := "That match is still being played."


## One match, from the moment somebody proposes it until it is over.
class Meeting:
	var fixture: FixtureData = null
	var by: ManagerData = null
	## What each has said, or "" for those who haven't answered.
	var hows: Dictionary[ManagerData, String] = {}
	var is_on := false


var _all: Array[Meeting] = []


## The meeting somebody is in, or null.
func of(person: ManagerData) -> Meeting:
	for m in _all:
		if m.hows.has(person):
			return m
	return null


## Whether a match is being played live, which the week has to wait for.
func is_any_on() -> bool:
	return _all.any(func(m: Meeting) -> bool: return m.is_on)


## Propose the match to everybody else in it.
func propose(by: ManagerData, how: String, fixture: FixtureData, others: Array[ManagerData]) -> void:
	if of(by) != null or how not in [PLAY, WATCH]:
		return
	var m := Meeting.new()
	m.fixture = fixture
	m.by = by
	m.hows[by] = how
	for other in others:
		m.hows[other] = ""
	_all.append(m)
	for other in others:
		asked.emit(other, by, how)


## What somebody who was asked says, or somebody who proposed one and thinks better of it.
func answer(person: ManagerData, how: String) -> void:
	var m := of(person)
	if m == null or m.is_on:
		return
	if how == NO:
		call_off(m, "%s would rather not play it live." % person.manager_name, person)
	elif how in [PLAY, WATCH]:
		m.hows[person] = how
		if not m.hows.values().has(""):
			m.is_on = true
			agreed.emit(m)


## Somebody's computer has gone. A match that has started is for the others to finish.
func lose(person: ManagerData) -> void:
	var m := of(person)
	if m != null and not m.is_on:
		call_off(m, "%s has gone." % person.manager_name, person)


func call_off(m: Meeting, why: String, but: ManagerData = null) -> void:
	_all.erase(m)
	for person in m.hows:
		if person != but:
			called_off.emit(person, why)


## The match has a result, or was left before it had one.
func end(m: Meeting) -> void:
	_all.erase(m)
