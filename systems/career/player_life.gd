class_name PlayerLife
extends RefCounted
## PlayerLife — what a week does to the person's own player in a Player Career: training, what
## the manager thinks of them, fame, money and the end of a season.
##
## Good matches raise `PlayerData.potential`, and training closes the gap to it. So how good a
## player becomes is down to how they play, and how soon is down to how they train.

# ── The week's choices ─────────────────────────────────────────────────────────
const FOCUS_NAMES: Array[String] = ["Balanced", "Pace", "Passing", "Shooting", "Tackling", "Stamina"]

enum Effort { LIGHT, NORMAL, EXTRA }
const EFFORT_NAMES: Array[String] = ["Take it easy", "Normal", "Extra sessions"]
const EFFORT_HELP: Array[String] = [
	"Slower progress, but more energy for the match.",
	"Train with the team.",
	"Faster progress, and the manager notices. It costs energy, and tired players get hurt.",
]
const _EFFORT_RATE: Array[float] = [0.6, 1.0, 1.35]
const _EFFORT_CONDITION: Array[int] = [6, 0, -7]
const _EFFORT_TRUST: Array[float] = [-0.5, 0.0, 0.6]

enum FreeTime { REST, TEAM, SUPPORTERS, VIDEO }
const FREE_TIME_NAMES: Array[String] = ["Rest", "Team-mates", "Supporters", "Match videos"]
const FREE_TIME_HELP: Array[String] = [
	"More energy for the match.",
	"Time with the team lifts your spirits.",
	"Meet people and get better known. Sponsors and bigger clubs notice.",
	"Study with the coaches. The manager likes it, and it does your form no harm.",
]

# ── Growth ─────────────────────────────────────────────────────────────────────
## Share of the gap to their potential closed in a season, up to each age.
const _CLOSES: Array[Array] = [[23, 0.34], [27, 0.26], [30, 0.16], [99, 0.08]]
## How much faster the attribute worked on improves, and how much slower the rest do.
const _FOCUSED := 2.6
const _UNFOCUSED := 0.6
## Potential gained for each mark above an average rating, over a whole match. Bad matches cost
## half as much, and it gets harder nearer the top.
const _POTENTIAL_PER_MARK := 0.30
const TOP := 96
const LAST_LEARNS := 30        ## from this age good matches no longer do
const _USUAL_RATING := 6.7

# ── Standing ───────────────────────────────────────────────────────────────────
const _TRUST_PER_MARK := 4.5
const _TRUST_FADES := 0.03         ## towards the middle, each week
const _FAME_FADES := 0.012

# ── Helpers ────────────────────────────────────────────────────────────────────
enum Helper { COACH, PHYSIO, AGENT }
const HELPER_NAMES: Array[String] = ["Skills coach", "Physio", "Agent"]
const HELPER_HELP: Array[String] = [
	"Faster progress in training.",
	"More energy, and quicker back from injury.",
	"Better wages, and more clubs in touch.",
]
const HELPER_LEVELS: Array[String] = ["None", "Part-time", "Full-time", "The best"]
const HELPER_COST: Array[int] = [0, 150, 900, 4500]   ## a week
const _COACH_RATE := 0.12

## Seasons can't be started after this age, and from the other they may choose to stop.
const LAST_AGE := PlayerGrowth.RETIRES_AT - 1
const MAY_RETIRE_AT := 30


# ── Questions ──────────────────────────────────────────────────────────────────

## True once there are no more seasons to play.
static func is_over(career: Career) -> bool:
	return career.player_life.has_retired \
			or (LeagueRules.is_season_over(career) and career.controlled_player.age >= LAST_AGE)


## True once nobody has another season to play.
static func is_everyone_over(career: Career) -> bool:
	var over: Array[bool] = []
	Managers.each_in_turn(career, func() -> void: over.append(is_over(career)))
	return false not in over


