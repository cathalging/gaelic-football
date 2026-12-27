class_name ClubTerms
extends RefCounted
## ClubTerms — the pull between club and county. During the county season clubs want their players back
## for matches of their own, and the manager has to choose between a tired player and a sore club.
## ClubData.goodwill is what a club thinks of the county manager.
##
## A club on bad terms lets nobody else join the panel, and its players in it lose heart. One on good
## terms says more about its players, and they are happier.

const START := 50
const BAD := 30
const GOOD := 70
const _WORDS: Array[String] = ["Not on speaking terms", "Cool", "Fine", "Friendly", "Like family"]
const _LEVELS: Array[int] = [BAD, 45, 60, GOOD + 10]

## Chance in a week that some club asks.
const _ASKS := 0.4
const _LET_GO := 10
const _REFUSED := -9
const _IGNORED := -6
const _CALLED_UP := 3
const _DROPPED := -4
## What a club match takes out of a county player, and what being let go or refused does for them.
const _ENERGY := 28
const _GLAD := 5
const _SORE := -4

## Title, and what the club says. The names are the player's, then the club's.
const _REQUESTS: Array[Array] = [
	["%s wanted for a league match", "%s have a league match this week and can't win it without %s. They say they only need an hour."],
	["%s and the relegation play-off", "%s are in a play-off to stay up. If %s isn't there, they say, the whole parish will know who to thank."],
	["A big day for %s's club", "%s are opening their new pitch with a match against the neighbours, and want %s to lead them out. There will be sandwiches."],
	["%s wanted at home", "Half of the %s team is at a wedding, and they have asked for %s this week."],
	["A cup final for %s", "%s have reached a cup final for the first time in thirty years. %s grew up with everyone on the team."],
	["%s and the old rivals", "%s play the parish next door this week. Nobody there has spoken to the neighbours since the last match, and they want %s for this one."],
	["%s's club is short of players", "%s have four players injured and two at college exams. With %s they would have fifteen."],
	["An invitation for %s", "%s are playing a match to raise money for new dressing rooms, and it will sell more tickets with %s on the poster."],
	["%s wanted for one night", "%s have a league match under lights on Friday. %s would be home by eleven, they promise."],
]


static func words(club: ClubData) -> String:
	var level := 0
	while level < _LEVELS.size() and club.goodwill >= _LEVELS[level]:
		level += 1
	return _WORDS[level]


static func change(club: ClubData, by: int) -> void:
	club.goodwill = clampi(club.goodwill + by, 0, 100)


static func called_up(club: ClubData) -> void:
	change(club, _CALLED_UP)


static func dropped(club: ClubData) -> void:
	change(club, _DROPPED)


# ── The county season ──────────────────────────────────────────────────────────

## The end of a week, for the manager in the seat.
static func after_week(career: Career) -> void:
	if career.world != Career.COUNTY or career.current_round >= LeagueRules.main_season_end(career):
		return
	var county := career.managed_club
	for club in CountyClubs.of_county(career, county):
		var mood := int(club.goodwill >= GOOD) - int(club.goodwill < BAD)
		for p in club.squad:
			if mood != 0 and p in county.squad:
				p.morale = clampi(p.morale + mood, 0, 100)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, county.id, "club terms"])
	if rng.randf() < _ASKS and not career.is_sacked:
		_ask(career, county, rng)


## A club wants its best fit county player for a match before the county's next one.
static func _ask(career: Career, county: ClubData, rng: RandomNumberGenerator) -> void:
	if LeagueRules.club_fixture(career, county, career.current_round + 1) == null:
		return   # with a free week, there would be nothing to choose
	var clubs := CountyClubs.of_county(career, county)
	var club := clubs[rng.randi() % clubs.size()]
	var best: PlayerData = null
	for p in club.squad:
		if p in county.squad and SquadLife.is_available(p) \
				and (best == null or SquadRules.natural_rating(p) > SquadRules.natural_rating(best)):
			best = p
	if best == null:
		return
	var request: Array = _REQUESTS[(career.current_round + career.season * 4) % _REQUESTS.size()]   # none twice in a row
	var m := Inbox.ask(career, Inbox.CLUB_REQUEST, request[0] % best.display_name,
			"%s\n\n%s has %d%% energy now, and would have about %d%% after it. Your terms with %s: %s." % [
			request[1] % [club.club_name, best.display_name], best.display_name, best.condition,
			maxi(best.condition - _ENERGY, 1), club.club_name, words(club).to_lower()],
			["Let them play for the club", "Keep them with the county"], 1)
	m.player_id = best.id
	m.club_id = club.id


## Returns false, having changed nothing, if the player isn't the manager's to send.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	var club := DecisionRules.club_by_id(career, m.club_id)
	var place := DecisionRules.place_of(career.managed_club, m.player_id)
	if club == null or place == -1:
		return false
	var p := career.managed_club.squad[place]
	if choice == 0:
		p.condition = maxi(p.condition - _ENERGY, 1)
		p.morale = mini(p.morale + _GLAD, 100)
		change(club, _LET_GO)
		m.text += "\n\n%s won't forget it. %s has %d%% energy left. If that is too little, change your line-up." % [
				club.club_name, p.display_name, p.condition]
	else:
		p.morale = maxi(p.morale + _SORE, 0)
		change(club, _REFUSED)
		m.text += "\n\n%s are not happy, and %s would have liked to go." % [club.club_name, p.display_name]
	return true


## A club got no answer.
static func ignored(career: Career, m: InboxMessage) -> void:
	var club := DecisionRules.club_by_id(career, m.club_id)
	if club != null:
		change(club, _IGNORED)


## A year on, much is forgiven and much forgotten.
static func new_season(club: ClubData) -> void:
	club.goodwill = roundi(lerpf(club.goodwill, START, 0.4))
