class_name FallingOut
extends RefCounted
## FallingOut — players who fall out with their manager, or with each other. A row with the manager is never luck: it
## builds up in PlayerData.grievance from what they did, and fades with time and games. Two players can fall out over
## anything, more easily if they are hot-headed, losing or have nobody to look up to.
##
## It lowers morale and nothing else about a match, and only happens at clubs that people manage. All of it is
## forgotten when somebody changes club or manager, and over a summer.

## What a manager can do to upset somebody.
enum Cause { BENCH, PROMISE, REFUSED, HARSH, CAPTAINCY, MOVE, SIDES }

## What it is about, how much it upsets them (out of 100), and what they say when they have had enough.
const CAUSES: Array[Array] = [
	["being left out", 6, "I have sat on that bench long enough. I'm good enough to play, and you know it."],
	["a broken promise", 45, "You told me I would play. I told my family I would play. I don't know why I believed you."],
	["being told to earn a place", 15, "You told me to earn it. I have earned it, and I am still sitting there."],
	["something you said", 22, "I am playing the best football of my life, and you gave out to me. In front of people."],
	["losing the captaincy", 35, "You took the armband off me. I found out with everybody else."],
	["a move you turned down", 40, "That was my chance, and you never even asked me."],
	["whose side you took", 25, "You only listened to one side of it. It wasn't mine."],
]
## Where somebody stops speaking to the manager, and where it is over.
const _HAD_ENOUGH := 60
const _OVER := 20
## Sitting on the bench alone never gets further than this. They ask for games first (Inbox.WANTS_GAMES).
const _MOST_FROM_BENCH := 50
## From here a manager is warned.
const _FED_UP := 35
const _FADES := 3                  ## a week, while they get their games
const _FADES_PLAYING := 7
const _TAKES_IT: Dictionary[Nature.Kind, float] = {Nature.Kind.FIERY: 1.4, Nature.Kind.AMBITIOUS: 1.2,
		Nature.Kind.EASY_GOING: 0.6, Nature.Kind.PROFESSIONAL: 0.8}
## Points lower that morale settles: their own, and everybody's if it is one of the leaders.
const _OWN_MORALE := {true: 30, false: 15}   ## with the manager, and with a team-mate
const _LEADERS_MORALE := 4

## What a manager can do about it, kept in InboxMessage.offers.
enum Answer { SORRY, GAMES, FIRM, GO, SIT_DOWN, CAPTAIN, FIRST, SECOND, LEAVE }

# ── Two players ────────────────────────────────────────────────────────────────
const _CHANCE := 0.07              ## a week, on an ordinary one
const _BITTER := 70                ## out of 100, to begin with
const _COOLS := 6                  ## a week
const _WON_TOGETHER := 24
const _LOST_TOGETHER := 8
const _OVER_WHAT: Array[String] = ["a late tackle at training", "a joke that went too far", "a lift home that never came",
		"who should be taking the frees", "something one of them said in a group chat", "a borrowed car and a new dent"]
## How likely each is to be the one who starts it, where most are 2.
const _STARTS_IT: Dictionary[Nature.Kind, int] = {Nature.Kind.FIERY: 7, Nature.Kind.AMBITIOUS: 3, Nature.Kind.EASY_GOING: 1,
		Nature.Kind.PROFESSIONAL: 1, Nature.Kind.QUIET: 1}


# ── What it does ───────────────────────────────────────────────────────────────

## The manager has done something a player minds.
static func upset(p: PlayerData, cause: Cause) -> void:
	if cause == Cause.BENCH and (p.is_at_odds or p.grievance >= _MOST_FROM_BENCH):
		return
	p.grievance = mini(p.grievance + roundi(CAUSES[cause][1] * _TAKES_IT.get(Nature.of(p), 1.0)),
			_MOST_FROM_BENCH if cause == Cause.BENCH else 100)
	if cause != Cause.BENCH or p.grievance_over == 0 or p.grievance < _FED_UP:
		p.grievance_over = cause + 1


static func soothe(p: PlayerData, by: int) -> void:
	p.grievance = maxi(p.grievance - by, 0)


