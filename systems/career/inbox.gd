class_name Inbox
extends RefCounted
## Inbox — writes messages to the manager and carries out their answers. Messages live in
## Career.inbox, newest first, which is the one of the manager whose turn it is.

## Something that happened, with nothing to answer.
const NEWS := "news"
## A player wants to start more often. Answers: promise it, or refuse.
const WANTS_GAMES := "wants_games"
## Another club wants to buy a player. Answers: accept, ask for more, or turn it down.
const BID := "bid"
## Contracts are running out. Answers: offer everyone what they ask, or leave it to the manager.
const CONTRACTS := "contracts"
## Clubs want the manager. Answers: join one of them, or stay.
const JOB_OFFER := "job_offer"
## The manager has lost the job. Answers: the clubs that will have them.
const SACKED := "sacked"

## Clubs in the county want its manager for the autumn. Answers: the clubs, or none.
const AUTUMN_CLUB := "autumn_club"

## A club wants a county player back for a match. Answers: let them go, or keep them.
const CLUB_REQUEST := "club_request"

## A player has fallen out with the manager, or two with each other (see FallingOut). The answers are in
## InboxMessage.offers.
const AT_ODDS := "at_odds"
const FEUD := "feud"

# In a Player Career.
## Another club wants the player. Answers: join, ask for more, or stay.
const TRANSFER_OFFER := "transfer_offer"
## Their own club offers a contract. Answers: sign, ask for more, or turn it down.
const OWN_CONTRACT := "own_contract"
## Their contract is up. Answers: the clubs that want them. Nothing else can be done first.
const OUT_OF_CONTRACT := "out_of_contract"
## Life around the game (see PlayerEvents), with the answers of the event.
const LIFE := "life"

## A step of a longer story (see StoryLines), with the answers of the step.
const STORY := "story"

## What they want from the season (see Ambitions). Answers: three things to go for.
const AMBITION := "ambition"

## The manager wants them to be captain (see Captaincy). Answers: yes, or no.
const CAPTAIN := "captain"

## Who has been injured and who is fit again, all of a week's in one message.
const TEAM_NEWS := "team_news"

## Things that turn up in a manager's week and need an answer (see MailEvents).
const OFFICE := "office"
## The assistant's look at the next match. The answer lets them pick the team.
const BRIEFING := "briefing"

## The job of a player who writes.
const PLAYER := "Player"

const KEPT := 60   ## older messages are thrown away


## `job` is who writes: one of the jobs in People. A manager hears from the secretary if nobody else is named.
static func post(career: Career, kind: String, title: String, text: String, job: String = "") -> InboxMessage:
	var m := InboxMessage.new()
	m.id = career.next_message_id
	career.next_message_id += 1
	m.kind = kind
	m.season = career.season
	m.week = career.current_round
	m.day = career.current_day
	m.title = title
	m.text = text
	if job != "" or not career.is_player_career():
		_sign(career, m, job if job != "" else People.SECRETARY)
	career.inbox.push_front(m)
	if career.inbox.size() > KEPT:
		career.inbox.resize(KEPT)
	return m


static func _sign(career: Career, m: InboxMessage, job: String) -> void:
	var club: ClubData = null if job in [People.GAMES, People.PAPER] else career.managed_club
	m.sender = People.name_of(career, job, club)
	m.sender_job = job
	m.sender_club = club.id if club != null else 0


## Have a player write a message themselves.
static func sign_as_player(career: Career, m: InboxMessage, p: PlayerData) -> void:
	m.sender = p.display_name
	m.sender_job = PLAYER
	m.sender_club = career.managed_club.id
	m.sender_player = p.id
	m.player_id = p.id


## Tell the manager of a club something. Returns null, telling nobody, if no person runs it.
static func tell(career: Career, club: ClubData, title: String, text: String, job: String = "") -> InboxMessage:
	if not Managers.is_run_by_a_person(career, club):
		return null
	return Managers.as_manager_of(career, club, func() -> InboxMessage:
		return post(career, NEWS, title, text, job))


