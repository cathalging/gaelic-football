class_name Finish
extends RefCounted
## Finish — one of the classic finishes: a match picked up near its end, with a medal for what is made of it.
## Data only. Finishes has them all, and ClassicFinish (scenes/finishes/) plays them.
##
## The person always plays for `us`, who attack to the right.

enum Medal { NONE, BRONZE, SILVER, GOLD }

## How play starts again, and for whom.
enum Start { KICKOUT_OURS, KICKOUT_THEIRS, FREE_OURS, FREE_THEIRS, PENALTY_OURS }

## What a gold medal needs besides the margin.
enum Extra {
	NONE,
	A_GOAL,      ## a goal of ours in the time that was left
	NO_SCORES,   ## none of theirs
}

const MEDAL_NAMES: Array[String] = ["No medal", "Bronze", "Silver", "Gold"]
const _NUMBERS: Array[String] = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
		"eleven", "twelve", "thirteen", "fourteen", "fifteen"]

var id: StringName = &""
var title := ""
## The match it goes back to: "All-Ireland final, 1982".
var match_name := ""
var us := ""
var them := ""
## Goals and points when it starts.
var our_score := Vector2i.ZERO
var their_score := Vector2i.ZERO
var minutes := 5
var start := Start.KICKOUT_OURS
## Where a free is, in px from the middle of the pitch.
var spot := Vector2.ZERO
## The wind, as a share of the strongest there is. Zero leaves it to chance, and then it is light.
var wind := Vector2.ZERO
## Places in the line-up of anybody who was sent off, or -1.
var we_lack := -1
var they_lack := -1
## Points we have to win by for bronze, silver and gold: 0 is a draw.
var margins: Array[int] = [0, 1, 2]
var gold_extra := Extra.NONE
## What is at stake, and what really happened.
var story := ""
var history := ""
var is_final := true


## Points we are ahead by at the start.
func lead() -> int:
	return points_in(our_score) - points_in(their_score)


## The best medal for finishing `margin` points ahead. `our_goals` and `their_scores` only count from the start of
## the finish.
func medal_for(margin: int, our_goals: int, their_scores: int) -> Medal:
	var has_extra := gold_extra == Extra.NONE or (gold_extra == Extra.A_GOAL and our_goals > 0) \
			or (gold_extra == Extra.NO_SCORES and their_scores == 0)
	if margin >= margins[2] and has_extra:
		return Medal.GOLD
	if margin >= margins[1]:
		return Medal.SILVER
	return Medal.BRONZE if margin >= margins[0] else Medal.NONE


## What `medal` takes: "Win by two".
func target(medal: Medal) -> String:
	var margin := margins[medal - 1]
	var words := "Win"
	if margin == 0:
		words = "Draw"
	elif margin < 0:
		words = "Get within %s" % ("a point" if margin == -1 else "%s points" % number(-margin))
	elif margin > 1:
		words = "Win by %s" % number(margin)
	if medal == Medal.GOLD and gold_extra == Extra.A_GOAL:
		words += " with a goal"
	elif medal == Medal.GOLD and gold_extra == Extra.NO_SCORES:
		words += " and let in no score"
	return words


## "Two points down, two minutes left"
func situation() -> String:
	var gap := lead()
	var words := "Level" if gap == 0 else "%s point%s %s" % [number(absi(gap)).capitalize(),
			"" if absi(gap) == 1 else "s", "up" if gap > 0 else "down"]
	return "%s, %s minute%s left" % [words, number(minutes), "" if minutes == 1 else "s"]


## "Offaly 0-15, Kerry 0-17"
func score_line() -> String:
	return "%s %d-%02d, %s %d-%02d" % [us, our_score.x, our_score.y, them, their_score.x, their_score.y]


static func points_in(score: Vector2i) -> int:
	return score.x * 3 + score.y


static func number(n: int) -> String:
	return _NUMBERS[n] if n < _NUMBERS.size() else str(n)
