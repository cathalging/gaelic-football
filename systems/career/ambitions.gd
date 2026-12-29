class_name Ambitions
extends RefCounted
## Ambitions — what the person's own player wants from a season of a Player Career. The manager asks before
## it starts, with three to choose from, and it is counted from the first match to the last.
##
## The three are worked out from how things stand: one about their own game, one about being noticed, and one
## about winning. Only what an instant result knows is ever counted, so a season can be played either way.

enum Kind { NONE, MATCHES, SCORED, CLEAN_SHEETS, AVERAGE, RATED, WEEKS, CAP, LEAGUE, RIVAL }
enum Size { MODEST, BOLD, HUGE }

const SIZE_NAMES: Array[String] = ["within reach", "bold", "a big one"]
const _FAME: Array[int] = [3, 6, 10]
const _TRUST: Array[int] = [3, 5, 8]
const _MORALE: Array[int] = [6, 10, 15]
const _BONUS: Array[int] = [2, 5, 10]        ## weeks of wages
const _MISSED_MORALE := -5
const _WEEKS_TO_ANSWER := 3
## Matches needed for an average to count.
const _FAIR_NUMBER := 8
const _MOST_SCORED := 90


# ── Being asked ────────────────────────────────────────────────────────────────

## Ask, once a season, while it is still young. Not while they have to find a club first.
static func ask(career: Career) -> void:
	var life := career.player_life
	if life.ambition_season == career.season or PlayerDeals.must_choose(career) \
			or career.current_round > _WEEKS_TO_ANSWER:
		return
	life.ambition_season = career.season
	life.ambition = Kind.NONE
	life.has_met_ambition = false
	var offers := choices(career)
	var names: Array[String] = []
	var numbers: Array[int] = []
	for offer in offers:
		names.append("%s (%s)" % [text(career, offer[0], offer[1]), SIZE_NAMES[offer[2]]])
		numbers.append_array(offer)
	var m := Inbox.ask(career, Inbox.AMBITION, "What do you want from this season?",
			"I ask everybody the same thing before a season. Pick one thing and go after it. The bigger it is, the more it will do for your name, and for your bonus.\n\nYou can see how it is going on the Career screen.",
			names, _WEEKS_TO_ANSWER, People.MANAGER)
	m.offers = numbers
	m.player_id = career.controlled_player.id


## Three ambitions as [Kind, amount, Size].
static func choices(career: Career) -> Array[Array]:
	return [_own_game(career), _being_noticed(career), _winning(career)]


static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	if m.offers.size() < choice * 3 + 3:
		return false
	var life := career.player_life
	life.ambition = m.offers[choice * 3]
	life.ambition_amount = m.offers[choice * 3 + 1]
	life.ambition_size = m.offers[choice * 3 + 2]
	life.has_met_ambition = false
	m.text += "\n\nGood. I'll hold you to it."
	return true


## Matches they can expect, in the team most weeks or not.
static func _is_regular(career: Career) -> bool:
	return PlayerLife.bar_to_clear(career, career.managed_club) <= SquadRules.natural_rating(career.controlled_player)


static func _own_game(career: Career) -> Array[int]:
	var records := career.player_life.records
	var last: PlayerCareerRecord = records.back() if not records.is_empty() else null
	if not _is_regular(career):
		return [Kind.MATCHES, 8 if last == null else clampi(last.appearances + 3, 8, 15), Size.MODEST]
	var played := last != null and last.appearances >= _FAIR_NUMBER
	match career.controlled_player.position:
		"FWD", "MID":
			var each := float(last.goals * 3 + last.points) / last.appearances if played \
					else (2.0 if career.controlled_player.position == "FWD" else 1.0)
			return [Kind.SCORED, clampi(roundi(each * 18.0 * 1.15) + 3, 12, _MOST_SCORED), Size.BOLD]
		"GK":
			return [Kind.CLEAN_SHEETS, clampi(last.clean_sheets + 1 if played else 2, 2, 8), Size.BOLD]
	return [Kind.AVERAGE, clampi(roundi(last.average * 10.0) + 1 if played else 69, 68, 74), Size.BOLD]


static func _being_noticed(career: Career) -> Array[int]:
	var p := career.controlled_player
	var rating := SquadRules.natural_rating(p)
	if not _is_regular(career):
		return [Kind.RATED, rating + clampi((p.potential - rating) / 3, 2, 5), Size.MODEST]
	if PlayerLife.caps(career) == 0 and rating >= 68:
		return [Kind.CAP, 1, Size.HUGE]
	if career.season % 2 == 0 and p.position != "GK":
		return [Kind.RIVAL, 1, Size.MODEST]
	return [Kind.WEEKS, 2 if rating < _league_standard(career) else 3, Size.BOLD]


## The strength of a usual club in their league, which its players are rated about as highly as.
static func _league_standard(career: Career) -> float:
	var clubs := LeagueRules.clubs_in(career, career.managed_club.division)
	var sum := 0.0
	for club in clubs:
		sum += club.reputation
	return sum / clubs.size()


static func _winning(career: Career) -> Array[int]:
	var club := career.managed_club
	var place := clampi(club.aim_position - 1, 1, 9)
	return [Kind.LEAGUE, place, Size.HUGE if place <= 2 else Size.BOLD]


# ── How it goes ────────────────────────────────────────────────────────────────