## Add to the week's team news of a club. Tells nobody if no person runs it.
static func team_news(career: Career, club: ClubData, title: String, text: String) -> void:
	var manager := Managers.of(career, club)
	if manager == null:
		return
	for m in manager.inbox:
		if m.kind == TEAM_NEWS and m.season == career.season and m.week == career.current_round:
			m.title = "Team news: %s" % ", ".join([m.title.trim_prefix("Team news: "), title])
			m.text += "\n\n" + text
			return
	var m := tell(career, club, title, text, People.PHYSIO)
	m.kind = TEAM_NEWS


## Tell every manager the same.
static func tell_everyone(career: Career, title: String, text: String, job: String = "") -> void:
	Managers.each_in_turn(career, func() -> void: post(career, NEWS, title, text, job))


## A message that asks for an answer within some weeks. Fill in who it is about.
static func ask(career: Career, kind: String, title: String, text: String,
		choices: Array[String], weeks: int, job: String = "") -> InboxMessage:
	var m := post(career, kind, title, text, job)
	m.choices = choices
	m.weeks_left = weeks
	return m


static func can_answer(m: InboxMessage) -> bool:
	return m.chosen == -1 and m.weeks_left > 0 and not m.choices.is_empty()


static func unread(career: Career) -> int:
	return career.inbox.filter(func(m: InboxMessage) -> bool: return not m.is_read).size()


static func by_id(career: Career, id: int) -> InboxMessage:
	for m in career.inbox:
		if m.id == id:
			return m
	return null


## Answer a message. Returns false, having changed nothing, if that can't be done.
static func answer(career: Career, id: int, choice: int) -> bool:
	var m := by_id(career, id)
	if m == null or not can_answer(m) or choice < 0 or choice >= m.choices.size():
		return false
	match m.kind:
		WANTS_GAMES:
			var place := DecisionRules.place_of(career.managed_club, m.player_id)
			if place == -1:
				return false
			SquadLife.answer_wants_games(career.managed_club.squad[place], choice == 0)
			if choice != 0:
				FallingOut.upset(career.managed_club.squad[place], FallingOut.Cause.REFUSED)
		AT_ODDS, FEUD:
			if not FallingOut.answer(career, m, choice):
				return false
		CONTRACTS:
			if choice == 0:
				m.text += "\n\n" + ContractRules.renew_all(career)
		JOB_OFFER, SACKED:
			if not JobRules.answer(career, m, choice):
				return false
		AUTUMN_CLUB:
			if not AutumnClub.answer(career, m, choice):
				return false
		CLUB_REQUEST:
			if not ClubTerms.answer(career, m, choice):
				return false
		TRANSFER_OFFER, OWN_CONTRACT, OUT_OF_CONTRACT:
			if not PlayerDeals.answer(career, m, choice):
				return false
		LIFE:
			if not PlayerEvents.answer(career, m, choice):
				return false
		STORY:
			if not StoryLines.answer(career, m, choice):
				return false
		AMBITION:
			if not Ambitions.answer(career, m, choice):
				return false
		CAPTAIN:
			if not Captaincy.answer(career, m, choice):
				return false
		OFFICE:
			if not Mail.answer(career, m, choice):
				return false
		BRIEFING:
			if choice == 0:
				SquadRules.pick_best(career.managed_club)
		BID:
			if not ClubAI.answer_bid(career, m, choice):
				return false
	m.chosen = choice
	m.is_read = true
	return true


## A week has gone by: unanswered messages run out.
static func after_week(career: Career) -> void:
	for m in career.inbox:
		if m.kind == CLUB_REQUEST and can_answer(m) and m.weeks_left == 1:
			ClubTerms.ignored(career, m)
		elif m.kind == WANTS_GAMES and can_answer(m) and m.weeks_left == 1:   # no answer is an answer
			var place := DecisionRules.place_of(career.managed_club, m.player_id)
			if place != -1:
				FallingOut.upset(career.managed_club.squad[place], FallingOut.Cause.REFUSED)
		m.weeks_left = maxi(m.weeks_left - 1, 0)
