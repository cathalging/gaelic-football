class_name Mail
extends RefCounted
## Mail — what the people around a club write to its manager in an ordinary week: the assistant's briefing
## before each match, notes on how things are going, and now and then something that needs a decision.
##
## The decisions are data, in MailEvents. All chance comes from the career alone, and answers are carried
## out by Inbox.answer().

const Effect := MailEvents.Effect
## The chance that something needs a decision in a week, if nothing of the kind is waiting.
const _CHANCE := 0.5
## An event doesn't come back until this many others have been.
const _NOT_AGAIN := 12
## For each of TacticsChoices, what a team at either end of it does, and what to do about it.
const _HABITS: Array[Array] = [
	[["stand off you", "You will have time on the ball, so use it."], ["press hard", "Move the ball early."]],
	[["come short for the ball", "Our backs can afford to step out with them."],
			["look for the ball in behind", "Our backs mustn't get caught too far out."]],
	[["keep their shape when they attack", "They won't leave many gaps."],
			["pour forward", "There will be space behind them when we win it."]],
	[["play down the middle", "It will be crowded in there, so go around them."],
			["spread the play wide", "There should be room through the middle."]],
	[["work it by hand", "Expect them to come up the pitch in numbers."],
			["kick it long to their forwards", "Our backs will have plenty to do in the air."]],
	[["work the ball close before they shoot", "Pack the middle and be patient."],
			["shoot on sight", "Get to them early, even far out."]],
	[["tackle carefully", "You will get time to turn."], ["go in hard", "There are frees to be won."]],
	[["leave their forwards up the pitch", "Mind the quick ball when they win it."],
			["bring everybody back", "It will be crowded near their goal, so take your points."]],
	[["take short kickouts", "Our forwards should push up on them."],
			["drive their kickouts long", "Midfield has to win its share in the air."]],
]
## So that a letter stays short.
const _MOST_HABITS := 4
const _MILESTONES: Array[int] = [10, 25, 50, 100, 150, 200]


## Call when the career has moved on to a new week, as the manager whose turn it is.
static func new_week(career: Career) -> void:
	if career.is_sacked:
		return
	_notes(career)
	if LeagueRules.is_season_over(career):
		return
	if not Delegation.is_left(career.managers[career.seat], Delegation.Task.MAIL):
		_event(career)
	brief(career)


# ── The briefing ───────────────────────────────────────────────────────────────

## The assistant on the next match. Last week's briefing makes way for it.
static func brief(career: Career) -> void:
	for m in career.inbox.duplicate():
		if m.kind == Inbox.BRIEFING:
			career.inbox.erase(m)
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	var rival := Press.other_side(f, club)
	if rival == null:
		return
	var ours := SquadRules.team_rating(club)
	var gap := SquadRules.team_rating(rival) - ours
	var parts: Array[String] = ["%s, %s. %s" % [
			"We are at home to %s" % rival.club_name if f.home == club else "We go to %s" % rival.club_name,
			LeagueRules.match_name_in_text(career, career.current_round), strength_text(gap)]]
	var record := _record(career, rival)
	if record != "":
		parts[0] += " " + record
	if Derbies.are_rivals(club, rival):
		parts[0] += " It is a derby, so it will mean more to everybody."
	parts.append("How they play: %s" % style_of(rival.tactics))
	var best := dangerman(rival)
	parts.append("Watch %s, their best %s.%s" % [best.display_name, {"GK": "player, and the goalkeeper",
			"DEF": "back", "MID": "midfielder", "FWD": "forward"}[best.position], missing(rival)])
	var better := _changes(club)
	if better.is_empty():
		parts.append("I wouldn't change our team.")
		Inbox.post(career, Inbox.BRIEFING, "Next: %s" % rival.club_name, "\n\n".join(parts), People.ASSISTANT)
		return
	parts.append("Going on form, mood and energy, I would bring in %s. Shall I pick the team?" % Managers.names_text(better))
	Inbox.ask(career, Inbox.BRIEFING, "Next: %s" % rival.club_name, "\n\n".join(parts),
			["Pick the team for me", "I'll pick it myself"], 1, People.ASSISTANT)


