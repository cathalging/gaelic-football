class_name PlayerSession
extends RefCounted
## PlayerSession — the training session that the person can play themselves once a week in a Player
## Career: one drill from the training ground, a number of tries, and the better it goes the more they
## improve that week. A week without one is an ordinary week.

const TRIES := 10
## Added to the week's progress for each good try.
const _FASTER := 0.04
const _FORM := 0.5
const _IMPRESSIVE := 8           ## good tries that the manager hears about
const _TRUST := 2
const _ENERGY := 3

## What is worked on, a place in PlayerLife.FOCUS_NAMES → the drills for it, by Drill.id.
const _DRILLS: Array[Array] = [
	[&"hand_pass", &"points", &"catch", &"dash", &"goals", &"tackle", &"kick_pass", &"carry"],
	[&"dash"],
	[&"hand_pass", &"kick_pass"],
	[&"points", &"goals", &"free", &"two_points"],
	[&"tackle", &"catch", &"contest"],
	[&"carry", &"dash"],
]
## The same for a goalkeeper.
const _KEEPER_DRILLS: Array[Array] = [
	[&"save_shot", &"kickout", &"catch", &"kick_pass", &"contest", &"hand_pass"],
	[&"dash"],
	[&"kickout", &"kick_pass", &"hand_pass"],
	[&"free", &"points", &"two_points"],
	[&"save_shot", &"catch", &"save", &"contest"],
	[&"carry", &"dash"],
]


## Whether there is one to do this week.
static func can_train(career: Career) -> bool:
	return not has_trained(career) and not career.player_life.has_retired \
			and career.controlled_player.injury_weeks == 0 and not LeagueRules.is_season_over(career)


static func has_trained(career: Career) -> bool:
	return career.player_life.session_week == _week(career)


## Drill.id of this week's.
static func drill(career: Career) -> StringName:
	var row: Array = (_KEEPER_DRILLS if career.controlled_player.position == "GK" else _DRILLS)[career.player_life.focus]
	return row[career.current_round % row.size()]


## Carry out a session with `score` good tries. Returns false, with nothing changed, if there is none to do.
static func finish(career: Career, score: int) -> bool:
	if not can_train(career) or score < 0 or score > TRIES:
		return false
	var life := career.player_life
	var p := career.controlled_player
	life.session_week = _week(career)
	life.session_score = score
	p.form = mini(p.form + roundi(score * _FORM), 100)
	p.condition = maxi(p.condition - _ENERGY, 1)
	if score >= _IMPRESSIVE:
		p.trust = mini(p.trust + _TRUST, 100)
	return true


## How much faster they improve this week.
static func rate(career: Career) -> float:
	return 1.0 + _FASTER * career.player_life.session_score if has_trained(career) else 1.0


static func _week(career: Career) -> int:
	return career.season * 100 + career.current_round