## Points a player's own morale settles lower by.
static func weighs_on(p: PlayerData) -> int:
	return (_OWN_MORALE[true] if p.is_at_odds else 0) + (_OWN_MORALE[false] if p.feud != 0 else 0)


## Points everybody's morale settles lower by, as some of the rest take the side of a leader.
static func splits(career: Career, club: ClubData) -> int:
	if not club.squad.any(func(p: PlayerData) -> bool: return p.is_at_odds):
		return 0
	return _LEADERS_MORALE if DressingRoom.leaders(career, club).any(
			func(p: PlayerData) -> bool: return p.is_at_odds) else 0


## Forget everything about somebody who leaves a squad.
static func forget(club: ClubData, p: PlayerData) -> void:
	_forget(p)
	for other in club.squad:
		if other.feud == p.id:
			_end_feud(other)


## The manager has gone, or a summer has passed.
static func forget_all(squad: Array[PlayerData]) -> void:
	for p in squad:
		_forget(p)


static func _forget(p: PlayerData) -> void:
	p.grievance = 0
	p.grievance_over = 0
	p.is_at_odds = false
	_end_feud(p)


static func _end_feud(p: PlayerData) -> void:
	p.feud = 0
	p.feud_left = 0


## Who a player isn't speaking to in the squad, or null.
static func rival_of(club: ClubData, p: PlayerData) -> PlayerData:
	var place := DecisionRules.place_of(club, p.feud) if p.feud != 0 else -1
	return club.squad[place] if place != -1 else null


# ── In words ───────────────────────────────────────────────────────────────────

## How things are with one player, or "" if there is nothing to say.
static func about(club: ClubData, p: PlayerData) -> String:
	var parts: Array[String] = []
	if p.is_at_odds:
		parts.append("Not speaking to you, over %s. Starting matches and a kind word help." % _over(p))
	elif p.grievance >= _FED_UP:
		parts.append("Getting fed up with you, over %s." % _over(p))
	var rival := rival_of(club, p)
	if rival != null:
		parts.append("Not speaking to %s." % rival.display_name)
	return " ".join(parts)


## Everything that is wrong in a squad, or "".
static func summary(club: ClubData) -> String:
	var parts: Array[String] = []
	var fed_up: Array[String] = []
	for p in club.squad:
		if p.is_at_odds:
			parts.append("%s isn't speaking to you." % p.display_name)
		elif p.grievance >= _FED_UP:
			fed_up.append(p.display_name)
		var rival := rival_of(club, p)
		if rival != null and p.id < rival.id:
			parts.append("%s and %s aren't speaking." % [p.display_name, rival.display_name])
	if not fed_up.is_empty():
		parts.append("Getting fed up with you: %s." % Managers.names_text(fed_up))
	return " ".join(parts)


static func _over(p: PlayerData) -> String:
	return CAUSES[maxi(p.grievance_over - 1, 0)][0]


## What to call two players: surnames, unless they share one.
static func _short(a: PlayerData, b: PlayerData) -> Array[String]:
	if _surname(a) == _surname(b):
		return [a.display_name, b.display_name]
	return [_surname(a), _surname(b)]


static func _pair(a: PlayerData, b: PlayerData) -> String:
	return "%s and %s" % _short(a, b)


static func _surname(p: PlayerData) -> String:
	return p.display_name.get_slice(" ", 1)


# ── The week ───────────────────────────────────────────────────────────────────

## For the manager whose turn it is, when the week's results are in and the team is still the one that played.
static func after_week(career: Career) -> void:
	if ClubChampionship.is_on(career):
		return   # the county has gone home until next season
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	var outcome := LeagueRules.outcome(f, club) if f != null and f.played else 0
	var team := club.squad.slice(0, SquadRules.STARTERS) if f != null and f.played else []
	_with_the_manager(career, club, team)
	_between_players(career, club, team, outcome)