static func text(career: Career, kind: Kind, amount: int) -> String:
	match kind:
		Kind.MATCHES: return "Play %d matches" % amount
		Kind.SCORED: return "Score %d points, with 3 for a goal" % amount
		Kind.CLEAN_SHEETS: return "Keep %d clean sheets" % amount
		Kind.AVERAGE: return "Average %.1f or better" % (amount / 10.0)
		Kind.RATED: return "Be rated %d" % amount
		Kind.WEEKS: return "Be in the team of the week %d times" % amount
		Kind.CAP: return "Be picked for the %s" % SeriesRules.NAME
		Kind.LEAGUE: return "Win the league" if amount == 1 else "Finish %s or better in the league" % PlayerWords.ordinal(amount)
		Kind.RIVAL:
			var them := PlayerCircle.rival(career)
			return "Have a better season than %s" % (them.display_name if them != null else "your rival")
	return "Nothing in particular"


## What they are going for, or "" if they never said.
static func now_text(career: Career) -> String:
	var life := career.player_life
	return text(career, life.ambition as Kind, life.ambition_amount) if life.ambition != Kind.NONE else ""


## How much of it they have, in the same unit as the amount.
static func done(career: Career) -> int:
	var life := career.player_life
	var sum := PlayerSeasonStats.new()
	for total in career.controlled_player.seasons:
		if total.season == career.season:
			sum.appearances += total.appearances
			sum.goals += total.goals
			sum.points += total.points
			sum.clean_sheets += total.clean_sheets
			sum.rating_total += total.rating_total
	match life.ambition:
		Kind.MATCHES: return sum.appearances
		Kind.SCORED: return sum.scored()
		Kind.CLEAN_SHEETS: return sum.clean_sheets
		Kind.AVERAGE: return roundi(sum.average_rating() * 10.0)
		Kind.RATED: return SquadRules.natural_rating(career.controlled_player)
		Kind.WEEKS: return life.weeks_in_team
		Kind.CAP: return int(career.series_teams.any(func(team: ClubData) -> bool:
			return career.controlled_player in team.squad \
					or SeasonStats.of(career.controlled_player, career.season, team) != null))
		Kind.LEAGUE: return LeagueRules.position_of(career, career.managed_club)
		Kind.RIVAL: return life.rival_won - life.rival_lost
	return 0


## How it is going, in a few words.
static func progress_text(career: Career) -> String:
	var life := career.player_life
	if life.has_met_ambition:
		return "Done!"
	var so_far := done(career)
	match life.ambition:
		Kind.AVERAGE:
			return "%.1f so far, and it takes %d matches to count" % [so_far / 10.0, _FAIR_NUMBER]
		Kind.RATED: return "You are rated %d" % so_far
		Kind.CAP: return "The teams are picked after the World Club Cup"
		Kind.LEAGUE: return "%s now" % PlayerWords.ordinal(so_far)
		Kind.RIVAL: return "Better than them %d times, worse %d" % [life.rival_won, life.rival_lost]
	return "%d of %d" % [so_far, life.ambition_amount]


## Whether it adds up match by match, so that a bar can show how much of it is done.
static func is_counted(kind: Kind) -> bool:
	return kind in [Kind.MATCHES, Kind.SCORED, Kind.CLEAN_SHEETS, Kind.WEEKS]


## Whether it can only be judged once the season is over.
static func _waits(kind: Kind) -> bool:
	return kind in [Kind.AVERAGE, Kind.LEAGUE, Kind.RIVAL]


static func is_met(career: Career) -> bool:
	var life := career.player_life
	var so_far := done(career)
	match life.ambition:
		Kind.LEAGUE: return so_far <= life.ambition_amount
		Kind.AVERAGE: return so_far >= life.ambition_amount and _matches(career) >= _FAIR_NUMBER
	return so_far >= life.ambition_amount


static func _matches(career: Career) -> int:
	var sum := 0
	for total in career.controlled_player.seasons:
		sum += total.appearances if total.season == career.season else 0
	return sum


## Call when the week's matches are in, before the rivalry and the season are put away.
static func after_week(career: Career) -> void:
	var life := career.player_life
	if life.ambition == Kind.NONE or life.ambition_season != career.season or life.has_met_ambition:
		return
	var is_last := career.current_round == LeagueRules.last_round(career)
	if _waits(life.ambition as Kind) and not is_last:
		return
	if is_met(career):
		_reward(career)
	elif is_last:
		career.controlled_player.morale = maxi(career.controlled_player.morale + _MISSED_MORALE, 0)
		Inbox.post(career, Inbox.NEWS, "Not this year", "You wanted to do this: %s. It didn't happen (%s). Take a rest, and then tell me what you want next." % [
				now_text(career).to_lower(), progress_text(career).to_lower()], People.MANAGER)


static func _reward(career: Career) -> void:
	var life := career.player_life
	var p := career.controlled_player
	var size := life.ambition_size
	life.has_met_ambition = true
	life.fame = mini(life.fame + _FAME[size], 100)
	p.trust = mini(p.trust + _TRUST[size], 100)
	p.morale = mini(p.morale + _MORALE[size], 100)
	var bonus := PlayerMarket.rounded(p.wage * _BONUS[size])
	life.savings += bonus
	var what := now_text(career)
	PlayerStory.remember(career, "Did what you set out to do", what + ".")
	Inbox.post(career, Inbox.NEWS, "You said you would, and you did", "%s. That is what you told me you wanted, and you have it.\n\nThe club has paid you a bonus of %s. Fame up, trust up, morale up." % [
			what, PlayerMarket.money_text(bonus)], People.MANAGER)