static func strength_text(gap: int) -> String:
	if gap >= 8:
		return "They are a much better side than us, so a draw would be a good day."
	if gap >= 3:
		return "They are a bit stronger than us."
	if gap > -3:
		return "There is nothing between the teams."
	return "We are the better side." if gap > -8 else "We should win this one well."


## "They have won their last three."
static func _record(career: Career, club: ClubData) -> String:
	var run := 0
	for week in range(career.current_round - 1, 0, -1):
		var f := LeagueRules.club_fixture(career, club, week)
		if f == null:
			continue
		var outcome := LeagueRules.outcome(f, club) if f.played else 0
		if outcome == 0 or (run != 0 and signi(run) != outcome):
			break
		run += outcome
	if absi(run) < 2:
		return ""
	return "They have %s their last %d." % ["won" if run > 0 else "lost", absi(run)]


## A team's tactics in words: "Sweeper formation. They press hard and play down the middle. Move the ball early." One
## with a TeamStyle says that first, and only what it does besides.
static func style_of(tactics: TacticsData) -> String:
	var style := TeamStyle.STYLES[tactics.style]
	var habits: Array[String] = []
	var advice := ""
	for choice in _HABITS.size():
		var option := TacticsChoices.current(tactics, choice)
		if option == TacticsChoices.MIDDLE or style["choices"].has(choice):
			continue
		var habit: Array = _HABITS[choice][0 if option == 0 else 1]
		if habits.size() < _MOST_HABITS:
			habits.append(habit[0])
		if advice == "":
			advice = " " + habit[1]
	var shape := Formation.name_of(tactics)
	if tactics.style != TeamStyle.Kind.NONE:
		return "%s. They %s.%s %s formation. %s" % [style["name"], style["does"],
				" They also %s." % Managers.names_text(habits) if not habits.is_empty() else "", shape, style["advice"]]
	if habits.is_empty():
		return "%s formation, and nothing out of the ordinary." % shape
	return "%s formation. They %s.%s" % [shape, Managers.names_text(habits), advice]


static func dangerman(club: ClubData) -> PlayerData:
	var best := club.squad[0]
	for p in club.squad.slice(0, SquadRules.STARTERS):
		if SquadRules.rating_today(p, p.position) > SquadRules.rating_today(best, best.position):
			best = p
	return best


static func missing(club: ClubData) -> String:
	var rating := SquadRules.team_rating(club)
	var names := club.squad.filter(func(p: PlayerData) -> bool:
		return not SquadLife.is_available(p) and SquadRules.natural_rating(p) >= rating).map(
				func(p: PlayerData) -> String: return p.display_name)
	return "" if names.is_empty() else " They are missing %s." % Managers.names_text(names.slice(0, 3))


## The names of everyone the assistant would bring into the team.
static func _changes(club: ClubData) -> Array:
	var suggested := ClubData.new()
	suggested.squad.assign(club.squad)
	suggested.tactics = club.tactics
	SquadRules.pick_best(suggested)
	var now := club.squad.slice(0, SquadRules.STARTERS)
	return suggested.squad.slice(0, SquadRules.STARTERS).filter(func(p: PlayerData) -> bool:
		return p not in now).map(func(p: PlayerData) -> String: return p.display_name)


# ── Notes ──────────────────────────────────────────────────────────────────────

