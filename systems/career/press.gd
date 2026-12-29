class_name Press
extends RefCounted
## Press — interviews with the manager whose turn it is. Before some matches a reporter wants a word.
## Each answer changes something at once and makes a headline. Whoever doesn't turn up sends their
## assistant, which the press doesn't like.
##
## The questions are data, in PressQuestions. Interviews are booked when a week ends, with chance that comes
## from the career alone, and answered by decisions.

const Effect := PressQuestions.Effect
const About := PressQuestions.About

const OUTLETS: Array[String] = ["The Sideline", "Throw-In FM", "The Square Ball", "The Midweek Gael",
		"Extra Time Radio", "The Dugout Podcast"]
const START_STANDING := 50
## The chance of an interview in a week when nothing much is happening.
const _QUIET_WEEK := 0.35
## A question isn't asked again until this many others have been.
const _NOT_AGAIN := 15
const _NO_SHOW := -4
const CUTTINGS_KEPT := 12
## A win or a defeat by this many is a big one, and one by this few a close one.
const BIG := 12
const _CLOSE := 3
const RUN := 3
## Rating points that make a team stronger or weaker on paper.
const _GAP := 4
## What keeping a promise to win does, and breaking one costs.
const _PLEDGE_KEPT := {Effect.SQUAD: 4, Effect.BOARD: 3, Effect.PRESS: 3}
const _PLEDGE_BROKEN := {Effect.SQUAD: -3, Effect.BOARD: -5, Effect.PRESS: -2}


# ── Booking ────────────────────────────────────────────────────────────────────

## Settle what was said before the week's match, and see who wants a word before the next. Call when the career
## has moved on to the new week.
static func new_week(career: Career) -> void:
	var manager := career.managers[career.seat]
	if manager.has_pledged:
		_settle_pledge(career)
	if manager.interview != null:   # the assistant went instead
		_change_standing(manager, _NO_SHOW)
		manager.interview = null
	if career.is_sacked or LeagueRules.is_season_over(career) or Delegation.is_left(manager, Delegation.Task.PRESS) \
			or LeagueRules.club_fixture(career, career.managed_club, career.current_round) == null:
		return
	if _is_big_week(career) or _rng(career).randf() < _QUIET_WEEK:
		book(career)


## Ask the manager for an interview this week.
static func book(career: Career) -> void:
	var rng := _rng(career)
	rng.randf()
	var manager := career.managers[career.seat]
	var interview := PressInterview.new()
	interview.outlet = OUTLETS[rng.randi_range(0, OUTLETS.size() - 1)]
	interview.journalist = People.name_of(career, interview.outlet)
	for about: int in About.values():
		var possible: Array[Array] = []   # question, player and club
		var special: Array[Array] = []    # the same, for those that only fit now and then
		for key: String in PressQuestions.for_career(career):
			var row := PressQuestions.row(key)
			if row[0] != about or (key in manager.asked and row[1] != "first_day"):
				continue
			var subject := _subject(career, row[1], rng)
			if subject.is_empty():
				continue
			(possible if row[1] in ["any", "next", "won", "lost"] else special).append([key] + subject)
		var firsts := special.filter(func(s: Array) -> bool: return PressQuestions.row(s[0])[1] in ["first_day", "home"])
		if matches_in_charge(career) == 0 and not firsts.is_empty():
			special = firsts
		# What only fits today is asked first.
		var pool := special if not special.is_empty() and (possible.is_empty() \
				or matches_in_charge(career) == 0 or rng.randf() < 0.75) else possible
		if pool.is_empty():
			continue
		var question: Array = pool[rng.randi_range(0, pool.size() - 1)]
		interview.questions.append(question[0])
		interview.player_ids.append(question[1])
		interview.club_ids.append(question[2])
		manager.asked.push_front(question[0])
	if manager.asked.size() > _NOT_AGAIN:
		manager.asked.resize(_NOT_AGAIN)
	if not interview.questions.is_empty():
		manager.interview = interview


