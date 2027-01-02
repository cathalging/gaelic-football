class_name MatchInvite
extends RefCounted
## MatchInvite — what the person at this computer has to know about a match that might be played live
## with somebody at another one. CareerManager keeps the one that is open.

enum Kind {
	ASKED,    ## somebody proposes it, and waits for an answer
	WAITING,  ## this person has proposed it
	OFF,      ## it won't happen, or has ended early
	STILL_ON, ## it goes on without this person, who left or lost the connection
}

var kind := Kind.ASKED
## The person here it is for, as two can share a computer.
var whom: ManagerData = null
## Others at this computer who are asked the same, in a Player Career.
var and_whom: Array[ManagerData] = []
## For ASKED, who proposes it. And one of the things Meetings has them say, or this person did.
var by := ""
var how := ""
## For OFF. The person's own match is still to be played, unless they were only asked along.
var why := ""
var is_needed := true


## Everybody here it is for.
func everyone() -> Array[ManagerData]:
	var out: Array[ManagerData] = [whom]
	out.append_array(and_whom)
	return out


## In a Player Career nobody has to be in it: the computer plays for those who aren't.
func can_sit_out() -> bool:
	return whom.player != null or how in [Meetings.TOGETHER, Meetings.COME]


static func question(for_whom: ManagerData, from: String, their_how: String) -> MatchInvite:
	var out := MatchInvite.new()
	out.whom = for_whom
	out.by = from
	out.how = their_how
	return out


static func waiting(for_whom: ManagerData, my_how: String) -> MatchInvite:
	var out := MatchInvite.new()
	out.how = my_how
	out.kind = Kind.WAITING
	out.whom = for_whom
	return out


static func off(for_whom: ManagerData, reason: String) -> MatchInvite:
	var out := MatchInvite.new()
	out.kind = Kind.OFF
	out.whom = for_whom
	out.why = reason
	return out


static func still_on(for_whom: ManagerData) -> MatchInvite:
	var out := MatchInvite.new()
	out.kind = Kind.STILL_ON
	out.whom = for_whom
	return out