## Between seasons, someone who has finished leaves their club while the others play on.
static func retire_if_over(career: Career) -> void:
	if is_over(career):
		career.player_life.has_retired = true
		var club := TransferRules.club_of(career, career.controlled_player.id)
		if club != null:   # or they left it in an earlier season
			SquadRules.remove(club, career.controlled_player)


## FOCUS_NAMES in the words for a position.
static func focus_names(position: String) -> Array[String]:
	var out: Array[String] = []
	for name in FOCUS_NAMES:
		out.append(PlayerWords.attribute_name(name.to_lower(), position))
	return out


static func helpers_cost(life: PlayerLifeData) -> int:
	var sum := 0
	for level in life.helpers:
		sum += HELPER_COST[level]
	return sum


## What sponsors pay each week.
static func sponsorship(life: PlayerLifeData) -> int:
	return PlayerMarket.rounded(life.fame * life.fame * 0.6 * (Persona.SPONSORS if Persona.of(life) == Persona.Kind.SHOWMAN \
			else 1.0)) if life.fame >= 15 else 0


## World Series matches played, over the whole career.
static func caps(career: Career) -> int:
	var sum := 0
	var records := career.player_life.records
	for record in records:
		sum += record.caps
	if records.is_empty() or records.back().season != career.season:
		sum += _caps_this_season(career)
	return sum


static func _caps_this_season(career: Career) -> int:
	var sum := 0
	for team in career.series_teams:
		var total := SeasonStats.of(career.controlled_player, career.season, team)
		sum += total.appearances if total != null else 0
	return sum


## Everything the player has done, in every match for every team.
static func totals(career: Career) -> PlayerSeasonStats:
	var sum := PlayerSeasonStats.new()
	var records := career.player_life.records
	for record in records:
		sum.appearances += record.appearances
		sum.goals += record.goals
		sum.points += record.points
		sum.assists += record.assists
		sum.saves += record.saves
		sum.clean_sheets += record.clean_sheets
	if not records.is_empty() and records.back().season == career.season:
		return sum
	for total in career.controlled_player.seasons:   # only the last few are kept
		if total.season == career.season:
			sum.appearances += total.appearances
			sum.goals += total.goals
			sum.points += total.points
			sum.assists += total.assists
			sum.saves += total.saves
			sum.clean_sheets += total.clean_sheets
	return sum


static func trust_text(trust: int) -> String:
	for step: Array in [[20, "Doesn't rate you"], [40, "Has doubts"], [60, "Fair"], [80, "Trusts you"]]:
		if trust < step[0]:
			return step[1]
	return "Builds the team around you"


static func fame_text(fame: int) -> String:
	for step: Array in [[10, "Unknown"], [25, "Known at the club"], [45, "Known in the league"],
			[70, "A big name"]]:
		if fame < step[0]:
			return step[1]
	return "World famous"


## Whether the player is on the bench for the next match, or in the team.
static func is_in_squad(career: Career) -> bool:
	var p := career.controlled_player
	var team := SeriesRules.team_of(career)
	return team.squad.find(p) < SquadRules.STARTERS and SquadLife.is_available(p) \
			or p in MatchSquad.bench_of(team)


## Where the player stands for the next match, in a few words.
static func selection_text(career: Career) -> String:
	var p := career.controlled_player
	var place := SeriesRules.team_of(career).squad.find(p)
	if p.injury_weeks > 0:
		return "You are out for %s with %s." % [SquadLife.weeks_text(p.injury_weeks), p.injury]
	if p.ban > 0:
		return "You are banned for the next match, for a red card."
	if place < SquadRules.STARTERS:
		return "You are in the team, wearing number %d." % (place + 1)
	if is_in_squad(career):
		return "You are on the bench this week."
	return "You are not in the squad this week."


## Rating of the weakest player starting for a team in the player's position, or the lowest bar
## to clear.
static func bar_to_clear(career: Career, team: ClubData) -> int:
	return ClubAI.weakest_starter(team, career.controlled_player.position)