## Things worth a line from somebody, which need no answer.
static func _notes(career: Career) -> void:
	var club := career.managed_club
	var last := Press.last_match(career)
	if last == null or last.round_number != career.current_round - 1:
		return
	var rival := Press.other_side(last, club).club_name
	var run := Press.run_of_results(career)
	var margin := Press.last_margin(career)
	if club.county_id != 0:   # a club for the autumn has no board to please
		pass
	elif run == Press.RUN:
		_note(career, People.CHAIR, "Three in a row", "I just wanted to say well done. You can feel it around the place. The board's target was to %s, and people have begun to believe it." % _aim(club))
	elif run == -Press.RUN:
		_note(career, People.CHAIR, "Three defeats", "I am getting phone calls. I tell people that you know what you are doing.\n\nThe board asked you to %s. We still expect it." % _aim(club))
	elif Derbies.are_rivals(last.home, last.away):   # the supporters have written already
		pass
	elif margin >= Press.BIG:
		_note(career, People.SUPPORTER, "What a day!", "We are still hoarse. If they play like they did against %s every week, we'll need a bigger bus." % rival)
	elif margin <= -Press.BIG:
		_note(career, People.SUPPORTER, "That was hard to watch", "It was a long road home after %s. We'll be there next time, all the same. We always are." % rival)
	var m := career.managers[career.seat]
	if LeagueRules.outcome(last, club) > 0 and m.won in _MILESTONES:
		_note(career, People.SECRETARY, "%d wins" % m.won, "That was your %dth win as a manager, in %d matches. I keep a list. Somebody has to." % [
				m.won, Press.matches_in_charge(career)])


static func _aim(club: ClubData) -> String:
	return CountyBoard.league_aim_text(club) if club.is_county else Finance.aim_text(club).to_lower()


static func _note(career: Career, job: String, title: String, text: String) -> void:
	Inbox.post(career, Inbox.NEWS, title, text, job)


# ── Decisions ──────────────────────────────────────────────────────────────────

static func _event(career: Career) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, career.managed_club.id, "mail"])
	if rng.randf() >= _CHANCE:
		return
	var lately: Array[String] = []
	for m in career.inbox:
		if m.kind != Inbox.OFFICE:
			continue
		if Inbox.can_answer(m):
			return
		if lately.size() < _NOT_AGAIN:
			lately.append(m.event)
	var possible: Array[Array] = []   # key and player
	for key: String in MailEvents.ALL:
		if key in lately:
			continue
		var p := _subject(career, MailEvents.ALL[key][1], rng)
		if p != null:
			possible.append([key, p])
	if possible.is_empty():
		return
	var picked: Array = possible[rng.randi_range(0, possible.size() - 1)]
	post_event(career, picked[0], picked[1])


## Put an event in the inbox, about a player.
static func post_event(career: Career, key: String, p: PlayerData) -> InboxMessage:
	var row: Array = MailEvents.ALL[key]
	var choices: Array[String] = []
	for option: Array in row[4]:
		choices.append(_fill_in(career, option[0], p))
	var m := Inbox.ask(career, Inbox.OFFICE, _fill_in(career, row[2], p), _fill_in(career, row[3], p), choices, 1,
			row[0] if row[0] != Inbox.PLAYER else "")
	if row[0] == Inbox.PLAYER:
		Inbox.sign_as_player(career, m, p)
	m.player_id = p.id
	m.event = key
	return m


## Who an event would be about if it happened now, or null if it can't. When it is about nobody in
## particular that is any fit player.
static func _subject(career: Career, when: String, rng: RandomNumberGenerator) -> PlayerData:
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	var last := Press.last_match(career)
	var is_so := f != null
	match when:
		"county", "county_young": is_so = is_so and career.world == Career.COUNTY
		"pro", "pro_young":       is_so = is_so and career.world == Career.PRO
		"away":                   is_so = is_so and f.away == club
		"home_match":             is_so = is_so and f.home == club
		"won":                    is_so = is_so and last != null and LeagueRules.outcome(last, club) > 0
		"lost":                   is_so = is_so and last != null and LeagueRules.outcome(last, club) < 0
	if not is_so:
		return null
	var starters := club.squad.slice(0, SquadRules.STARTERS)
	var fits: Array[PlayerData] = club.squad.filter(func(p: PlayerData) -> bool:
		if not SquadLife.is_available(p):
			return false
		match when:
			"county_young", "pro_young", "young": return p.age <= 21
			"adult":       return p.age >= 25
			"veteran":     return p.age >= 31
			"tired":       return p.condition < 78
			"out_of_form": return p in starters and p.form < 40
			"star":        return p in starters and SquadRules.natural_rating(p) >= SquadRules.team_rating(club) + 3
		return true)
	return fits[rng.randi_range(0, fits.size() - 1)] if not fits.is_empty() else null


