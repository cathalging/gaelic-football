class_name PlayerCareerFactory
extends RefCounted
## PlayerCareerFactory — starts a Player Career: the professional world with one more player in
## it, who is the person's. Deterministic, as CareerFactory is.

const START_AGE := 18
const START_RATING := 55
## How much better than that they could get, before a good match is played.
const _START_PROMISE := 15
## A club whose team is rated at most this much higher gives a new goalkeeper a real chance.
const _FIGHTS_WITHIN := 5
const LONGEST_NAME := 14
const _CONTRACT := 2            ## seasons after the first
const _START_SAVINGS := 1000

## Kinds of player for each position: a name, what they are like, and what they are better and
## worse at than others in their place.
const KINDS := {
	"DEF": [
		["Stopper", "Wins the ball and never lets it go by.", {"tackling": 7, "pace": -5, "passing": -3}],
		["Attacking back", "Quick, and loves to carry it up the field.", {"pace": 6, "passing": 5, "shooting": 8, "tackling": -6}],
		["Man-marker", "Runs all day, and is always there.", {"stamina": 9, "tackling": 1, "shooting": -5, "passing": -3}],
	],
	"MID": [
		["Engine", "Covers every blade of grass.", {"stamina": 8, "pace": 3, "shooting": -7, "passing": -3}],
		["Playmaker", "Sees a pass that nobody else does.", {"passing": 9, "stamina": -4, "tackling": -7}],
		["Ball-winner", "Lives for a tackle and a high catch.", {"tackling": 12, "stamina": 2, "shooting": -10, "passing": -3}],
	],
	"FWD": [
		["Finisher", "Give them half a chance and it's over the bar.", {"shooting": 6, "pace": -6, "passing": -5}],
		["Speedster", "Gone before the back has turned.", {"pace": 9, "shooting": -5, "stamina": 3}],
		["Provider", "Sets up as many as they score.", {"passing": 11, "shooting": -3, "pace": -1}],
	],
	"GK": [
		["Shot-stopper", "Keeps out shots that nobody else would.", {"tackling": 8, "passing": -7, "pace": 1}],
		["Kickout artist", "Lands a kickout on a team-mate's chest.", {"passing": 9, "tackling": -7, "pace": -1}],
		["Place-kicker", "Comes up the field for the 45s and the long frees.", {"shooting": 30, "tackling": -3, "passing": -1, "pace": -3}],
	],
}
## New ones go at the end, as forms name them by number.
const POSITIONS: Array[String] = ["DEF", "MID", "FWD", "GK"]


## A new Player Career at the named club. `kind` is a place in KINDS for the position, and
## `province` one of SeriesRules.PROVINCES for an Irish player, or "" for any.
static func create(club_name: String, career_seed: int, first_name: String, surname: String,
		nationality: String, position: String, kind: int, look: LookData, province: String = "") -> Career:
	var career := CareerFactory.create(club_name, career_seed, Career.PRO)
	var club := career.managed_club
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career_seed, "my player"])
	# CareerFactory left the club's tactics for a manager to choose, and there isn't one.
	CareerFactory.give_style(club, rng)
	CareerFactory.give_formation(club, career_seed)

	SeriesRules.start_season(career)
	var player := new_player(first_name, surname, nationality, position, kind, look)
	if position == "GK":
		_open_goal(club)
	_settle(career, player, province)
	career.save_name = career.controlled_player.display_name
	return career


## At a club where a new player was told to expect some football, the goalkeepers already there are no
## better than a beginner, or there would be none until one of them left.
static func _open_goal(club: ClubData) -> void:
	var gap := SquadRules.team_rating(club) - START_RATING
	if gap > _FIGHTS_WITHIN:
		return
	for p in club.squad:
		if p.position == "GK" and SquadRules.natural_rating(p) > START_RATING + mini(gap, 0):
			PlayerFactory.bring_to(p, START_RATING + mini(gap, 0))


## Another person joins a Player Career, with a new player at a club. Returns their seat, or -1,
## having changed nothing, if there is no room.
static func join(career: Career, club: ClubData, player: PlayerData, province: String = "") -> int:
	if problem(career, club) != "":
		return -1
	var person := ManagerData.new()
	person.club = club
	career.managers.append(person)
	var now := career.seat
	career.seat = career.managers.size() - 1
	_settle(career, player, province)
	career.seat = now
	return career.managers.size() - 1


## Why nobody new can join at a club, or "" if they can. No club asks only about the career.
static func problem(career: Career, club: ClubData = null) -> String:
	if not career.is_player_career():
		return "This is a Manager Career."
	if career.managers.size() >= Managers.MOST:
		return "This career has as many people as it can take."
	if LeagueRules.is_season_over(career):
		return "Somebody new can join once the next season has started."
	if club != null and not has_room(club):
		return "%s have no room for another player." % club.club_name
	return ""


static func has_room(club: ClubData) -> bool:
	return club.squad.size() < TransferRules.MOST_PLAYERS


## Give the person in the seat this player, at their club.
static func _settle(career: Career, p: PlayerData, province: String) -> void:
	var club := career.managed_club
	p.id = career.next_player_id
	career.next_player_id += 1
	p.jump = PlayerFactory.jump_of(p.id)
	ContractRules.sign_player(p, PlayerMarket.fair_wage(p), career.season + _CONTRACT)
	club.squad.append(p)
	career.controlled_player = p
	career.player_life = PlayerLifeData.new()
	career.player_life.savings = _START_SAVINGS
	career.player_life.province = province
	PlayerDeals.cover_in_goal(career)
	SquadRules.pick_best(club)
	PlayerCircle.settle(career)
	Inbox.post(career, Inbox.NEWS, "Welcome to %s" % club.club_name,
			"You have signed your first contract: %s a week until %d.\n\n%s Play well and the manager will trust you with more. Good matches also raise how good you can become, and training gets you there.\n\nPlan how you train and rest on the Your week screen. It carries on from week to week until you change it." % [
			PlayerMarket.money_text(p.wage), p.contract_until, PlayerLife.selection_text(career)], People.MANAGER)
	PlayerStory.remember(career, "Joined %s" % club.club_name, "Your first contract.")
	Ambitions.ask(career)


## The player alone, with no club.
static func new_player(first_name: String, surname: String, nationality: String, position: String,
		kind: int, look: LookData) -> PlayerData:
	var p := PlayerData.new()
	p.display_name = "%s %s" % [tidy_name(first_name), tidy_name(surname)]
	p.nationality = nationality
	p.position = position
	p.age = START_AGE
	p.look = look
	var bias: Dictionary = PlayerFactory.ROLE_BIAS[position]
	var strengths: Dictionary = KINDS[position][kind][2]
	for attribute in PlayerFactory.ATTRIBUTES:
		p.set(attribute, 50 + int(bias.get(attribute, 0)) + int(strengths.get(attribute, 0)))
	var shift := START_RATING - SquadRules.natural_rating(p)
	for attribute in PlayerFactory.ATTRIBUTES:
		p.set(attribute, clampi(int(p.get(attribute)) + shift, 1, 99))
	p.potential = START_RATING + _START_PROMISE
	p.season_start_rating = SquadRules.natural_rating(p)
	return p


## A first name or a surname, as one word: screens show the last word of a name alone.
static func tidy_name(name: String) -> String:
	return "-".join(name.strip_edges().split(" ", false)).left(LONGEST_NAME)
