class_name Finishes
extends RefCounted
## Finishes — the classic finishes, as data. Each goes back to a real match: the counties, the score and the time left
## are as near to it as the reports of the day allow, and the players are made up, as everywhere in the game.
## The time left counts the injury time there was, as there is none here. The medals and where a free is were set by
## measuring, so that every medal can be won and none is given away. To add a finish, add a function and put it in all().

static var _all: Array[Finish] = []


## In the order of the list on screen: those a scripted player won medals in most often first.
static func all() -> Array[Finish]:
	if _all.is_empty():
		_all = [_kerry_22(), _mayo_17(), _dublin_94(), _armagh_24(), _offaly_82(), _kerry_82(), _dublin_19(),
				_armagh_02(), _kildare_10(), _dublin_11(), _meath_91(), _mayo_06()]
	return _all


static func find(id: StringName) -> Finish:
	for finish in all():
		if finish.id == id:
			return finish
	return null


## One of the two teams: the county's colours, and players as good as the other side's but good at other things.
static func side(county: String) -> ClubData:
	var club := ClubData.new()
	club.club_name = county
	club.is_county = true
	club.country = "Ireland"
	for i in Formation.SIZE:
		var player := PlayerData.new()
		player.position = "GK" if i == 0 else "DEF" if i <= 6 else "MID" if i <= 8 else "FWD"
		player.display_name = "No. %d" % (i + 1)
		club.squad.append(player)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("finish %s" % county)
	Appearance.assign(club, rng)
	PlayerFactory.give_side(club, hash(county))
	return club


static func occasion(finish: Finish) -> MatchOccasion:
	var o := MatchOccasion.new()   # with no title: the medals go where that would be shown
	o.ground = MatchOccasion.Ground.NATIONAL
	o.place = Occasions.NATIONAL_PLACE
	o.filled = 0.98
	o.attendance = roundi(Occasions.CAPACITY[o.ground] * o.filled)
	o.is_final = finish.is_final
	o.is_derby = true   # everybody cares
	return o


static func _make(id: StringName, title: String, match_name: String, us: String, our_score: Vector2i,
		them: String, their_score: Vector2i, minutes: int) -> Finish:
	var f := Finish.new()
	f.id = id
	f.title = title
	f.match_name = match_name
	f.us = us
	f.them = them
	f.our_score = our_score
	f.their_score = their_score
	f.minutes = minutes
	f.is_final = match_name.contains("final,") and not match_name.contains("semi-final")
	return f


static func _offaly_82() -> Finish:
	var f := _make(&"offaly_1982", "Five in a row", "All-Ireland final, 1982",
			"Offaly", Vector2i(0, 15), "Kerry", Vector2i(0, 17), 2)
	f.start = Finish.Start.FREE_OURS
	f.spot = Vector2(PitchGeometry.HALF_LENGTH - 740.0, -150)
	f.gold_extra = Finish.Extra.A_GOAL
	f.margins = [0, 1, 1]
	f.story = "Kerry are two minutes from five All-Irelands in a row, which nobody has ever won. You have a free, and time for one good attack."
	f.history = "A high ball from a free, a catch and a shot to the roof of the net. Offaly won by a point."
	return f


static func _kerry_82() -> Finish:
	var f := _make(&"kerry_1982", "Rewrite history", "All-Ireland final, 1982",
			"Kerry", Vector2i(0, 17), "Offaly", Vector2i(0, 15), 2)
	f.start = Finish.Start.FREE_THEIRS
	f.spot = Vector2(555.0 - PitchGeometry.HALF_LENGTH, 150)
	f.gold_extra = Finish.Extra.NO_SCORES
	f.margins = [0, 1, 1]
	f.story = "The same two minutes from the other side. Offaly have the free, and they need a goal. This time, stop it."
	f.history = "The goal went in, and Kerry's five in a row was gone."
	return f


static func _kerry_22() -> Finish:
	var f := _make(&"kerry_2022", "The last kick", "All-Ireland semi-final, 2022",
			"Kerry", Vector2i(1, 13), "Dublin", Vector2i(1, 13), 1)
	f.start = Finish.Start.FREE_OURS
	f.spot = Vector2(PitchGeometry.HALF_LENGTH - 610.0, 90)
	f.wind = Vector2(-0.6, 0.1)
	f.story = "Deep into injury time, and you have a free from a long way out, into the wind. Today it would be worth two."
	f.history = "The free went over with the last kick of the match, and Kerry went on to win the final."
	return f


static func _armagh_24() -> Finish:
	var f := _make(&"armagh_2024", "Hold on", "All-Ireland final, 2024",
			"Armagh", Vector2i(1, 11), "Galway", Vector2i(0, 13), 6)
	f.start = Finish.Start.FREE_THEIRS
	f.spot = Vector2(500.0 - PitchGeometry.HALF_LENGTH, -330)
	f.gold_extra = Finish.Extra.NO_SCORES
	f.margins = [0, 1, 1]
	f.story = "A point up with six minutes left, and Galway have a free in your half. Win it back, or keep them out."
	f.history = "Galway hit the post, and Armagh blocked their last shot at an equaliser."
	return f