# ── Growing ────────────────────────────────────────────────────────────────────

## A week's training and what the match taught them. `share` of the match was played, at
## `rating` out of ten. SquadLife calls this instead of its own training.
static func train(career: Career, share: float, rating: float) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var rng := _rng(career, "training")
	if share > 0.0:
		var marks := rating - _USUAL_RATING
		var gain := marks * share * _POTENTIAL_PER_MARK * (1.0 if marks > 0.0 else 0.5)
		if marks > 0.0:
			gain *= clampf((TOP - p.potential) / 25.0, 0.0, 1.0)
			if p.age >= LAST_LEARNS:
				gain = 0.0
		p.potential = clampi(p.potential + roll(gain, rng), 30, TOP)
	if p.injury_weeks > 0:
		return
	var weeks := float(LeagueRules.last_round(career))
	var gap := maxf(p.potential - SquadRules.natural_rating(p), 0.0)
	var closes := 0.0
	for step in _CLOSES:
		if p.age <= step[0]:
			closes = step[1]
			break
	var rate := _EFFORT_RATE[life.effort] * (1.0 + _COACH_RATE * life.helpers[Helper.COACH]) \
			* PlayerBelongings.training_rate(life) * PlayerSession.rate(career) \
			* lerpf(0.7, 1.15, share)
	for attribute in PlayerFactory.ATTRIBUTES:
		var weight := 1.0
		if life.focus > 0:
			weight = _FOCUSED if attribute == FOCUS_NAMES[life.focus].to_lower() else _UNFOCUSED
		var change := gap * closes * rate * weight - PlayerGrowth.decline(p.age, attribute)
		p.set(attribute, clampi(int(p.get(attribute)) + roll(change / weeks, rng), 1, 99))


## A number that is usually a fraction, as a whole one that is right on average.
static func roll(amount: float, rng: RandomNumberGenerator) -> int:
	return floori(amount) + int(rng.randf() < amount - floorf(amount))


# ── The week ───────────────────────────────────────────────────────────────────

## Everything but training, once SquadLife has been over the squads. `appearances` has what
## everyone who played did, by player id.
static func after_week(career: Career, appearances: Dictionary[int, PlayerMatchStats]) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var rng := _rng(career, "standing")
	var stats: PlayerMatchStats = appearances.get(p.id)
	life.last_week.clear()
	life.talk_wait = maxi(life.talk_wait - 1, 0)
	_judge(career, stats, rng)
	PlayerStory.after_week(career, stats)
	ClubLegends.after_week(career, stats)
	PlayerCircle.after_week(career, appearances, _rng(career, "circle"))
	_count_team_of_the_week(career)
	Ambitions.after_week(career)
	Ambitions.ask(career)
	_spend_week(career, rng)
	PlayerBelongings.after_week(career)
	_tell_of_trademarks(career)
	_pay(career, 1)
	Persona.after_week(career, _rng(career, "persona"))
	if not StoryLines.after_week(career, stats):
		PlayerEvents.after_week(career, stats)
	PlayerDeals.after_week(career)
	Captaincy.after_week(career)
	if career.current_round == LeagueRules.last_round(career):
		_end_season(career)


