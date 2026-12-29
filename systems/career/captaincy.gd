class_name Captaincy
extends RefCounted
## Captaincy — being asked to captain a club in a Player Career, and losing it. What a captain does for a
## squad is DressingRoom's: how much the others look up to them decides whether it helps.

## What it takes: the manager's trust, DressingRoom.standing(), and matches for the club.
const TRUST := 74
const STANDING := 55
const MATCHES := 20
## Below this the manager gives it to somebody else.
const _LOSES_BELOW := 42
const _WEEKS_TO_ANSWER := 3
const _FAME := 3


static func is_captain(career: Career) -> bool:
	return career.managed_club.captain == career.controlled_player.id


## The person whose turn it is, once their own week is over.
static func after_week(career: Career) -> void:
	var p := career.controlled_player
	var life := career.player_life
	if is_captain(career):
		if p.trust < _LOSES_BELOW:
			DressingRoom.set_captain(career.managed_club, 0)
			life.captain_asked = career.season
			Inbox.post(career, Inbox.NEWS, "You are no longer captain",
					"I need a captain I can count on, and at the moment that isn't you. Show me I'm wrong.", People.MANAGER)
		return
	if not can_be_asked(career):
		return
	life.captain_asked = career.season
	var m := Inbox.ask(career, Inbox.CAPTAIN, "Will you be captain?",
			"I want you to lead this team out. The others listen to you, and I trust you.\n\nAs captain you lift the whole squad: %s You talk to the team at half time, and you hear about their troubles first." % \
			_lifts(career), ["Lead them out", "Not me"] as Array[String], _WEEKS_TO_ANSWER, People.MANAGER)
	m.player_id = p.id


static func _lifts(career: Career) -> String:
	return "their spirits stay higher, and a defeat hurts them %s." % ("far less" if DressingRoom.suits(career,
			career.managed_club, career.controlled_player) == DressingRoom.Suits.PERFECTLY else "less")


## Whether the manager would ask them this week.
static func can_be_asked(career: Career) -> bool:
	var p := career.controlled_player
	var club := career.managed_club
	return career.player_life.captain_asked != career.season and p.loan_from == 0 and p.trust >= TRUST \
			and not career.player_life.wants_move and DressingRoom.captain(club) == null \
			and career.current_round < LeagueRules.last_round(career) - 1 \
			and not PlayerDeals.must_choose(career) \
			and DressingRoom.standing(career, club, p) >= STANDING and matches_for(career, club) >= MATCHES


## How often they have played for a club, this season included.
static func matches_for(career: Career, club: ClubData) -> int:
	var sum := 0
	for spell in ClubLegends.spells(career, club):
		sum += spell.appearances
	return sum


## Returns false, having changed nothing, if somebody else has it by now.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	var club := career.managed_club
	if choice != 0:
		m.text += "\n\nFair enough. It isn't for everybody."
		return true
	if DressingRoom.captain(club) != null or not DressingRoom.set_captain(club, career.controlled_player.id):
		return false
	m.text += "\n\nThe others clapped when they heard."
	career.player_life.fame = mini(career.player_life.fame + _FAME, 100)
	var title := "Captain of %s" % club.club_name
	if not PlayerStory.has(career, title):
		PlayerStory.remember(career, title, "You led them out for the first time.")
	return true


## They are leaving a club, and somebody else will have to lead it.
static func give_up(club: ClubData, p: PlayerData) -> void:
	if club != null and club.captain == p.id:
		club.captain = 0
