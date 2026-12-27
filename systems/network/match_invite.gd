class_name MatchInvite
extends RefCounted
## MatchInvite — what the person at this computer has to know about a match that might be played live
## with somebody at another one. CareerManager keeps the one that is open.

enum Kind {
	ASKED,    ## somebody proposes it, and waits for an answer
	WAITING,  ## this person has proposed it
	OFF,      ## it won't happen, or has ended early
}

var kind := Kind.ASKED
## The person here it is for, as two can share a computer.
var whom: ManagerData = null
## For ASKED, who proposes it, and one of the things Meetings has them say.
var by := ""
var how := ""
## For OFF.
var why := ""


static func question(for_whom: ManagerData, from: String, their_how: String) -> MatchInvite:
	var out := MatchInvite.new()
	out.whom = for_whom
	out.by = from
	out.how = their_how
	return out


static func waiting(for_whom: ManagerData) -> MatchInvite:
	var out := MatchInvite.new()
	out.kind = Kind.WAITING
	out.whom = for_whom
	return out


static func off(for_whom: ManagerData, reason: String) -> MatchInvite:
	var out := MatchInvite.new()
	out.kind = Kind.OFF
	out.whom = for_whom
	out.why = reason
	return out
