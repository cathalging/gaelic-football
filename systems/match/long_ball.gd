class_name LongBall
extends RefCounted
## LongBall — the early ball in on top of a big full forward, for a team told to play that way
## (TacticsData.long_ball and target_man). Anybody else only kicks high to a team-mate in space. Pure
## geometry, for the played match and MatchRunner alike.

const SHORTEST := AIBrain.LONG_KICK
const LONGEST_POWER := KickPower.WILD_FROM
## px the kicker has to have clear, so that there is time to charge it.
const ROOM := 70.0
## At most this many opponents may be this near the target man. One is a fair fight in the air.
const CROWD := 100.0
const MOST_NEAR := 1
## px goalside of the target man that the ball is dropped.
const LEAD := 18.0


## Whether a carrier at `from`, with nobody nearer than `room`, can drop it in on a target man at `spot`.
static func is_on(from: Vector2, spot: Vector2, attack_dir: Vector2, room: float, enemy_positions: Array) -> bool:
	var dist := from.distance_to(spot)
	if room < ROOM or dist <= SHORTEST or dist > BallPhysics.kick_pass_distance(LONGEST_POWER) \
			or (spot - from).dot(attack_dir) < SHORTEST * 0.5 \
			or AIBrain.pass_lane_blocked(from.lerp(spot, LinkPlay.DROPS_FROM), spot, enemy_positions):
		return false
	var near := 0
	for e: Vector2 in enemy_positions:
		near += int(e.distance_to(spot) < CROWD)
	return near <= MOST_NEAR


## Which of a team's inside forwards is the best in the air and hardest to move, by jersey. 0 if it has none.
static func target_man(players: Array[PlayerData], tactics: TacticsData) -> int:
	var places := Formation.places_of(tactics)
	var best := 0
	var most := -INF
	for i in range(1, mini(places.size(), players.size())):
		if players[i] == null or Formation.line_of(i, places[i]) != Formation.Line.FULL_FORWARD:
			continue
		var look := Appearance.look_of(players[i])
		var worth := HighBall.reach_of(look.height, players[i].jump) + PlayerStyle.strength_of(look) / 50.0
		if worth > most:
			most = worth
			best = i + 1
	return best
