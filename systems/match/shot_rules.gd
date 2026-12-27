class_name ShotRules
extends RefCounted
## ShotRules — how hard a shot is, and when the AI goes for two points from outside the arc. Pure
## and node-free, shared by the played match and MatchRunner.
##
## What a score is worth is in Referee. From the arc an average player with room scores about half
## the time, so two points from there are worth about as much as working it in for one, and a good
## shooter does better out there than a poor one.

## Aim error (radians) added to a shot from past the ordinary range (AIPlayer.POINT_RANGE), for each
## px further out, and the most it adds.
const LONG_SPREAD_PER_PX := 0.0015
const LONG_SPREAD_MOST   := 0.2
## How much of a shooter's own accuracy tells on that part. Less than all of it, or the best would
## hardly miss from out there.
const LONG_SKILL := 0.5
## Share of that for a placed ball, with time to line it up.
const PLACED := 0.4

# When the AI goes for two. They do it with time and room, from just outside the arc.
const TWO_DEPTH := 45.0        # how far outside the arc (px) they try it on the run
const FREE_DEPTH := 100.0      # … and from a free
const TWO_ROOM  := 50.0        # nobody nearer than this (px)
const TWO_POWER := 0.62        # carries over the bar from FREE_DEPTH outside
## What their two-pointers must be worth on average before they try any, and how much more often
## they try for each point above it.
const TWO_WORTH_FROM := 0.55
const PLACED_WORTH   := 1.0   # from a free they always try it, if it is worth this
const TWO_EAGERNESS  := 2.0
## How sharply the "Shooting" instruction (TacticsData.shot_range) changes that.
const TWO_INSTRUCTION := 3.0


## Aim error in radians either way for a shot from `distance`, with the nearest opponent
## `opponent` px away. `accuracy` is the shooter's own multiplier, lower for a better one.
static func spread(distance: float, opponent: float, power: float, accuracy: float, is_placed: bool) -> float:
	var range_factor := clampf(distance / AIPlayer.POINT_RANGE, 0.0, 1.0)
	var pressure := 1.0 - clampf(opponent / AIBrain.SHOT_PRESSURE, 0.0, 1.0)
	var difficulty := clampf(range_factor * 0.7 + pressure * 0.5, 0.0, 1.0)
	var from_far := clampf((distance - AIPlayer.POINT_RANGE) * LONG_SPREAD_PER_PX, 0.0, LONG_SPREAD_MOST)
	return (difficulty * AIPlayer.MAX_SHOT_SPREAD + KickPower.spread(power)) * accuracy \
			+ from_far * (PLACED if is_placed else 1.0) * lerpf(1.0, accuracy, LONG_SKILL)


## The chance that a shot from `pos` straying up to `stray` radians goes between the posts.
static func chance(pos: Vector2, goal_centre: Vector2, stray: float) -> float:
	var to_goal := goal_centre - pos
	var distance := to_goal.length()
	var gap := (PitchGeometry.GOAL_HW + Referee.SCORE_MARGIN) * absf(to_goal.x) / distance   # narrower from the side
	return minf(gap / maxf(distance * stray, 0.001), 1.0)


## True if a carrier at `pos` has a two-pointer on: just outside the arc, with room to kick.
static func is_two_on(pos: Vector2, goal_centre: Vector2, opponent: float) -> bool:
	return opponent >= TWO_ROOM and Referee.is_outside_arc(pos, goal_centre) \
			and pos.distance_to(goal_centre) < Referee.ARC_RADIUS + TWO_DEPTH


## How likely an AI is to go for it, once in each run with the ball. `accuracy` is as in spread().
static func two_chance(pos: Vector2, goal_centre: Vector2, opponent: float, accuracy: float,
		tactics: TacticsData) -> float:
	var stray := spread(pos.distance_to(goal_centre), opponent, TWO_POWER, accuracy, false)
	var worth := 2.0 * chance(pos, goal_centre, stray)
	return clampf((worth - TWO_WORTH_FROM) * TWO_EAGERNESS, 0.0, 1.0) * pow(tactics.shot_range, TWO_INSTRUCTION)


## True if an AI should kick a free from `pos` over the bar for two, and not pass.
static func is_placed_two_on(pos: Vector2, goal_centre: Vector2, accuracy: float) -> bool:
	return Referee.is_outside_arc(pos, goal_centre) \
			and pos.distance_to(goal_centre) < Referee.ARC_RADIUS + FREE_DEPTH and 2.0 * chance(pos, goal_centre,
			spread(pos.distance_to(goal_centre), INF, TWO_POWER, accuracy, true)) >= PLACED_WORTH


## Power for an AI's point attempt from `pos`.
static func point_power(pos: Vector2, goal_centre: Vector2) -> float:
	return TWO_POWER if Referee.is_outside_arc(pos, goal_centre) \
			else AIBrain.point_power(pos.distance_to(goal_centre))
