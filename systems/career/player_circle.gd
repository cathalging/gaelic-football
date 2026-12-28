class_name PlayerCircle
extends RefCounted
## PlayerCircle — the two people at the club who matter most to the person's own player: a friend,
## and a rival for the same place. They stay the same until one of them moves on.

const _START_FRIENDSHIP := 20
const _CLOSE := 60               ## friendship from which they are close
## Friendship gained in a week that free time is spent with the team, and lost in any other.
const _TOGETHER := 3
const _APART := 0.4
## Spirits a friend can lift anyone to, a point a week, for each point of friendship.
const _CHEERS_UP_TO := 0.9
const _FAREWELL_MORALE := 8
## A rival this much better or worse is no rival, once a new season starts.
const _TOO_FAR := 12

const _WON_FAME := 3
const _WON_MORALE := 8
const _LOST_MORALE := 4


static func friend(career: Career) -> PlayerData:
	return _at_club(career, career.player_life.friend_id)


static func rival(career: Career) -> PlayerData:
	return _at_club(career, career.player_life.rival_id)


static func friendship_text(friendship: int) -> String:
	for step: Array in [[25, "Getting to know each other"], [_CLOSE, "Good friends"], [85, "Close friends"]]:
		if friendship < step[0]:
			return step[1]
	return "Friends for life"


static func is_close(career: Career) -> bool:
	return friend(career) != null and career.player_life.friendship >= _CLOSE


## How the season has gone between them.
static func rivalry_text(career: Career) -> String:
	var life := career.player_life
	if career.controlled_player.position == "GK":
		return "Only one of you can be in goal."
	if life.rival_lost + life.rival_won == 0:
		return "You haven't both played in a match yet this season."
	return "In matches you both played, you did better %d to %d." % [life.rival_won, life.rival_lost] \
			if life.rival_won > life.rival_lost else "In matches you both played, they did better %d to %d." % [
			life.rival_lost, life.rival_won] if life.rival_lost > life.rival_won \
			else "In matches you both played, it is %d all." % life.rival_won


## Say goodbye to a friend who has left, and find somebody for each empty place. Call when squads have changed.
static func catch_up(career: Career) -> void:
	_say_goodbye(career)
	settle(career)


## Find somebody for each place that is empty. Changes nothing if both are still at the club.
static func settle(career: Career) -> void:
	var life := career.player_life
	if friend(career) == null:
		var me := career.controlled_player
		# A club may have only one other goalkeeper, who has to be free to be the rival.
		life.friend_id = _nearest(career, func(p: PlayerData) -> int:
			return absi(p.age - me.age) * 100 + p.id % 100 \
					if p.id != life.rival_id and not (me.position == "GK" and p.position == "GK") else -1)
		life.friendship = _START_FRIENDSHIP
	if rival(career) == null:
		_find_rival(career)


## Between seasons: the rivalry starts again, with somebody else if they have grown apart.
static func start_season(career: Career) -> void:
	var life := career.player_life
	_say_goodbye(career)
	var them := rival(career)
	if them == null or absi(SquadRules.natural_rating(them)
			- SquadRules.natural_rating(career.controlled_player)) > _TOO_FAR:
		_find_rival(career)
	life.rival_won = 0
	life.rival_lost = 0
	settle(career)


## What the week did for both. `appearances` has what everyone who played did, by player id.
static func after_week(career: Career, appearances: Dictionary[int, PlayerMatchStats],
		rng: RandomNumberGenerator) -> void:
	catch_up(career)
	var life := career.player_life
	var p := career.controlled_player
	if life.free_time == PlayerLife.FreeTime.TEAM:
		life.friendship = mini(life.friendship + _TOGETHER, 100)
	else:
		life.friendship = maxi(life.friendship - PlayerLife.roll(_APART, rng), 0)
	if friend(career) != null and p.morale < life.friendship * _CHEERS_UP_TO:
		p.morale += 1
	_compare(career, appearances.get(p.id), appearances.get(life.rival_id))


## Which of the two had the better match.
static func _compare(career: Career, mine: PlayerMatchStats, theirs: PlayerMatchStats) -> void:
	var them := rival(career)
	if them == null or mine == null or theirs == null or is_equal_approx(mine.rating, theirs.rating):
		return
	var life := career.player_life
	if mine.rating > theirs.rating:
		life.rival_won += 1
	else:
		life.rival_lost += 1
	life.last_week.append("You %s %s, who was rated %.1f." % [
			"outplayed" if mine.rating > theirs.rating else "were outplayed by", them.display_name, theirs.rating])


## The season is over: who came out on top.
static func end_season(career: Career) -> void:
	var life := career.player_life
	var them := rival(career)
	if them == null or life.rival_won == life.rival_lost:
		return
	var p := career.controlled_player
	if life.rival_won > life.rival_lost:
		life.fame = mini(life.fame + _WON_FAME, 100)
		p.morale = mini(p.morale + _WON_MORALE, 100)
		Inbox.post(career, Inbox.NEWS, "You got the better of %s" % them.display_name,
				"It was between the two of you all season, and you had the better match %d times to their %d. Everybody noticed, and they did most of all." % [
				life.rival_won, life.rival_lost])
	else:
		p.morale = maxi(p.morale - _LOST_MORALE, 0)
		Inbox.post(career, Inbox.NEWS, "%s had the better season" % them.display_name,
				"They had the better match %d times to your %d. There is always next year." % [
				life.rival_lost, life.rival_won])


## A friend who has left the club gets a send-off.
static func _say_goodbye(career: Career) -> void:
	var life := career.player_life
	if life.friend_id == 0 or friend(career) != null:
		return
	var p := career.controlled_player
	var them := TransferRules.player_by_id(career, life.friend_id)
	if life.friendship >= _CLOSE:
		p.morale = maxi(p.morale - _FAREWELL_MORALE, 0)
		var club := TransferRules.club_of(career, life.friend_id)
		if them != null and club != null:
			Inbox.post(career, Inbox.NEWS, "You and %s are at different clubs" % them.display_name,
					"The two of you were inseparable, and now they are at %s and you are at %s. You will keep in touch, and there will be no favours when you meet on the pitch." % [
					club.club_name, career.managed_club.club_name])
		else:
			Inbox.post(career, Inbox.NEWS, "Your best friend at the club is gone",
					"The two of you were inseparable. The dressing room is quieter without them.")
	life.friend_id = 0


static func _find_rival(career: Career) -> void:
	var life := career.player_life
	var me := career.controlled_player
	var my_rating := SquadRules.natural_rating(me)
	life.rival_id = _nearest(career, func(p: PlayerData) -> int:
		return absi(SquadRules.natural_rating(p) - my_rating) * 100 + p.id % 100 \
				if p.position == me.position and p.id != life.friend_id else -1)
	life.rival_won = 0
	life.rival_lost = 0


## PlayerData.id of the club-mate with the lowest `distance`, where below 0 rules them out. 0 = nobody.
static func _nearest(career: Career, distance: Callable) -> int:
	var best := 0
	var least := 0
	for p in career.managed_club.squad:
		if p == career.controlled_player:
			continue
		var far: int = distance.call(p)
		if far >= 0 and (best == 0 or far < least):
			best = p.id
			least = far
	return best


static func _at_club(career: Career, player_id: int) -> PlayerData:
	if player_id == 0:
		return null
	for p in career.managed_club.squad:
		if p.id == player_id:
			return p
	return null
