class_name Delegation
extends RefCounted
## Delegation — weekly jobs a manager can leave to their assistant (ManagerData.left_to_assistant), so that nobody has to
## do what they don't enjoy. The assistant does each safely: never as well as the best a manager could, and never
## badly. Nothing is left to them unless somebody asks.

enum Task { TEAM, TEAM_TALK, PRESS, MAIL }

## Name, and what the assistant does.
const TASKS: Array[Array] = [
	["Picking the team", "The best team for each week, by form, mood and energy. You can still change it."],
	["The team talk", "Something sensible before every match, worth 1%. Your own can be worth 3%."],
	["The press", "They meet the reporters, so nothing you say helps or hurts."],
	["Everyday mail", "Small favours and requests don't reach you. Players, clubs and the board still do."],
]
const _TALK_WORTH := 1


static func is_left(manager: ManagerData, task: int) -> bool:
	return task in manager.left_to_assistant


## Hand a job over, or take it back. It counts from this week. Returns false if there is no such job.
static func leave(career: Career, task: int, on: bool) -> bool:
	var manager := career.managers[career.seat]
	if task < 0 or task >= TASKS.size() or is_left(manager, task) == on:
		return false
	if not on:
		manager.left_to_assistant.erase(task)
		return true
	manager.left_to_assistant.append(task)
	_do(career, task)
	return true


## A new week has begun for the manager whose turn it is.
static func new_week(career: Career) -> void:
	if career.is_sacked or LeagueRules.is_season_over(career):
		return
	for task in career.managers[career.seat].left_to_assistant:
		_do(career, task)


static func _do(career: Career, task: int) -> void:
	var manager := career.managers[career.seat]
	match task:
		Task.TEAM:
			SquadRules.pick_best(career.managed_club)
		Task.TEAM_TALK:
			if ManManagement.can_talk_to_team(career):
				ManManagement.say(career, ManManagement.best_talk(career), _TALK_WORTH)
		Task.PRESS:
			manager.interview = null
		Task.MAIL:
			for m in career.inbox:
				if m.kind == Inbox.OFFICE and Inbox.can_answer(m):
					m.weeks_left = 0