static func _with_the_manager(career: Career, club: ClubData, team: Array) -> void:
	var has_heard := false
	for p in club.squad:
		if p.grievance == 0:
			continue
		if p.weeks_out == 0 or p.is_at_odds:
			soothe(p, _FADES_PLAYING if p in team else _FADES)
		if p.is_at_odds and p.grievance <= _OVER:
			p.is_at_odds = false
			p.morale = mini(p.morale + 8, 100)
			var m := Inbox.post(career, Inbox.NEWS, "Let's leave it at that",
					"I said some things, and so did you. I'd sooner play football than fight about it.\n\n%s is speaking to you again." % p.display_name)
			Inbox.sign_as_player(career, m, p)
		elif not p.is_at_odds and p.grievance >= _HAD_ENOUGH and not has_heard:
			has_heard = true   # the others wait a week
			_fall_out(career, club, p)


static func _fall_out(career: Career, club: ClubData, p: PlayerData) -> void:
	p.is_at_odds = true
	var text: String = CAUSES[maxi(p.grievance_over - 1, 0)][2]
	text += "\n\n%s has stopped speaking to you.%s%s" % [p.display_name,
			" The others look up to them, and some are taking their side." if p in DressingRoom.leaders(career, club) else "",
			" There will be no new contract until it is sorted out." if career.world == Career.PRO else ""]
	var choices: Array[String] = ["Say you got it wrong"]
	var offers: Array[int] = [Answer.SORRY]
	if p.grievance_over - 1 in [Cause.BENCH, Cause.PROMISE, Cause.REFUSED] and p.promise_weeks == 0:
		choices.append("Promise %d starts in %d matches" % [SquadLife.PROMISE_STARTS, SquadLife.PROMISE_WEEKS])
		offers.append(Answer.GAMES)
	choices.append("Stand by it")
	offers.append(Answer.FIRM)
	if career.world == Career.PRO and p.loan_from == 0 and p.next_club == 0 and not p.is_listed:
		choices.append("Put them up for sale")
		offers.append(Answer.GO)
	var m := Inbox.ask(career, Inbox.AT_ODDS, "%s has had enough" % p.display_name, text, choices, 2)
	Inbox.sign_as_player(career, m, p)
	m.offers = offers


static func _between_players(career: Career, club: ClubData, team: Array, outcome: int) -> void:
	var is_one_on := false
	var captain := DressingRoom.captain(club) if DressingRoom.captain_place(club) != -1 else null
	var suits := DressingRoom.suits(career, club, captain) if captain != null else DressingRoom.Suits.NO
	for p in club.squad:
		var rival := rival_of(club, p)
		if rival == null or p.id > rival.id:
			continue
		is_one_on = true
		var by := _COOLS + (3 * suits if captain not in [null, p, rival] else 0)
		if p in team and rival in team:
			by += _WON_TOGETHER if outcome > 0 else -_COOLS - _LOST_TOGETHER if outcome < 0 else 0
		if _cool(p, rival, by):
			Inbox.post(career, Inbox.NEWS, "%s have made up" % _pair(p, rival),
					"%s Nobody saw how it happened, but they arrived at training together, and it is all forgotten." % (
					"Winning helps." if outcome > 0 and p in team and rival in team else "It couldn't go on for ever."), People.ASSISTANT)
	if is_one_on or team.is_empty() or LeagueRules.is_season_over(career):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, club.id, "falling out"])
	var chance: float = _CHANCE * [1.6, 1.0, 0.5][outcome + 1] * [1.0, 0.8, 0.5][suits]
	if rng.randf() < chance:
		_start_feud(career, club, team, outcome, rng)


## Let some of it go. Returns true if that was the end of it.
static func _cool(a: PlayerData, b: PlayerData, by: int) -> bool:
	a.feud_left = clampi(a.feud_left - by, 0, 100)
	b.feud_left = a.feud_left
	if a.feud_left > 0:
		return false
	for p: PlayerData in [a, b]:
		_end_feud(p)
		p.morale = mini(p.morale + 5, 100)
	return true