## What the match did for them: the manager's trust, and their name.
static func _judge(career: Career, stats: PlayerMatchStats, rng: RandomNumberGenerator) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var trust_before := p.trust
	var target := MatchTargets.judge(career, stats, _rng(career, "target"))
	var trust := (ClubManagers.settles_at(career) + (Persona.EXTRA_TRUST if Persona.of(life) == Persona.Kind.PROFESSIONAL else 0) \
			- p.trust) * _TRUST_FADES + _EFFORT_TRUST[life.effort] \
			+ ClubManagers.extra_for_week(career)
	var fame := -life.fame * _FAME_FADES * PlayerBelongings.fame_fades(life)
	if stats != null:
		var share := clampf(stats.minutes / MatchRatings.FULL_MATCH, 0.0, 1.0)
		trust += ClubManagers.for_match(career,
				(stats.rating - _USUAL_RATING) * _TRUST_PER_MARK * maxf(share, 0.4))
		# The same match makes a bigger name in a bigger league.
		var stage := SeriesRules.team_of(career).reputation / 60.0
		fame += maxf(stats.rating - 7.0, 0.0) * stage * share
	if life.free_time == FreeTime.VIDEO:
		trust += 0.7
	elif life.free_time == FreeTime.SUPPORTERS:
		fame += 0.7
	if life.wants_move:
		trust -= 0.8
	p.trust = clampi(p.trust + roll(trust, rng), 0, 100)
	life.fame = clampi(life.fame + roll(fame, rng), 0, 100)
	if stats != null:
		life.last_week.append(_result_text(career))
		life.last_week.append(_match_text(stats))
		if target != "":
			life.last_week.append(target)
	if absi(p.trust - trust_before) >= 2:
		life.last_week.append("The manager thinks %s of you." % ("more" if p.trust > trust_before else "less"))


## A place in the team of the week, which SeasonAwards has just picked.
static func _count_team_of_the_week(career: Career) -> void:
	var life := career.player_life
	for a in career.awards:
		if a.kind == AwardRecord.Kind.WEEK and a.season == career.season and a.week == career.current_round \
				and a.club_id == career.managed_club.id and a.winner == career.controlled_player.display_name:
			life.weeks_in_team += 1
			life.fame = mini(life.fame + 1, 100)
			career.controlled_player.morale = mini(career.controlled_player.morale + 2, 100)
			life.last_week.append("You are in the team of the week, for the %s time this season." % PlayerWords.ordinal(life.weeks_in_team))
			return


## "Won 2-14 to 1-10 against Port Eskin."
static func _result_text(career: Career) -> String:
	var team := SeriesRules.team_of(career)
	var f := LeagueRules.club_fixture(career, team, career.current_round)
	var is_home := f.home == team
	var ours: Dictionary = f.result["home_score" if is_home else "away_score"]
	var theirs: Dictionary = f.result["away_score" if is_home else "home_score"]
	var lead := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	return "%s %d-%02d to %d-%02d against %s." % [
			["Lost", "Drew", "Won"][signi(lead if is_home else -lead) + 1], ours["goals"], ours["points"],
			theirs["goals"], theirs["points"], (f.away if is_home else f.home).club_name]


## "You scored 0-03, won 2 tackles and were rated 7.2."
static func _match_text(stats: PlayerMatchStats) -> String:
	var did: Array[String] = []
	if stats.goals + stats.points > 0:
		did.append("scored %d-%02d" % [stats.goals, stats.points])
	for count: Array in [[stats.assists, "set up a score", "set up %d scores"],
			[stats.saves, "made a save", "made %d saves"], [stats.tackles, "won a tackle", "won %d tackles"]]:
		if count[0] > 0:
			did.append(count[1] if count[0] == 1 else count[2] % count[0])
	if stats.role == "GK":
		did.append(["didn't let in a goal", "let in a goal"][stats.conceded] if stats.conceded < 2 \
				else "let in %d goals" % stats.conceded)
	did.append("were rated %.1f" % stats.rating)
	var minutes := "" if stats.minutes >= MatchRatings.FULL_MATCH \
			else " in %d minutes" % stats.minutes
	return "You %s%s." % [Managers.names_text(did), minutes]