static func _is_big_week(career: Career) -> bool:
	var f := LeagueRules.club_fixture(career, career.managed_club, career.current_round)
	return career.current_round == 1 or f.is_final or f.cup != "" or Derbies.are_rivals(f.home, f.away) \
			or absi(run_of_results(career)) == RUN or absi(last_margin(career)) >= BIG


## Whether a question fits now: the player and the club it is about, or nothing if it doesn't.
static func _subject(career: Career, when: String, rng: RandomNumberGenerator) -> Array:
	var club := career.managed_club
	var last := last_match(career)
	var next := LeagueRules.club_fixture(career, club, career.current_round)
	var last_rival := other_side(last, club)
	var rival := other_side(next, club)
	var margin := last_margin(career)
	var last_won := LeagueRules.outcome(last, club) if last != null else 0
	var player: PlayerData = null
	var about := rival
	var is_so := true
	match when:
		"won", "won_big", "won_star", "lost", "lost_big", "lost_close", "drew", "win_run", "loss_run":
			about = last_rival
			is_so = last != null
	if not is_so:
		return []
	match when:
		"won":           is_so = last_won > 0
		"won_big":       is_so = last_won > 0 and margin >= BIG
		"won_star":
			player = best_in(last, club)
			is_so = last_won > 0 and player != null
		"lost":          is_so = last_won < 0
		"lost_big":      is_so = last_won < 0 and margin <= -BIG
		"lost_close":    is_so = last_won < 0 and margin >= -_CLOSE
		"drew":          is_so = last_won == 0
		"win_run":       is_so = run_of_results(career) >= RUN
		"loss_run":      is_so = run_of_results(career) <= -RUN
		"next_strong":   is_so = SquadRules.team_rating(rival) >= SquadRules.team_rating(club) + _GAP
		"next_weak":     is_so = SquadRules.team_rating(rival) <= SquadRules.team_rating(club) - _GAP
		"next_cup":      is_so = next.cup != "" or next.division == 0
		"next_final":    is_so = next.is_final and next.competition.to_lower().ends_with("final") \
				and not next.competition.to_lower().ends_with("-final")
		"first_day":     is_so = matches_in_charge(career) == 0
		"home":
			var profile := career.managers[career.seat].profile
			is_so = profile != null and profile.home == club.club_name
		"top":           is_so = career.current_round > 4 and next.division != 0 and LeagueRules.position_of(career, club) == 1
		"bottom":
			is_so = career.current_round > 4 and next.division != 0 and LeagueRules.league_of(career, club).below != 0 \
					and LeagueRules.position_of(career, club) > LeagueRules.clubs_in(career, club.division).size() - 2
		"board_worried": is_so = club.county_id == 0 and club.board_confidence < Finance.WORRIED + 10 and career.can_be_sacked
		"window":        is_so = career.world == Career.PRO and TransferRules.is_window_open(career)
		"star", "youngster", "left_out", "out_of_form", "injury", "veteran":
			player = player_who(career, when, rng)
			is_so = player != null
	return [player.id if player != null else 0, about.id if about != null else 0] if is_so else []


static func player_who(career: Career, when: String, rng: RandomNumberGenerator) -> PlayerData:
	var club := career.managed_club
	var rating := SquadRules.team_rating(club)
	var fits: Array[PlayerData] = []
	for i in club.squad.size():
		var p := club.squad[i]
		var is_starting := i < SquadRules.STARTERS
		var ability := SquadRules.natural_rating(p)
		var is_so := false
		match when:
			"star":        is_so = is_starting and career.current_round > 3 and ability >= rating + 5
			"youngster":   is_so = p.age <= 21 and ability >= rating - 8 and p.injury_weeks == 0
			"left_out":    is_so = p.weeks_out >= 3 and ability >= rating - 3 and p.injury_weeks == 0
			"out_of_form": is_so = is_starting and p.form < 38
			"injury":      is_so = p.injury_weeks >= 2 and ability >= rating
			"veteran":     is_so = is_starting and p.age >= 32
		if is_so:
			fits.append(p)
	return fits[rng.randi_range(0, fits.size() - 1)] if not fits.is_empty() else null