static func _start_feud(career: Career, club: ClubData, team: Array, outcome: int, rng: RandomNumberGenerator) -> void:
	var first := _starter_of_it(team, rng)
	var others := club.squad.filter(func(p: PlayerData) -> bool:
		return p != first and p.teacher != first.id and first.teacher != p.id and SquadLife.is_available(p) \
				and (p in team or p.position == first.position))
	if others.is_empty():
		return
	var second: PlayerData = others[rng.randi_range(0, others.size() - 1)]
	first.feud = second.id
	second.feud = first.id
	first.feud_left = _BITTER
	second.feud_left = _BITTER
	var over := "who gets the jersey" if second not in team else "whose fault the defeat was" if outcome < 0 and rng.randf() < 0.6 \
			else _OVER_WHAT[rng.randi_range(0, _OVER_WHAT.size() - 1)]
	var choices: Array[String] = ["Sit them down together"]
	var offers: Array[int] = [Answer.SIT_DOWN]
	var captain := DressingRoom.captain(club)
	if captain not in [null, first, second]:
		choices.append("Ask %s to sort it out" % captain.display_name)
		offers.append(Answer.CAPTAIN)
	choices.append_array(["Take %s's side" % first.display_name, "Take %s's side" % second.display_name, "Leave them to it"])
	offers.append_array([Answer.FIRST, Answer.SECOND, Answer.LEAVE])
	var m := Inbox.ask(career, Inbox.FEUD, "%s aren't speaking" % _pair(first, second),
			"%s and %s have fallen out over %s. It is getting everybody down, and those two the most.\n\nIt will blow over in time. Winning a match side by side would do it sooner, and losing one would make it worse. Or do you want to step in?" % [
			first.display_name, second.display_name, over], choices, 2, People.ASSISTANT)
	m.player_id = first.id
	m.amount = second.id
	m.offers = offers


static func _starter_of_it(team: Array, rng: RandomNumberGenerator) -> PlayerData:
	var weights := team.map(func(p: PlayerData) -> int: return _STARTS_IT.get(Nature.of(p), 2))
	var at := rng.randi_range(0, weights.reduce(func(a: int, b: int) -> int: return a + b) - 1)
	for i in team.size():
		at -= weights[i]
		if at < 0:
			return team[i]
	return team[0]


# ── What the manager does about it ─────────────────────────────────────────────

## Carry out an answer. Returns false, having changed nothing, if it can no longer be done.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	var club := career.managed_club
	var place := DecisionRules.place_of(club, m.player_id)
	if place == -1 or choice >= m.offers.size():
		return false
	var p := club.squad[place]
	var what := ""
	if m.kind == Inbox.AT_ODDS:
		if not p.is_at_odds:
			return false
		what = _answer_player(career, club, p, m.offers[choice])
	else:
		var other := rival_of(club, p)
		if other == null or other.id != m.amount:
			return false
		what = _answer_both(career, club, p, other, m.offers[choice])
	m.text += "\n\n" + what
	return true


static func _answer_player(career: Career, club: ClubData, p: PlayerData, what: int) -> String:
	var is_leader := p in DressingRoom.leaders(career, club)
	match what:
		Answer.SORRY:
			soothe(p, 35)
			p.morale = mini(p.morale + 8, 100)
			_everybody(club, 1 if is_leader else -2)
			return "%s shook your hand, and it should be forgotten soon. %s" % [_surname(p),
					"The others were glad to see it: squad morale +1." if is_leader \
					else "Some of the others wonder who is in charge: squad morale -2."]
		Answer.GAMES:
			soothe(p, 30)
			SquadLife.answer_wants_games(p, true)
			return "%s will hold you to that." % _surname(p)
		Answer.GO:
			soothe(p, 20)
			p.is_listed = true
			return "%s cleared out the locker that evening. Other clubs have been told, and you can take it back on the Squad screen." % _surname(p)
	p.grievance = mini(p.grievance + 10, 100)
	_everybody(club, -2 if is_leader else 2)
	return "%s walked out. %s" % [_surname(p), "The others didn't like it: squad morale -2." if is_leader \
			else "The others know where they stand now: squad morale +2."]


