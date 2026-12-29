class_name PlayerDeals
extends RefCounted
## PlayerDeals — contracts, transfers and loans from the player's side of the table, in a
## Player Career. Clubs come to the player as messages, and answering one signs it.
##
## Prices, wages and who can afford whom are the same rules as for managers (TransferRules,
## ContractRules and Finance).

## Weeks in which a club offers a new contract to a player whose contract ends this season.
const _RENEWAL_WEEKS: Array[int] = [4, 9, 15]
## A club won't keep a player its manager thinks less of than this.
const _KEEPS_FROM := 28
## A player who has outgrown their wage by this much, and is trusted, is offered a better one.
const _OUTGROWN := 1.7
const _OUTGROWN_TRUST := 60
const _LAST_LOOK := 17          ## no offers of a better wage after this week

## Chance of a bid in a week of a window: for anyone, and what each reason adds.
const _BID := 0.16
const _BID_WANTS_MOVE := 0.40
const _BID_AGENT := 0.07        ## for each level
const _BID_FAME := 0.0025       ## for each point
## How far below a club's weakest starter it will still take a chance on somebody.
const _GAMBLE := 3
## There is only one goalkeeper in a team, so nobody signs one to wait behind another …
const _GAMBLE_ON_KEEPER := -1
## … and one who doesn't play hears from other clubs more often, after this many weeks.
const _BID_IDLE_KEEPER := 0.25
const _IDLE_WEEKS := 3
const _COVER_BELOW := 6
const _MOST_CHOICES := 3
const _AGENT_WAGE := 0.04       ## for each level
const _MOST_OVER := 1.7         ## times the usual wage for a player this good
const _NEGOTIATED := 1.12
## A manager this fond of a player turns down all but a silly offer.
const _WONT_SELL := 78


# ── The player's standing with a club ──────────────────────────────────────────

## How much football a player of this rating can expect at a club, in a few words. `club` needs
## no squad: its strength is enough. "" if the club wouldn't take them.
static func prospects(rating: int, strength: int) -> String:
	var gap := strength - rating
	for step: Array in [[-3, "Their star player"], [1, "A certain starter"],
			[5, "In and out of the team"], [9, "Mostly on the bench"], [13, "One for the future"]]:
		if gap <= step[0]:
			return step[1]
	return ""


static func _prospects_at(career: Career, club: ClubData) -> String:
	var p := career.controlled_player
	var rating := SquadRules.natural_rating(p)
	if rating > ClubAI.weakest_starter(club, p.position):
		return "you would go straight into the team"
	return "you would have to fight for your place"


## True while the player has to pick a club before anything else can happen.
static func must_choose(career: Career) -> bool:
	return is_choosing(career.managers[career.seat])


static func is_choosing(person: ManagerData) -> bool:
	return person.player != null and person.inbox.any(func(m: InboxMessage) -> bool:
		return m.kind == Inbox.OUT_OF_CONTRACT and Inbox.can_answer(m))


# ── When clubs come calling ────────────────────────────────────────────────────

static func after_week(career: Career) -> void:
	var p := career.controlled_player
	var next_week := career.current_round + 1
	if p.loan_from != 0:
		return
	if TransferRules.is_window_open_in(next_week):
		_look_for_bids(career, "week")
	if not _has_offer(career):
		_offer_new_contract(career)


## A new season: home from a loan, and somewhere to play it. Call once squads are settled.
static func start_season(career: Career) -> void:
	var p := career.controlled_player
	var home := TransferRules.club_of(career, p.id)
	if home != career.managed_club:
		career.managed_club = home
		Inbox.post(career, Inbox.NEWS, "Back at %s" % home.club_name,
				"Your loan is over. The manager has had reports of how you got on.")
	career.player_life.talk_wait = 0
	PlayerCircle.start_season(career)
	cover_in_goal(career)
	if p.contract_until < career.season:
		_out_of_contract(career)
	else:
		_look_for_bids(career, "pre-season")
	Ambitions.ask(career)


