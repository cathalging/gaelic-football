class_name ShotRules
extends RefCounted
## ShotRules — how straight a shot goes, and how it bends. Pure and node-free, shared by the played
## match, the kick preview and MatchRunner. Also when the AI goes for two points from outside the arc.
##
## Running at the target gives a straight shot. Running across it gives a curled one, which leaves
## towards the side the player is running to and bends back to where they aim. Running to their right
## takes the right foot, and to their left the left. On the strong foot it is the better way to shoot
## from out wide, and it goes round a defender or a keeper. On the weak foot it is a gamble.
##
## To make scoring easier or harder for everybody, change NEAR_ERROR and RANGE_ERROR.
## From the arc an average player with room should score about half the time, so that two points from
## there are worth about as much as working it in for one.

# Aim error in radians either way, before the player's shooting. They add up.
const NEAR_ERROR  := 0.04
const RANGE_ERROR := 0.12   # this much more every RANGE_PX from goal
const RANGE_PX    := 430.0
const FAR_ERROR   := 0.07   # … and this much more every 100 px past AIPlayer.POINT_RANGE
const FAR_MOST    := 0.2    # … up to this
const PRESSURE_ERROR := 0.07   # with an opponent right on top of them, none at AIBrain.SHOT_PRESSURE
const WIDE_ERROR  := 0.14   # as the angle closes to nothing, from out by the end line
const RUSH_ERROR  := 0.20   # a kick with no time taken over it, none once charged to UNHURRIED
const UNHURRIED   := 0.4    # power
const PLACED      := 0.6    # times all of it for a free, with time to line it up
const LOW_SHOT    := 0.6    # times all of it for a low one at goal: placing it has to be what beats the keeper

# Times the error, for a full curl.
const STRONG_FOOT := 0.8    # and nothing for being out wide
const WEAK_FOOT   := 1.35

# Degrees between the run and the aim where a shot starts to bend, and where it bends most.
const CURL_FROM := 20.0
const CURL_FULL := 60.0
## Radians that the most bent shot leaves to the side of where it is aimed.
const CURL_ANGLE := 0.36
## Slower than this and a player is standing still, so there is nothing to bend it with.
const RUNNING_SPEED := 30.0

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


## How much a shot bends, from the way they run and the way they aim: 0 is straight and 1 the most.
## Above 0 is to the kicker's right, taken with the right foot.
static func curl(run: Vector2, aim: Vector2) -> float:
	if run.length() < RUNNING_SPEED:
		return 0.0
	var angle := aim.angle_to(run)
	return signf(angle) * smoothstep(CURL_FROM, CURL_FULL, rad_to_deg(absf(angle)))


## True if a shot with this curl is on the foot the player likes. A straight one always is.
static func is_strong_foot(bend: float, foot: PlayerData.Foot) -> bool:
	return bend == 0.0 or foot == PlayerData.Foot.BOTH or (bend > 0.0) == (foot == PlayerData.Foot.RIGHT)


## The aim error in radians either way for a shot at a goal `to_goal` away along `aim`, by a player with
## 50 for shooting. `nearest` is how far off the nearest opponent is, `power` what the kick was charged to, and
## `far` the share of what distance costs that counts (see Trademarks).
static func error(to_goal: Vector2, aim: Vector2, nearest: float, bend: float, foot: PlayerData.Foot,
		power: float, is_placed := false, far := 1.0) -> float:
	var out := NEAR_ERROR + RANGE_ERROR * to_goal.length() / RANGE_PX * far
	out += minf(FAR_ERROR * maxf(to_goal.length() - AIPlayer.POINT_RANGE, 0.0) / 100.0, FAR_MOST) * far
	out += PRESSURE_ERROR * (1.0 - clampf(nearest / AIBrain.SHOT_PRESSURE, 0.0, 1.0))
	out += RUSH_ERROR * (1.0 - clampf(power / UNHURRIED, 0.0, 1.0))
	var wide := WIDE_ERROR * (1.0 - absf(aim.normalized().x))
	if is_strong_foot(bend, foot):
		out = (out + wide * (1.0 - absf(bend))) * lerpf(1.0, STRONG_FOOT, absf(bend))
	else:
		out = (out + wide) * lerpf(1.0, WEAK_FOOT, absf(bend))
	return out * (PLACED if is_placed else 1.0)


