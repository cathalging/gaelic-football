class_name Drill
extends RefCounted
## Drill — one thing to practise on the training ground: who is on the pitch, how an attempt
## starts, and what counts as doing it right. One script for each in scenes/training/drills/.
##
## A drill only sets up and judges. What happens in between is the match itself, so a drill
## never moves the ball or decides a tackle, and stays right when the match is tuned.

## Its name in saved progress. Don't change it.
var id: StringName
var title := ""
## What to do, in one line.
var aim := ""
## How to do it. Controls go in braces (see ControlNames).
var how: Array[String] = []
## How to do it in one line, to have on screen in the drill. Empty for the first of `how`.
var hint := ""
## Times to do it before it is done.
var goal := 5

## Set by the training ground.
var ground: TrainingGround = null
## Seconds since this attempt began.
var elapsed := 0.0


## Put everyone in place for an attempt.
func set_up() -> void:
	pass


## Called every physics frame of an attempt.
func step(_delta: float) -> void:
	pass


## Somebody struck the ball. `kind` is Ball.KICK or Ball.HAND_PASS.
func on_struck(_by: AIPlayer, _kind: StringName) -> void:
	pass


## Somebody gathered the ball.
func on_gathered(_by: AIPlayer) -> void:
	pass


## The person's team scored, or was scored against.
func on_score(_by_us: bool, _is_goal: bool) -> void:
	pass


## The ball, or whoever has it, went off the pitch.
func on_out() -> void:
	ground.fail("Out of play")


## One of ours charged down a shot.
func on_block() -> void:
	pass


## The contest for a high ball is over. `contest` says how everyone timed it.
func on_high_ball(_contest: HighBall, _outcome: HighBall.Outcome, _winner: AIPlayer) -> void:
	pass


## A penalty is over. `miss` says what became of one that wasn't a goal.
func on_penalty(_is_goal: bool, _miss: String) -> void:
	pass


## The whistle went: a foul by the other side, or by us.
func on_foul(by_us: bool) -> void:
	if by_us:
		ground.fail("Foul!")
	else:
		ground.try_again("They fouled you. Go again")


## Somewhere within `size` of `centre`, a different place each time.
func _around(centre: Vector2, size: Vector2) -> Vector2:
	return centre + Vector2(ground.rng.randf_range(-size.x, size.x), ground.rng.randf_range(-size.y, size.y))


## Either 1 or -1.
func _either_side() -> float:
	return 1.0 if ground.rng.randf() < 0.5 else -1.0