# ── Answering ──────────────────────────────────────────────────────────────────

## Answer the next question. Returns false, having changed nothing, if there is no such answer.
static func answer(career: Career, choice: int) -> bool:
	var manager := career.managers[career.seat]
	var interview := manager.interview
	if interview == null or choice < 0 or choice >= answers_to(interview, interview.answers.size()).size():
		return false
	var at := interview.answers.size()
	var chosen: Array = answers_to(interview, at)[choice]
	interview.answers.append(choice)
	for effect: Effect in chosen[1]:
		_change(career, effect, counts_for(manager, effect, chosen[1][effect]), interview, at)
	manager.cuttings.push_front("%s: %s" % [interview.outlet, fill_in(career, chosen[2], interview, at)])
	if manager.cuttings.size() > CUTTINGS_KEPT:
		manager.cuttings.resize(CUTTINGS_KEPT)
	if interview.answers.size() == interview.questions.size():
		manager.interview = null
	return true


## Send the assistant instead.
static func send_assistant(career: Career) -> bool:
	var manager := career.managers[career.seat]
	if manager.interview == null:
		return false
	manager.interview = null
	_change_standing(manager, _NO_SHOW)
	return true


static func answers_to(interview: PressInterview, question: int) -> Array:
	return PressQuestions.row(interview.questions[question])[3]


static func question_text(career: Career, interview: PressInterview, question: int) -> String:
	return fill_in(career, PressQuestions.row(interview.questions[question])[2], interview, question)


## What an effect comes to for this manager: how good they are with the press, and how much it likes them,
## make the good better and the bad less bad.
static func counts_for(manager: ManagerData, effect: Effect, amount: int) -> int:
	if effect in [Effect.PLEDGE, Effect.PRESS]:
		return amount
	var skill := 0.1 * Bainisteoir.level_of(manager, Bainisteoir.Skill.MEDIA)
	var is_good := (amount > 0) != (effect == Effect.OPPONENT)
	var liked := (manager.press - START_STANDING) / 200.0
	var scale := 1.0 + skill + liked if is_good else 1.0 - skill - liked
	return roundi(amount * maxf(scale, 0.0))


## Put the names in a question, an answer or a headline.
static func fill_in(career: Career, text: String, interview: PressInterview, question: int) -> String:
	var p := TransferRules.player_by_id(career, interview.player_ids[question])
	var club := DecisionRules.club_by_id(career, interview.club_ids[question])
	return text.format({
		"player": p.display_name if p != null else "the player",
		"surname": p.display_name.get_slice(" ", 1) if p != null else "the player",
		"rival": club.club_name if club != null else "the opposition",
		"club": career.managed_club.club_name,
		"manager": surname(career),
	})


## What the papers call them.
static func surname(career: Career) -> String:
	var words := Managers.name_of(career, career.seat).split(" ")
	return " ".join(words) if words[-1].is_valid_int() else words[-1]   # "Manager 1"


static func _change(career: Career, effect: Effect, amount: int, interview: PressInterview, at: int) -> void:
	var manager := career.managers[career.seat]
	match effect:
		Effect.SQUAD:
			_lift(career.managed_club, amount)
		Effect.PLAYER:
			var p := TransferRules.player_by_id(career, interview.player_ids[at])
			if p != null:
				p.morale = clampi(p.morale + amount, 0, 100)
		Effect.BOARD:
			career.managed_club.board_confidence = clampi(career.managed_club.board_confidence + amount, 1, 100)
		Effect.OPPONENT:
			var f := LeagueRules.club_fixture(career, career.managed_club, career.current_round)
			var rival := other_side(f, career.managed_club)
			if rival != null and not Managers.is_run_by_a_person(career, rival):
				_lift(rival, amount)
		Effect.PRESS:
			_change_standing(manager, amount)
		Effect.PLEDGE:
			manager.has_pledged = true


static func _lift(club: ClubData, amount: int) -> void:
	for p in club.squad:
		p.morale = clampi(p.morale + amount, 0, 100)