## The same for a straight shot at the middle of the goal, with no hurry.
static func _straight(to_goal: Vector2, nearest: float, is_placed: bool) -> float:
	return error(to_goal, to_goal.normalized(), nearest, 0.0, PlayerData.Foot.RIGHT, TWO_POWER, is_placed)


## The launch of a shot that ends up on the line from `from` along `aim`, as BallPhysics.shot() gives it
## with one more: "curl", the push (px/s²) that bends it while it is in the air.
static func launch(from: Vector2, aim: Vector2, power: float, is_goal: bool, bend: float) -> Dictionary:
	var out := BallPhysics.shot(aim, power, is_goal)
	out["curl"] = Vector2.ZERO
	if is_zero_approx(bend):
		return out
	var side := aim.orthogonal() * -signf(bend)   # to the kicker's right if it is above 0
	var speed: float = out["velocity"].length()
	var line := absf(signf(aim.x) * PitchGeometry.HALF_LENGTH - from.x) / maxf(absf(aim.x), 0.05)
	var seconds := minf(line / speed, BallPhysics.time_of_flight(out["height"], out["vertical_speed"]))
	var angle := CURL_ANGLE * absf(bend)
	out["curl"] = -side * 2.0 * speed * sin(angle) / maxf(seconds, 0.1)
	# A low shot rolls the last of the way, so follow it and correct the start until it ends on line.
	for i in 3:
		out["velocity"] = aim.rotated(signf(bend) * angle) * speed
		var end := KickForecast.run(from, out["velocity"], out["height"], out["vertical_speed"],
				out["curl"], 1.0 / 60.0).end
		var gap := end - from
		angle -= asin(clampf(gap.dot(side) / maxf(gap.length(), 1.0), -0.5, 0.5))
	out["velocity"] = aim.rotated(signf(bend) * angle) * speed
	return out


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


## How likely an AI is to go for it, once in each run with the ball. `accuracy` is the shooter's own
## multiplier on the error, lower for a better one.
static func two_chance(pos: Vector2, goal_centre: Vector2, opponent: float, accuracy: float,
		tactics: TacticsData) -> float:
	var stray := _straight(goal_centre - pos, opponent, false) * accuracy
	var worth := 2.0 * chance(pos, goal_centre, stray)
	return clampf((worth - TWO_WORTH_FROM) * TWO_EAGERNESS, 0.0, 1.0) * pow(tactics.shot_range, TWO_INSTRUCTION) \
			* tactics.two_appetite


## True if a set piece at `pos` is one for a place-kicker: a 45, or a free out where it is worth two and
## within reach.
static func is_for_place_kicker(pos: Vector2, goal_centre: Vector2, is_45: bool) -> bool:
	return is_45 or (Referee.is_outside_arc(pos, goal_centre) \
			and pos.distance_to(goal_centre) < Referee.ARC_RADIUS + FREE_DEPTH)


## True if an AI should kick a free from `pos` over the bar for two, and not pass.
static func is_placed_two_on(pos: Vector2, goal_centre: Vector2, accuracy: float) -> bool:
	return Referee.is_outside_arc(pos, goal_centre) \
			and pos.distance_to(goal_centre) < Referee.ARC_RADIUS + FREE_DEPTH and 2.0 * chance(pos, goal_centre,
			_straight(goal_centre - pos, INF, true) * accuracy) >= PLACED_WORTH


## Power for an AI's point attempt from `pos`.
static func point_power(pos: Vector2, goal_centre: Vector2) -> float:
	return TWO_POWER if Referee.is_outside_arc(pos, goal_centre) \
			else AIBrain.point_power(pos.distance_to(goal_centre))