static func _answer_both(career: Career, club: ClubData, a: PlayerData, b: PlayerData, what: int) -> String:
	match what:
		Answer.SIT_DOWN:
			var is_hot := Nature.Kind.FIERY in [Nature.of(a), Nature.of(b)]
			return _after(a, b, 10 if is_hot else 35, "You could hear the shouting from the car park. One of them is no good at sitting down." \
					if is_hot else "They talked for an hour. It was stiff, but it was talking.")
		Answer.CAPTAIN:
			var captain := DressingRoom.captain(club)
			var suits := DressingRoom.suits(career, club, captain) if captain != null else DressingRoom.Suits.NO
			return _after(a, b, [5, 30, 50][suits], ["They told the captain to mind their own business.",
					"The captain had a word with each of them. It helped.",
					"The captain said about ten words, and that was nearly the end of it."][suits])
		Answer.LEAVE:
			for p: PlayerData in [a, b]:
				p.form = mini(p.form + 4, 100)
			return "They are trying to outdo each other at training: form +4 for both. They still aren't speaking."
	var backed := a if what == Answer.FIRST else b
	var other := b if backed == a else a
	backed.morale = mini(backed.morale + 6, 100)
	upset(other, Cause.SIDES)
	return _after(a, b, 40, "%s is delighted with you: morale +6. %s isn't, and won't forget it quickly." % _short(backed, other))


static func _after(a: PlayerData, b: PlayerData, by: int, text: String) -> String:
	_cool(a, b, by)
	return text


static func _everybody(club: ClubData, by: int) -> void:
	for p in club.squad:
		p.morale = clampi(p.morale + by, 0, 100)


# ── At the other clubs ─────────────────────────────────────────────────────────

const _UNSETTLED := 2              ## anywhere in the world, and one more within reach of each manager
const _WITHIN_REACH := Vector2i(1, 8)


## Before a transfer window: a few good players elsewhere have fallen out with their managers, are for sale for less
## than usual, and everybody hears of it.
static func unsettle(career: Career) -> void:
	if career.world != Career.PRO or career.is_player_career():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "unsettled"])
	var able: Array[Array] = []   # player and club
	for club in career.clubs:
		if Managers.is_run_by_a_person(career, club):
			continue
		for p in club.squad.slice(0, SquadRules.STARTERS):
			if p.age in range(20, 30) and not p.is_listed and p.joined_season != career.season and SquadLife.is_available(p) \
					and TransferRules.can_spare(club, p):
				able.append([p, club])
	var out: Array[Array] = []
	Managers.each_in_turn(career, func() -> void:
		var own := SquadRules.team_rating(career.managed_club)
		var near := able.filter(func(row: Array) -> bool:
			var better := SquadRules.natural_rating(row[0]) - own
			return better >= _WITHIN_REACH.x and better <= _WITHIN_REACH.y and row not in out)
		if not near.is_empty():
			out.append(near[rng.randi_range(0, near.size() - 1)]))
	for i in _UNSETTLED:
		var rest := able.filter(func(row: Array) -> bool: return row not in out)
		if not rest.is_empty():
			out.append(rest[rng.randi_range(0, rest.size() - 1)])
	if out.is_empty():
		return
	for row in out:
		(row[0] as PlayerData).is_listed = true
		(row[0] as PlayerData).morale = maxi(row[0].morale - 20, 0)
	Managers.each_in_turn(career, _tell_of.bind(career, out))


static func _tell_of(career: Career, unsettled: Array[Array]) -> void:
	if career.is_sacked:
		return
	var lines: Array[String] = []
	for row in unsettled:
		var p: PlayerData = row[0]
		lines.append("%s of %s, %s, %d, rated %s" % [p.display_name, row[1].club_name, PlayerWords.ROLE_NAMES[p.position].to_lower(),
				p.age, Scouting.range_text(Scouting.rating(career, p, row[1]))])
	Inbox.post(career, Inbox.NEWS, "%s wants out" % unsettled[0][0].display_name,
			"These have fallen out with their managers, and their clubs would let them go for less than they are worth:\n\n%s\n\nYou will find them on the Transfers screen." % "\n".join(lines), People.PAPER)