static func _look_for_bids(career: Career, tick: String) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var own := career.managed_club
	var rng := _rng(career, "bids " + tick)
	var chance := _BID + life.helpers[PlayerLife.Helper.AGENT] * _BID_AGENT + life.fame * _BID_FAME
	chance += _BID_WANTS_MOVE if life.wants_move else 0.0
	chance += _BID_IDLE_KEEPER if p.position == "GK" and p.weeks_out >= _IDLE_WEEKS else 0.0
	if _has_offer(career) or rng.randf() >= chance or not TransferRules.can_spare(own, p):
		return
	var price := TransferRules.asking_price(career, p, own)
	var clubs := _clubs_for(career, price)
	if not life.wants_move:   # nobody who is happy listens to a smaller club
		clubs = clubs.filter(func(c: ClubData) -> bool: return c.reputation >= own.reputation - 1)
	if clubs.is_empty():
		return
	var buyer: ClubData = clubs[rng.randi_range(0, mini(clubs.size(), 6) - 1)]
	if p.trust >= _WONT_SELL and not life.wants_move and rng.randf() < 0.6:
		Inbox.post(career, Inbox.NEWS, "%s bid for you" % buyer.club_name,
				"%s offered %s for you, and %s turned it down. The manager won't hear of losing you.\n\nIf you want to go, you can ask to leave on the You screen." % [
				buyer.club_name, PlayerMarket.money_text(price), own.club_name], People.CHAIR)
		life.fame = mini(life.fame + 1, 100)
		return
	var wage := _wage_at(career, buyer, 3)
	var until := career.season + 2
	var m := Inbox.ask(career, Inbox.TRANSFER_OFFER, "%s want to sign you" % buyer.club_name,
			"%s have agreed a fee of %s with %s, so it is up to you.\n\n%s\n\nYou are on %s a week until %d now. The offer stands until the next match." % [
			buyer.club_name, PlayerMarket.money_text(price), own.club_name,
			_describe(career, buyer, wage, until), PlayerMarket.money_text(p.wage), p.contract_until],
			["Join %s" % buyer.club_name, "Ask for more", "Stay at %s" % own.club_name], 1, People.CHAIR)
	m.club_id = buyer.id
	m.amount = wage
	m.until = until
	m.player_id = p.id


## Clubs that would have the player and can pay for them, the biggest first.
static func _clubs_for(career: Career, price: int) -> Array[ClubData]:
	var p := career.controlled_player
	var rating := SquadRules.natural_rating(p)
	var out: Array[ClubData] = []
	for club in career.clubs:
		if club != career.managed_club and club.squad.size() < TransferRules.MOST_PLAYERS \
				and (price == 0 or price <= club.transfer_budget) \
				and p.position in SquadRules.line_up(club) \
				and rating >= ClubAI.weakest_starter(club, p.position) \
				- (_GAMBLE_ON_KEEPER if p.position == "GK" else _GAMBLE) \
				and ContractRules.is_interested(p, club, career.managed_club if price > 0 else null):
			out.append(club)
	out.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	return out


## What a club pays the player for a contract of so many seasons.
static func _wage_at(career: Career, club: ClubData, seasons: int) -> int:
	var p := career.controlled_player
	var life := career.player_life
	var home := career.managed_club
	var wage := ContractRules.wage_demand(career, p, club, seasons, home) \
			* (1.0 + life.helpers[PlayerLife.Helper.AGENT] * _AGENT_WAGE + life.fame * 0.002)
	if club == home:
		wage *= 0.85 + p.trust * 0.003
	# Clubs don't match an old wage for what a player used to be.
	wage = minf(wage, PlayerMarket.fair_wage(p) * _MOST_OVER)
	return maxi(PlayerMarket.rounded(wage), PlayerMarket.MIN_WAGE)


static func _describe(career: Career, club: ClubData, wage: int, until: int) -> String:
	return "%s play in the %s league, and their team is rated %d. They offer %s a week until %d, and %s. Their manager: %s." % [
			club.club_name, LeagueRules.league_of(career, club).league_name,
			SquadRules.team_rating(club), PlayerMarket.money_text(wage), until,
			_prospects_at(career, club), ClubManagers.character(career, club).to_lower()]


# ── The club they are at ───────────────────────────────────────────────────────

static func _offer_new_contract(career: Career) -> void:
	var p := career.controlled_player
	var club := career.managed_club
	var week := career.current_round
	var is_ending := p.contract_until == career.season
	var has_outgrown := p.trust >= _OUTGROWN_TRUST and week <= _LAST_LOOK and week % 3 == 0 \
			and PlayerMarket.fair_wage(p) > p.wage * _OUTGROWN and not _was_asked(career)
	if not has_outgrown and not (is_ending and week in _RENEWAL_WEEKS):
		return
	if p.trust < _KEEPS_FROM:
		if week == _RENEWAL_WEEKS[-1]:
			Inbox.post(career, Inbox.NEWS, "No new contract",
					"%s won't be keeping you when your contract runs out. Other clubs will be in touch at the end of the season." % club.club_name, People.CHAIR)
		return
	var until := career.season + (3 if p.age < 30 else 2)
	var wage := maxi(_wage_at(career, club, until - career.season), PlayerMarket.rounded(p.wage * 0.8))
	var m := Inbox.ask(career, Inbox.OWN_CONTRACT, "%s offer you a new contract" % club.club_name,
			"The club offers %s a week until %d. You are on %s until %d now.\n\nYou could hold out for more, but clubs don't always come back." % [
			PlayerMarket.money_text(wage), until, PlayerMarket.money_text(p.wage), p.contract_until],
			["Sign it", "Ask for more", "Turn it down"], 3, People.CHAIR)
	m.player_id = p.id
	m.club_id = club.id
	m.amount = wage
	m.until = until


