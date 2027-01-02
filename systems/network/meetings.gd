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

## What somebody can say: they play, they manage from the sideline, or they would rather not. Whoever
## proposed it can say START, when it needn't wait for the rest.
const PLAY := "play"
const WATCH := "watch"
const NO := "no"
const START := "start"
## In a championship with friends, those without a match of their own can come along. TOGETHER proposes a
## match against the computer, with them on the same team. They are asked with TOGETHER or, when two friends
## meet, with COME, to watch. Nobody has to.
const TOGETHER := "together"
const COME := "come"

const WAIT_FOR_THEM := "That match is still being played."


## One match, from the moment somebody proposes it until it is over.
class Meeting:
	var fixture: FixtureData = null
	var by: ManagerData = null
	## What each has said, or "" for those who haven't answered.
	var hows: Dictionary[ManagerData, String] = {}
	var is_on := false
	## It can go ahead without those who say no, as in a Player Career, where the computer plays for them.
	var can_sit_out := false
	## Those who are only asked along (see TOGETHER), and whether it waits for their answers.
	var guests: Array[ManagerData] = []
	var waits_for_guests := false

	func may_sit_out(person: ManagerData) -> bool:
		return (can_sit_out and person != by) or person in guests


var _all: Array[Meeting] = []


## The meeting about a match, or null.
func about(fixture: FixtureData) -> Meeting:
	for m in _all:
		if m.fixture == fixture:
			return m
	return null


## The meeting somebody is in, or null.
func of(person: ManagerData) -> Meeting:
	for m in _all:
		if m.hows.has(person):
			return m
	return null


## Whether a match is being played live, which the week has to wait for.
func is_any_on() -> bool:
	return _all.any(func(m: Meeting) -> bool: return m.is_on)


## Propose the match to everybody else in it, and ask `guests` along. `known` has the answers of those who
## needn't be asked.
func propose(by: ManagerData, how: String, fixture: FixtureData, others: Array[ManagerData],
		can_sit_out: bool = false, known: Dictionary[ManagerData, String] = {},
		guests: Array[ManagerData] = []) -> void:
	if of(by) != null or how not in [PLAY, WATCH, TOGETHER]:
		return
	var m := Meeting.new()
	m.fixture = fixture
	m.by = by
	m.can_sit_out = can_sit_out
	m.hows[by] = PLAY if how == TOGETHER else how
	m.guests = guests
	m.waits_for_guests = how == TOGETHER
	for other in others:
		m.hows[other] = known.get(other, "")
	for guest in guests:
		m.hows[guest] = ""
	_all.append(m)
	for other in others:
		if m.hows[other] == "":
			asked.emit(other, by, how)
	for guest in guests:
		asked.emit(guest, by, TOGETHER if m.waits_for_guests else COME)
	_start_if_agreed(m)


## What somebody who was asked says, or somebody who proposed one and thinks better of it.
func answer(person: ManagerData, how: String) -> void:
	var m := of(person)
	if m == null or m.is_on:
		return
	if how == START and person == m.by:
		for other in m.hows:
			if m.hows[other] == "" and m.may_sit_out(other):
				_leave_behind(m, other)
		_start_if_agreed(m)
	elif how == NO and not m.may_sit_out(person):
		call_off(m, "%s would rather not play it live." % Managers.called(person), person)
	elif how in [PLAY, WATCH, NO]:
		m.hows[person] = how
		_start_if_agreed(m)


func _leave_behind(m: Meeting, person: ManagerData) -> void:
	m.hows[person] = NO
	called_off.emit(person, "They started without you." if person in m.guests \
			else "They started without you. The computer is playing for you.")


func _start_if_agreed(m: Meeting) -> void:
	if not m.is_on and not m.waits_for_guests and m.hows.keys().all(func(p: ManagerData) -> bool:
			return m.hows[p] != "" or p in m.guests):
		for guest in m.guests:
			if m.hows[guest] == "":
				_leave_behind(m, guest)
	if m.is_on or m.hows.values().has(""):
		return
	for person: ManagerData in m.hows.keys():
		if m.hows[person] == NO:
			m.hows.erase(person)
	m.is_on = true
	agreed.emit(m)


## Somebody's computer has gone. A match that has started is for the others to finish.
func lose(person: ManagerData) -> void:
	var m := of(person)
	if m == null or m.is_on:
		return
	if m.may_sit_out(person):
		answer(person, NO)
	else:
		call_off(m, "%s has gone." % Managers.called(person), person)


func call_off(m: Meeting, why: String, but: ManagerData = null) -> void:
	_all.erase(m)
	for person in m.hows:
		if person != but and m.hows[person] != NO:
			called_off.emit(person, why)


## The match has a result, or was left before it had one.
func end(m: Meeting) -> void:
	_all.erase(m)