## Carry out an answer. Returns false, having changed nothing, if the event isn't known.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	if not MailEvents.ALL.has(m.event):
		return false
	var option: Array = MailEvents.ALL[m.event][4][choice]
	var p: PlayerData = null
	for listed in career.managed_club.squad:
		if listed.id == m.player_id:
			p = listed
	for effect: Effect in option[1]:
		change(career, effect, option[1][effect], p)
	m.text += "\n\n%s\n\n%s." % [_fill_in(career, option[2], p), effects_text(option[1], p)]
	return true


## Carry out one effect. `p` is the player it is about, if there is one.
static func change(career: Career, effect: Effect, by: int, p: PlayerData) -> void:
	var club := career.managed_club
	match effect:
		Effect.SQUAD:
			for each in club.squad:
				each.morale = clampi(each.morale + by, 0, 100)
		Effect.ENERGY:
			for each in club.squad:
				each.condition = clampi(each.condition + by, 1, 100)
		Effect.FORM:
			for each in club.squad:
				each.form = clampi(each.form + by, 0, 100)
		Effect.BOARD:
			club.board_confidence = clampi(club.board_confidence + by, 1, 100)
		Effect.PRESS:
			var manager := career.managers[career.seat]
			manager.press = clampi(manager.press + by, 0, 100)
	if p == null:   # sold in the meantime
		return
	match effect:
		Effect.PLAYER:
			p.morale = clampi(p.morale + by, 0, 100)
		Effect.PLAYER_ENERGY:
			p.condition = clampi(p.condition + by, 1, 100)
		Effect.PLAYER_FORM:
			p.form = clampi(p.form + by, 0, 100)
		Effect.GROWTH:
			var weakest: String = PlayerFactory.ATTRIBUTES[0]
			for attribute: String in PlayerFactory.ATTRIBUTES:
				if p.get(attribute) < p.get(weakest):
					weakest = attribute
			p.set(weakest, mini(p.get(weakest) + by * 2, 99))


## "Squad morale +4, everyone's energy -8".
static func effects_text(changes: Dictionary, p: PlayerData) -> String:
	var who := p.display_name.get_slice(" ", 1) if p != null else "the player"
	var parts: Array[String] = []
	for effect: Effect in changes:
		parts.append("%s %+d" % [{Effect.SQUAD: "squad morale", Effect.ENERGY: "everyone's energy",
				Effect.FORM: "everyone's form", Effect.PLAYER: "%s's morale" % who, Effect.PLAYER_ENERGY: "%s's energy" % who,
				Effect.PLAYER_FORM: "%s's form" % who, Effect.GROWTH: "%s's weakest skill" % who,
				Effect.BOARD: "the board's confidence", Effect.PRESS: "the press"}[effect],
				changes[effect] * (2 if effect == Effect.GROWTH else 1)])
	var out := ", ".join(parts)
	return out.left(1).to_upper() + out.substr(1)


static func _fill_in(career: Career, text: String, p: PlayerData) -> String:
	var club := career.managed_club
	var rival := Press.other_side(LeagueRules.club_fixture(career, club, career.current_round), club)
	return text.format({
		"player": p.display_name if p != null else "The player",
		"surname": p.display_name.get_slice(" ", 1) if p != null else "The player",
		"club": club.club_name,
		"rival": rival.club_name if rival != null else "the opposition",
	})
