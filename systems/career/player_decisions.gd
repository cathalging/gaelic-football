class_name PlayerDecisions
extends RefCounted
## PlayerDecisions — checks and carries out what the person decides in a Player Career. They
## are ManagerDecisions like a manager's, made for the club the player is at, and
## DecisionRules.apply() sends them here.

## Places in PlayerLife.FOCUS_NAMES, EFFORT_NAMES and FREE_TIME_NAMES.
const PLAN_WEEK := "plan_week"
## A PlayerLife.Helper, and the level wanted.
const SET_HELPER := "set_helper"
## A MatchTargets.Level.
const SET_AIM := "set_aim"
## A PlayerBelongings.Thing.
const BUY := "buy"
## A training session is over, with this many good tries.
const TRAIN := "train"
## A Trademarks.Kind to be known for from now on, or to give up.
const PICK_TRADEMARK := "pick_trademark"
const DROP_TRADEMARK := "drop_trademark"
## Nothing with these.
const ASK_FOR_GAMES := "ask_for_games"
const ASK_FOR_LOAN := "ask_for_loan"
const RETIRE := "retire"
## 1 to ask to leave the club, or 0 to take it back.
const ASK_TO_LEAVE := "ask_to_leave"

const _TALK_WAIT := 6    ## weeks between requests for games


## Returns false, with the career unchanged, if it isn't allowed.
static func apply(career: Career, d: ManagerDecision) -> bool:
	var life := career.player_life
	if d.club_id != career.managed_club.id \
			or (life.has_retired and d.kind != DecisionRules.READY):
		return false
	match d.kind:
		DecisionRules.ANSWER:
			return d.numbers.size() == 2 and Inbox.answer(career, d.numbers[0], d.numbers[1])
		DecisionRules.READY:
			return d.numbers.size() == 1 and (d.numbers[0] == 1 or not life.has_retired) \
					and DecisionRules.set_ready(career, d.numbers[0] == 1)
		PLAN_WEEK:
			return d.numbers.size() == 3 and _plan(life, d.numbers)
		SET_AIM:
			if d.numbers.size() != 1 or d.numbers[0] < 0 or d.numbers[0] >= MatchTargets.LEVEL_NAMES.size():
				return false
			life.aim = d.numbers[0]
			return true
		TRAIN:
			return d.numbers.size() == 1 and PlayerSession.finish(career, d.numbers[0])
		BUY:
			return d.numbers.size() == 1 and PlayerBelongings.buy(life, d.numbers[0])
		PICK_TRADEMARK:
			return d.numbers.size() == 1 and Trademarks.pick(career.controlled_player, d.numbers[0])
		DROP_TRADEMARK:
			return d.numbers.size() == 1 and Trademarks.drop(career.controlled_player, d.numbers[0])
		SET_HELPER:
			return d.numbers.size() == 2 and _set_helper(life, d.numbers[0], d.numbers[1])
		ASK_FOR_GAMES:
			return _ask_for_games(career)
		ASK_FOR_LOAN:
			return can_ask_for_loan(career) and PlayerDeals.go_on_loan(career)
		ASK_TO_LEAVE:
			return d.numbers.size() == 1 and _ask_to_leave(career, d.numbers[0] == 1)
		RETIRE:
			if not can_retire(career):
				return false
			life.has_retired = true
			return true
	return false


static func can_retire(career: Career) -> bool:
	return LeagueRules.is_season_over(career) and not PlayerLife.is_over(career) \
			and career.controlled_player.age >= PlayerLife.MAY_RETIRE_AT


static func can_ask_for_games(career: Career) -> bool:
	var p := career.controlled_player
	return career.player_life.talk_wait == 0 and p.injury_weeks == 0 \
			and not LeagueRules.is_season_over(career)


static func can_ask_for_loan(career: Career) -> bool:
	return career.managed_club.squad.find(career.controlled_player) >= SquadRules.STARTERS \
			and PlayerDeals.loan_club(career) != null


static func _plan(life: PlayerLifeData, plan: Array[int]) -> bool:
	if plan[0] < 0 or plan[0] >= PlayerLife.FOCUS_NAMES.size() \
			or plan[1] < 0 or plan[1] >= PlayerLife.EFFORT_NAMES.size() \
			or plan[2] < 0 or plan[2] >= PlayerLife.FREE_TIME_NAMES.size():
		return false
	life.focus = plan[0]
	life.effort = plan[1]
	life.free_time = plan[2]
	return true


## Take a helper on, or let them go. The first week is paid at once.
static func _set_helper(life: PlayerLifeData, helper: int, level: int) -> bool:
	if helper < 0 or helper >= life.helpers.size() or level < 0 \
			or level >= PlayerLife.HELPER_COST.size() or level == life.helpers[helper] \
			or PlayerLife.HELPER_COST[level] > life.savings:
		return false
	if level > life.helpers[helper]:
		life.savings -= PlayerLife.HELPER_COST[level]
	life.helpers[helper] = level
	return true


## Tell the manager you should be playing. They agree if you are nearly good enough and they
## don't think badly of you, and it goes against you if not.
static func _ask_for_games(career: Career) -> bool:
	if not can_ask_for_games(career):
		return false
	var p := career.controlled_player
	career.player_life.talk_wait = _TALK_WAIT
	var short_by := PlayerLife.bar_to_clear(career, career.managed_club) - SquadRules.natural_rating(p)
	if career.managed_club.squad.find(p) < SquadRules.STARTERS:
		p.trust = mini(p.trust + 1, 100)
		Inbox.post(career, Inbox.NEWS, "A word with the manager",
				"\"You're in the team. Keep doing what you're doing.\"", People.MANAGER)
	elif short_by <= 3 and p.trust >= 40:
		p.trust = mini(p.trust + 12, 100)
		p.morale = mini(p.morale + 5, 100)
		SquadRules.pick_best(career.managed_club)
		Inbox.post(career, Inbox.NEWS, "The manager agrees",
				"\"Fair enough. You'll get your chance. Take it.\"\n\n%s" % PlayerLife.selection_text(career), People.MANAGER)
	else:
		p.trust = maxi(p.trust - 4, 0)
		p.morale = maxi(p.morale - 4, 0)
		Inbox.post(career, Inbox.NEWS, "The manager says no", "\"%s\"" % (
				"You're not ready yet. The others in your position are better than you are today." \
				if short_by > 3 else "I need to see more from you first."), People.MANAGER)
	return true


static func _ask_to_leave(career: Career, wants_to: bool) -> bool:
	var p := career.controlled_player
	var life := career.player_life
	if life.wants_move == wants_to or p.loan_from != 0:
		return false
	life.wants_move = wants_to
	p.is_listed = wants_to
	p.trust = maxi(p.trust - (12 if wants_to else 0), 0)
	return true