## Whether the club has offered a contract this season already.
static func _was_asked(career: Career) -> bool:
	return career.inbox.any(func(m: InboxMessage) -> bool:
		return m.kind == Inbox.OWN_CONTRACT and m.season == career.season)


## The contract is up and nothing was signed. They pick from the clubs that want them before
## the season can go on, so nobody is ever left with nowhere to play.
static func _out_of_contract(career: Career) -> void:
	var p := career.controlled_player
	var own := career.managed_club
	var clubs := _clubs_for(career, 0)
	var picks: Array[ClubData] = []
	if p.trust >= _KEEPS_FROM:
		picks.append(own)
	var rng := _rng(career, "out of contract")
	var most := _MOST_CHOICES + int(career.player_life.helpers[PlayerLife.Helper.AGENT] > 0)
	clubs = clubs.slice(0, 9)
	while picks.size() < most and not clubs.is_empty():
		picks.append(clubs.pop_at(rng.randi_range(0, clubs.size() - 1)))
	if picks.is_empty():   # too good for some and not good enough for the rest
		picks.append(own)
	var lines: Array[String] = []
	var choices: Array[String] = []
	var ids: Array[int] = []
	for club in picks:
		lines.append(_describe(career, club, _wage_at(career, club, 2), career.season + 1))
		choices.append("Join %s" % club.club_name if club != own else "Stay at %s" % own.club_name)
		ids.append(club.id)
	var m := Inbox.ask(career, Inbox.OUT_OF_CONTRACT, "Your contract is up",
			"You are free to sign for anyone. These clubs want you:\n\n" + "\n\n".join(lines),
			choices, 99)
	m.club_ids = ids
	m.until = career.season + 1
	m.player_id = p.id


static func _has_offer(career: Career) -> bool:
	return career.inbox.any(func(m: InboxMessage) -> bool:
		return m.kind in [Inbox.TRANSFER_OFFER, Inbox.OWN_CONTRACT, Inbox.OUT_OF_CONTRACT] \
				and Inbox.can_answer(m))


# ── Answers ────────────────────────────────────────────────────────────────────

## Carry out the answer to one of the messages above. Returns false, having changed nothing, if
## it can't be done.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	match m.kind:
		Inbox.OUT_OF_CONTRACT:
			var club := DecisionRules.club_by_id(career, m.club_ids[choice])
			_sign(career, club, _wage_at(career, club, 2), m.until, 0)
		Inbox.OWN_CONTRACT:
			_answer_own_club(career, m, choice)
		Inbox.TRANSFER_OFFER:
			return _answer_transfer(career, m, choice)
	return true


static func _answer_own_club(career: Career, m: InboxMessage, choice: int) -> void:
	var p := career.controlled_player
	var wage := m.amount
	if choice == 1:
		if not _gives_way(career, m, p.trust - 50):
			m.text += "\n\nThey wouldn't go higher, and took the offer away."
			p.trust = maxi(p.trust - 4, 0)
			return
		wage = PlayerMarket.rounded(wage * _NEGOTIATED)
		m.text += "\n\nThey gave you %s a week in the end." % PlayerMarket.money_text(wage)
	elif choice == 2:
		p.trust = maxi(p.trust - 5, 0)
		return
	ContractRules.sign_player(p, wage, m.until)
	p.morale = mini(p.morale + 8, 100)
	p.trust = mini(p.trust + 3, 100)
	career.player_life.wants_move = false
	p.is_listed = false