static func _dublin_94() -> Finish:
	var f := _make(&"dublin_1994", "From the spot", "All-Ireland final, 1994",
			"Dublin", Vector2i(0, 13), "Down", Vector2i(1, 11), 6)
	f.start = Finish.Start.PENALTY_OURS
	f.margins = [0, 1, 3]
	f.story = "A point behind Down, and you have a penalty. Score it and there are still six minutes to hold out."
	f.history = "The keeper saved it, the rebound went wide, and Down won the All-Ireland."
	return f


static func _meath_91() -> Finish:
	var f := _make(&"meath_1991", "The fourth match", "Leinster championship, 1991",
			"Meath", Vector2i(1, 9), "Dublin", Vector2i(0, 15), 6)
	f.start = Finish.Start.KICKOUT_OURS
	f.gold_extra = Finish.Extra.A_GOAL
	f.margins = [-1, 0, 1]
	f.story = "It has taken four matches to split these two. You are three down with six minutes left, and the ball is at the wrong end."
	f.history = "Meath worked it the length of the field for a goal, and won it with a point straight after."
	return f


static func _mayo_17() -> Finish:
	var f := _make(&"mayo_2017", "Off the post", "All-Ireland final, 2017",
			"Mayo", Vector2i(1, 16), "Dublin", Vector2i(1, 16), 3)
	f.start = Finish.Start.FREE_OURS
	f.spot = Vector2(PitchGeometry.HALF_LENGTH - 480.0, 230)
	f.we_lack = 6
	f.they_lack = 5
	f.story = "Level in injury time, fourteen against fourteen, and Mayo have waited since 1951. The free is yours."
	f.history = "It came back off the post, and Dublin won it with a free of their own."
	return f


static func _dublin_11() -> Finish:
	var f := _make(&"dublin_2011", "Four down", "All-Ireland final, 2011",
			"Dublin", Vector2i(0, 9), "Kerry", Vector2i(1, 10), 8)
	f.start = Finish.Start.KICKOUT_THEIRS
	f.margins = [-1, 0, 1]
	f.story = "Sixteen years without an All-Ireland, four points down, and Kerry are about to kick it out."
	f.history = "A goal and three points turned it around. The goalkeeper kicked the winner."
	return f


static func _kildare_10() -> Finish:
	var f := _make(&"kildare_2010", "Goal or nothing", "All-Ireland semi-final, 2010",
			"Kildare", Vector2i(1, 14), "Down", Vector2i(1, 16), 2)
	f.start = Finish.Start.FREE_OURS
	f.spot = Vector2(PitchGeometry.HALF_LENGTH - 270.0, 0)
	f.gold_extra = Finish.Extra.A_GOAL
	f.margins = [0, 1, 1]
	f.story = "Two down at the very end, with a free in front of the posts. A point is hardly any good to you."
	f.history = "The last kick of the match was touched onto the crossbar, and Down were in the final."
	return f


static func _armagh_02() -> Finish:
	var f := _make(&"armagh_2002", "Shut them out", "All-Ireland final, 2002",
			"Armagh", Vector2i(1, 10), "Kerry", Vector2i(0, 14), 10)
	f.start = Finish.Start.KICKOUT_THEIRS
	f.gold_extra = Finish.Extra.NO_SCORES
	f.margins = [0, 1, 1]
	f.story = "Your goal has brought it back to a point. Armagh have never won an All-Ireland, and there are ten minutes left."
	f.history = "Kerry didn't score again. Armagh got the two points they needed, and their first title."
	return f


static func _dublin_19() -> Finish:
	var f := _make(&"dublin_2019", "Fourteen men", "All-Ireland final, 2019",
			"Dublin", Vector2i(1, 15), "Kerry", Vector2i(1, 16), 5)
	f.start = Finish.Start.KICKOUT_OURS
	f.we_lack = 3
	f.story = "Now Dublin are going for five in a row. You are a point down and a player short."
	f.history = "Dublin found the equaliser, and won the replay."
	return f


static func _mayo_06() -> Finish:
	var f := _make(&"mayo_2006", "Seven down", "All-Ireland semi-final, 2006",
			"Mayo", Vector2i(0, 10), "Dublin", Vector2i(2, 11), 15)
	f.start = Finish.Start.KICKOUT_OURS
	f.margins = [-3, 0, 1]
	f.story = "Dublin are seven points clear and the Hill is singing. Mayo had most of a half to catch them. You have fifteen minutes."
	f.history = "Mayo came all the way back and won by a point."
	return f