static func _change_standing(manager: ManagerData, by: int) -> void:
	manager.press = clampi(manager.press + by, 0, 100)


## They said they would win.
static func _settle_pledge(career: Career) -> void:
	var manager := career.managers[career.seat]
	manager.has_pledged = false
	var last := last_match(career)
	if last == null or last.round_number != career.current_round - 1:
		return
	var rival := other_side(last, career.managed_club)
	var is_kept := LeagueRules.outcome(last, career.managed_club) > 0
	var changes := _PLEDGE_KEPT if is_kept else _PLEDGE_BROKEN
	for effect: Effect in changes:
		_change(career, effect, changes[effect], null, 0)
	var headline := ("%s said it, and %s did it" if is_kept else "%s's big words come back to haunt %s") % [
			surname(career), career.managed_club.club_name]
	manager.cuttings.push_front("%s: %s" % [OUTLETS[0], headline])
	Inbox.post(career, Inbox.NEWS, headline, ("You told the press you would beat %s, and you did. The players love it, and so does the board.\n\n%s" \
			if is_kept else "You told the press you would beat %s. Nobody has forgotten.\n\n%s") % [rival.club_name, effects_text(changes)], People.ASSISTANT)


# ── Words ──────────────────────────────────────────────────────────────────────

## "Squad morale +4, the board -2", for a manager as they are now if one is given.
static func effects_text(changes: Dictionary, manager: ManagerData = null, player: String = "", rival: String = "") -> String:
	var parts: Array[String] = []
	for effect: Effect in changes:
		if effect == Effect.PLEDGE:
			parts.append("you have promised a win")
			continue
		var amount: int = counts_for(manager, effect, changes[effect]) if manager != null else changes[effect]
		if amount != 0:
			parts.append("%s %+d" % [{Effect.SQUAD: "squad morale", Effect.PLAYER: "%s's morale" % player,
					Effect.BOARD: "the board's confidence", Effect.OPPONENT: "%s's morale" % rival,
					Effect.PRESS: "the press"}[effect], amount])
	var out := ", ".join(parts)
	return out.left(1).to_upper() + out.substr(1) if out != "" else "Nobody took much notice"


static func standing_text(manager: ManagerData) -> String:
	for step: Array in [[25, "The press can't stand you"], [42, "The press is wary of you"],
			[60, "The press has no strong feelings about you"], [78, "The press likes you"]]:
		if manager.press < step[0]:
			return step[1]
	return "The press adores you"


# ── What has happened ──────────────────────────────────────────────────────────

static func _rng(career: Career) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, career.managed_club.id, "press"])
	return rng


static func other_side(f: FixtureData, club: ClubData) -> ClubData:
	return null if f == null else (f.away if f.home == club else f.home)


static func last_match(career: Career) -> FixtureData:
	for week in range(career.current_round - 1, 0, -1):
		var f := LeagueRules.club_fixture(career, career.managed_club, week)
		if f != null:
			return f if f.played else null
	return null


static func last_margin(career: Career) -> int:
	var f := last_match(career)
	if f == null:
		return 0
	var margin := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	return margin if f.home == career.managed_club else -margin


## Wins in a row this season, or defeats as a number below 0.
static func run_of_results(career: Career) -> int:
	var count := 0
	for week in range(career.current_round - 1, 0, -1):
		var f := LeagueRules.club_fixture(career, career.managed_club, week)
		if f == null:
			continue
		var outcome := LeagueRules.outcome(f, career.managed_club)
		if outcome == 0 or (count != 0 and signi(count) != outcome):
			break
		count += outcome
	return count


static func best_in(f: FixtureData, club: ClubData) -> PlayerData:
	if f == null or f.report == null:
		return null
	var best: PlayerMatchStats = null
	for s in f.report.of_team(0 if f.home == club else 1):
		if best == null or s.rating > best.rating:
			best = s
	for p in club.squad:
		if best != null and p.id == best.player_id:
			return p
	return null


static func matches_in_charge(career: Career) -> int:
	var m := career.managers[career.seat]
	return m.won + m.drawn + m.lost