## There is something new to pick.
static func _tell_of_trademarks(career: Career) -> void:
	var p := career.controlled_player
	var slots := Trademarks.slots(p)
	if slots <= career.player_life.trademarks_told:
		return
	career.player_life.trademarks_told = slots
	if slots > p.trademarks.size():
		Inbox.post(career, Inbox.NEWS, "Something to be known for", "You are rated %d now, and players that good have something of their own. Pick a trademark on the You screen, under Trademarks. You will feel it in your next match, and you can change it whenever you like.%s" % [
				SquadRules.natural_rating(p), "\n\nYou can have another at %d." % Trademarks.SLOTS_AT[slots] \
				if slots < Trademarks.SLOTS_AT.size() else ""], People.COACH)


## Effort, free time and helpers: what they do to energy, spirits, form and injuries.
static func _spend_week(career: Career, rng: RandomNumberGenerator) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var energy := _EFFORT_CONDITION[life.effort] + life.helpers[Helper.PHYSIO] * 3
	match life.free_time:
		FreeTime.REST:  energy += 5
		FreeTime.TEAM:  p.morale = mini(p.morale + 2, 100)
		FreeTime.VIDEO: p.form = mini(p.form + 1, 100)
	p.condition = clampi(p.condition + energy, 1, 100)
	if p.injury_weeks > 1 and rng.randf() < life.helpers[Helper.PHYSIO] * 0.15:
		p.injury_weeks -= 1
		life.last_week.append("Your physio has you ahead of schedule.")
	if p.ban > 0:
		life.last_week.append("You were sent off, and miss the next match.")
	if p.injury_weeks > 0:
		life.last_week.append("You are out for %s with %s." % [SquadLife.weeks_text(p.injury_weeks), p.injury])


## Wages and sponsors in, helpers out. Helpers who can't be paid leave.
static func _pay(career: Career, weeks: int) -> void:
	var life := career.player_life
	life.savings += (career.controlled_player.wage + sponsorship(life) + PlayerBelongings.income(life) \
			- helpers_cost(life)) * weeks
	if life.savings < 0:
		life.savings = 0
		life.helpers.fill(0)
		Inbox.post(career, Inbox.NEWS, "Your helpers have left",
				"There was no money left to pay the people who work for you, so they have gone.")


## The last match is played: awards, the season's record, and the pay for the months without
## matches.
static func _end_season(career: Career) -> void:
	var p := career.controlled_player
	var club := career.managed_club
	PlayerCircle.end_season(career)
	var record := PlayerCareerRecord.new()
	record.season = career.season
	record.club_name = club.club_name
	record.league_name = LeagueRules.league_of(career, club).league_name
	record.league_position = LeagueRules.position_of(career, club)
	record.rating = SquadRules.natural_rating(p)
	var marks := 0.0
	for total in p.seasons:
		if total.season == career.season:
			record.appearances += total.appearances
			record.goals += total.goals
			record.points += total.points
			record.assists += total.assists
			record.saves += total.saves
			record.clean_sheets += total.clean_sheets
			marks += total.rating_total
	record.caps = _caps_this_season(career)
	record.spells = ClubLegends.this_season(career)
	record.targets_met = career.player_life.targets_met
	career.player_life.targets_met = 0
	record.average = roundf(marks / maxi(record.appearances, 1) * 100.0) / 100.0
	career.player_life.weeks_in_team = 0
	record.honours = AwardRules.give(career)
	for honour in record.honours:
		PlayerStory.remember(career, honour, "With %s." % club.club_name)
	career.player_life.records.append(record)
	career.player_life.fame = mini(career.player_life.fame + record.honours.size() * 4, 100)
	_pay(career, Finance.WEEKS_IN_YEAR - LeagueRules.last_round(career))


static func _rng(career: Career, purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(career, purpose)
	return rng


## People in the same career have luck of their own.
static func seed_for(career: Career, purpose: String) -> int:
	var whose := "player " if career.seat == 0 else "player %d " % career.seat
	return hash([career.career_seed, career.season, career.current_round, whose + purpose])


## The same number all season.
static func seed_for_season(career: Career, purpose: String) -> int:
	return hash([career.career_seed, career.season, career.seat, purpose])