static func _answer_transfer(career: Career, m: InboxMessage, choice: int) -> bool:
	if choice == 2:
		var p := career.controlled_player
		p.trust = mini(p.trust + 4, 100)
		career.player_life.wants_move = false
		p.is_listed = false
		m.text += "\n\nThe supporters are delighted that you stayed."
		return true
	var club := DecisionRules.club_by_id(career, m.club_id)
	if club == null or club.squad.size() >= TransferRules.MOST_PLAYERS \
			or not TransferRules.is_window_open(career):
		return false
	var wage := m.amount
	if choice == 1:
		if not _gives_way(career, m, 5):
			m.text += "\n\n%s looked elsewhere." % club.club_name
			return true
		wage = PlayerMarket.rounded(wage * _NEGOTIATED)
		m.text += "\n\nThey met your price."
	var price := TransferRules.asking_price(career, career.controlled_player, career.managed_club)
	_sign(career, club, wage, m.until, price)
	return true


## Whether they pay more when asked. `goodwill` in percent moves the odds from even.
static func _gives_way(career: Career, m: InboxMessage, goodwill: int) -> bool:
	var agent := career.player_life.helpers[PlayerLife.Helper.AGENT]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, m.id, "more money"])
	return rng.randf() < 0.45 + agent * 0.1 + goodwill * 0.005


## Sign for a club, moving there if it isn't theirs already.
static func _sign(career: Career, club: ClubData, wage: int, until: int, fee: int) -> void:
	var p := career.controlled_player
	var old := career.managed_club
	if club != old:
		TransferRules.move(career, p, old, club, fee)
		_arrive(career, club)
		SquadRules.pick_best(old)
	ContractRules.sign_player(p, wage, until)
	career.player_life.wants_move = false
	p.is_listed = false
	SquadRules.pick_best(club)
	if club != old:
		Inbox.post(career, Inbox.NEWS, "Welcome to %s" % club.club_name,
				"You have signed until %d for %s a week. %s\n\nThe club aims to %s.\n\n\"%s\"" % [until,
				PlayerMarket.money_text(wage), PlayerLife.selection_text(career),
				Finance.aim_text(club).to_lower(), ClubManagers.KINDS[ClubManagers.kind_of(career, club)][1]], People.MANAGER)


## Settle in at another club: the manager there has no opinion of them yet.
static func _arrive(career: Career, club: ClubData) -> void:
	Captaincy.give_up(career.managed_club, career.controlled_player)
	career.managed_club = club
	career.controlled_player.trust = 50
	cover_in_goal(career)
	PlayerCircle.catch_up(career)
	career.player_life.talk_wait = 0
	PlayerStory.remember(career, "Joined %s" % club.club_name, LeagueRules.league_of(career, club).league_name + ".")
	StoryLines.change_club(career.player_life)
	for m in career.inbox:   # matters for the old club
		if Inbox.can_answer(m) and m.kind != Inbox.AMBITION and not (m.kind == Inbox.STORY and m.event == career.player_life.story):
			m.weeks_left = 0


## See that a club has enough goalkeepers without the person's own, or it could never let them go: a
## youngster from the academy makes up the number.
static func cover_in_goal(career: Career) -> void:
	var p := career.controlled_player
	var club := career.managed_club
	if p.position != "GK" or club.squad.size() >= TransferRules.MOST_PLAYERS \
			or club.squad.filter(func(o: PlayerData) -> bool: return o.position == "GK").size() \
			> TransferRules.FEWEST_OF["GK"]:
		return
	var rng := _rng(career, "cover in goal")
	var young := PlayerFactory.make(career, club, "GK", PlayerGrowth.YOUTH_AGES.x + rng.randi() % 3,
			club.reputation - _COVER_BELOW, ProWorld.nationality_for(club, rng), rng)
	young.season_start_rating = SquadRules.natural_rating(young)
	ContractRules.sign_player(young, PlayerMarket.fair_wage(young), career.season + 2)
	club.squad.append(young)


# ── Going on loan ──────────────────────────────────────────────────────────────

## The club that would have them on loan now, or null.
static func loan_club(career: Career) -> ClubData:
	return LoanRules.best_club_for(career, career.controlled_player)


## Go on loan until the end of the season. Returns false, having changed nothing, if nobody
## will have them, or the manager needs them.
static func go_on_loan(career: Career) -> bool:
	var p := career.controlled_player
	var old := career.managed_club
	var club := loan_club(career)
	if club == null or old.squad.find(p) < SquadRules.STARTERS:
		return false
	LoanRules.lend(p, old, club)
	_arrive(career, club)
	p.trust = 55
	SquadRules.pick_best(club)
	Inbox.post(career, Inbox.NEWS, "On loan at %s" % club.club_name,
			"You will play for %s until the end of the season, and then go back to %s. %s" % [
			club.club_name, old.club_name, PlayerLife.selection_text(career)], People.MANAGER)
	return true


static func _rng(career: Career, purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerLife.seed_for(career, purpose)
	return rng
