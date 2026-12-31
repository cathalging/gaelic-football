class_name SquadLife
extends RefCounted
## SquadLife — what a week does to players: matches tire them, rest and training bring them
## on, some get hurt, and results and playing time lift or sour their mood.
##
## The same rules apply to every club. The manager sets their own club's training, and hears
## about their own players through the Inbox.

enum Intensity { LIGHT, NORMAL, HARD }

# ── Training ───────────────────────────────────────────────────────────────────
const INTENSITY_NAMES: Array[String] = ["Light", "Normal", "Hard"]
const INTENSITY_HELP: Array[String] = [
	"Players recover quickly and rarely get hurt, but improve slowly.",
	"A balance of recovery and improvement.",
	"Players improve faster, but start matches tired and get hurt more often.",
]
## Share of lost condition won back in a week, for each intensity.
const _RECOVERY: Array[float] = [0.8, 0.66, 0.5]
const _IMPROVEMENT: Array[float] = [0.8, 1.0, 1.2]
const _INJURY_RATE: Array[float] = [0.7, 1.0, 1.5]
const FOCUS_NAMES: Array[String] = ["Balanced", "Attacking", "Defending", "Ball skills", "Fitness"]
## Attributes each focus brings on faster. The rest come on slower.
const FOCUS_ATTRIBUTES: Array[Array] = [
	[], ["shooting", "pace"], ["tackling", "stamina"], ["passing", "shooting"], ["pace", "stamina"],
]
const _FOCUSED := 1.5
const _UNFOCUSED := 0.7
## The attribute somebody works on by themselves.
const _OWN := 2.3

# ── Condition ──────────────────────────────────────────────────────────────────
## Condition a match takes out of a player with 0 stamina, and with 100.
const _MATCH_DRAIN := Vector2(40.0, 20.0)
## Below this, condition starts to show in a match.
const FRESH := 90

# ── Injuries ───────────────────────────────────────────────────────────────────
const _MATCH_INJURY := 0.022        ## chance per start for a fresh player
const _TRAINING_INJURY := 0.0025    ## chance per player per week
## What happened, the weeks out at least and at most, and how common it is.
const _INJURIES: Array[Array] = [
	["a dead leg", 1, 1, 24], ["a twisted ankle", 1, 3, 20], ["a tight hamstring", 1, 2, 20],
	["a broken finger", 2, 3, 8], ["a pulled groin", 2, 4, 10], ["a torn hamstring", 4, 7, 8],
	["knee ligament damage", 6, 10, 4], ["a broken collarbone", 6, 9, 3],
	["a torn cruciate", 20, 28, 1],
]
## Seasons of statistics kept for each player, so that saves don't grow for ever.
const SEASONS_KEPT := 5
## Weeks of healing between seasons.
const OFF_SEASON_WEEKS := 20

# ── Mood ───────────────────────────────────────────────────────────────────────
const _WIN_MORALE := 3
const _LOSS_MORALE := -3
## A player who is good enough to start expects to, and minds after this many weeks without.
const _PATIENCE := 4
const _LEFT_OUT_MORALE := -4
const _ASKS_BELOW := 42
const _ASKS_AGAIN_AFTER := 8   ## weeks
const PROMISE_WEEKS := 5
const PROMISE_STARTS := 3
const _NEUTRAL := 50
## How far one match rated a mark above average pulls form, out of 100.
const _FORM_PER_MARK := 30.0
const _USUAL_RATING := 6.7


## How well a player will play compared with their ability: 1 when fresh, in ordinary form and
## in ordinary spirits. The match multiplies ability by it.
static func match_factor(p: PlayerData) -> float:
	return 1.0 + _from_form(p) + _from_morale(p) + _from_energy(p) + p.lift * 0.01


static func _from_energy(p: PlayerData) -> float:
	return -maxi(FRESH - p.condition, 0) * 0.002


static func _from_form(p: PlayerData) -> float:
	return (p.form - _NEUTRAL) * 0.0008


static func _from_morale(p: PlayerData) -> float:
	return (p.morale - _NEUTRAL) * 0.0012


## The parts of match_factor(), to explain it: energy, form, morale and the team talk.
static func match_reasons(p: PlayerData) -> Array[float]:
	return [_from_energy(p), _from_form(p), _from_morale(p), p.lift * 0.01]


## Condition a whole match takes out of a player.
static func match_drain(p: PlayerData) -> float:
	return lerpf(_MATCH_DRAIN.x, _MATCH_DRAIN.y, p.stamina / 100.0)


## The energy a fresh player would be back to a week after a whole match, for an intensity.
static func energy_after_week(club: ClubData, manager: ManagerData, p: PlayerData, intensity: int) -> int:
	return roundi(100.0 - match_drain(p) * (1.0 - _recovery(club, manager, p, intensity)))


## Share of lost condition a player wins back in a week.
static func _recovery(club: ClubData, manager: ManagerData, p: PlayerData, intensity: int) -> float:
	return _RECOVERY[intensity] - maxi(p.age - 30, 0) * 0.02 \
			+ Bainisteoir.extra_recovery(manager) + Backroom.extra_recovery(club)


## How much faster or slower than usual players improve and get hurt, in percent, everything counted.
static func training_effects(club: ClubData, manager: ManagerData, intensity: int) -> Vector2i:
	var usual := PlayerData.new()
	usual.age = 25
	return Vector2i(roundi(100.0 * (_IMPROVEMENT[intensity] * Bainisteoir.training_rate(manager, usual) \
			* Backroom.training_rate(club, usual) * Facilities.training_rate(club) - 1.0)),
			roundi(100.0 * (_INJURY_RATE[intensity] * Bainisteoir.injury_rate(manager) \
			* Backroom.injury_rate(club) * Facilities.injury_rate(club) - 1.0)))


static func is_available(p: PlayerData) -> bool:
	return p.injury_weeks == 0 and p.ban == 0


# ── The week ───────────────────────────────────────────────────────────────────

## Move every player on by the week just played. Call once its results are in. `appearances`
## has what everyone who played did, by player id; without it the starting fifteens count as
## having played throughout.
static func after_week(career: Career, appearances: Dictionary[int, PlayerMatchStats] = {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, "squad life"])
	var counties_rng := rng
	var season_weeks := LeagueRules.last_round(career)
	var margins := _margins(career)
	var had_series: Dictionary[PlayerData, bool] = {}   # whose team at the World Series had a match
	for team in career.series_teams:
		if margins.has(team):
			for p in team.squad:
				had_series[p] = true
	for club: ClubData in career.clubs + career.county_clubs:
		var county := CountyClubs.county_of(career, club) if club.county_id != 0 else null
		if county != null:
			rng = _club_rng(career, club)   # so that a county's week is the same whatever its clubs do
		var played := margins.has(club)
		var margin: int = margins.get(club, 0)
		var standard := _starting_standard(club)
		var manager := Managers.of(career, club)
		var lift := Bainisteoir.extra_morale(manager, career.current_round)
		var settles := morale_settles(career, club)
		var blow := DressingRoom.blow(career, club)
		var minds := manager != null and not ClubChampionship.is_on(career)
		for i in club.squad.size():
			var p := club.squad[i]
			if county != null and p in county.squad:
				if played and not appearances.has(p.id):
					_serve_ban(career, county, p)
				continue   # the rest of their week was the county's
			var stats: PlayerMatchStats = appearances.get(p.id)
			var started := played and i < SquadRules.STARTERS if appearances.is_empty() \
					else stats != null and stats.came_on == 0
			var share := float(started)   # of the match, spent on the pitch: more than 1 with extra time
			var rating := _USUAL_RATING + clampf(margin * 0.07, -1.0, 1.0)
			if stats != null:
				share = maxf(stats.minutes / MatchRatings.FULL_MATCH, 0.0)
				rating = stats.rating
			if Managers.owner_of(career, p) != null:
				Managers.as_owner_of(career, p, PlayerLife.train.bind(career, minf(share, 1.0), rating))
			else:
				_train(club, manager, p, minf(share, 1.0), season_weeks, rng)
			_tire_and_recover(club, manager, p, share, rng)
			_mood(p, settles - FallingOut.weighs_on(p), minds, lift, started, played, rating if share > 0.0 else 0.0, margin, standard, blow)
			_health(career, club, manager, p, stats, share, rng)
			_discipline(career, club, p, stats, played or had_series.has(p))
	if not career.is_player_career():
		Managers.each_in_turn(career, _hear_from_players.bind(career, counties_rng))


## Where a club's morale settles when nothing else moves it.
static func morale_settles(career: Career, club: ClubData) -> int:
	return _NEUTRAL + Backroom.extra_morale(club) + Nature.fun(club.squad) + DressingRoom.settles(career, club) \
			- FallingOut.splits(career, club)


static func _club_rng(career: Career, club: ClubData) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, career.current_round, club.id, "squad life"])
	return rng


## Get everyone ready for a new season: rested, mostly healed, and wiping the slate clean.
static func new_season(p: PlayerData) -> void:
	p.condition = 100
	p.form = _NEUTRAL
	p.morale = roundi(lerpf(p.morale, _NEUTRAL, 0.5))
	p.injury_weeks = maxi(p.injury_weeks - OFF_SEASON_WEEKS, 0)
	if p.injury_weeks == 0:
		p.injury = ""
	p.ban = 0
	p.weeks_out = 0
	p.promised_starts = 0
	p.promise_weeks = 0
	p.talk_rest = 0
	p.lift = 0
	FallingOut.forget_all([p] as Array[PlayerData])
	if not p.seasons.is_empty():
		var oldest := p.seasons[-1].season - SEASONS_KEPT
		p.seasons = p.seasons.filter(func(s: PlayerSeasonStats) -> bool: return s.season > oldest)
	p.season_start_rating = SquadRules.natural_rating(p)


static func answer_wants_games(p: PlayerData, promised: bool) -> void:
	if promised:
		p.morale = mini(p.morale + 15, 100)
		p.promised_starts = PROMISE_STARTS
		p.promise_weeks = PROMISE_WEEKS
	else:
		p.morale = maxi(p.morale - 8, 0)
	p.weeks_out = 0


## By how much each club that played won or lost.
static func _margins(career: Career) -> Dictionary[ClubData, int]:
	var out: Dictionary[ClubData, int] = {}
	for f in career.fixtures:
		if f.round_number == career.current_round and f.played:
			var margin := LeagueRules.home_total(f) - LeagueRules.away_total(f)
			if margin == 0:   # penalties
				margin = LeagueRules.outcome(f, f.home)
			out[f.home] = margin
			out[f.away] = -margin
	return out


static func _train(club: ClubData, manager: ManagerData, p: PlayerData, share: float,
		season_weeks: int, rng: RandomNumberGenerator) -> void:
	if p.injury_weeks > 0:
		return
	var rate := _IMPROVEMENT[club.training_intensity] * lerpf(0.88, 1.12, share) \
			* Bainisteoir.training_rate(manager, p) * Backroom.training_rate(club, p) \
			* Facilities.training_rate(club) * Nature.training_rate(p)
	var teacher := DressingRoom.teacher_of(club, p)
	var focus: Array = FOCUS_ATTRIBUTES[club.training_focus]
	for attribute in PlayerFactory.ATTRIBUTES:
		var weight := 1.0
		if p.own_training > 0:
			weight = _OWN if PlayerFactory.ATTRIBUTES[p.own_training - 1] == attribute else _UNFOCUSED
		elif not focus.is_empty():
			weight = _FOCUSED if attribute in focus else _UNFOCUSED
		PlayerGrowth.a_week_on(p, attribute, season_weeks, rate * weight * DressingRoom.learning_rate(teacher, attribute), rng)


static func _tire_and_recover(club: ClubData, manager: ManagerData, p: PlayerData,
		share: float, rng: RandomNumberGenerator) -> void:
	var condition := p.condition - share * rng.randf_range(0.85, 1.15) \
			* match_drain(p)
	var recovery := _recovery(club, manager, p, club.training_intensity)
	p.condition = clampi(roundi(condition + (100.0 - condition) * recovery), 1, 100)


## `settles` is where morale goes if nothing happens, `minds` whether a person is to blame, `lift` what their manager adds, `blow` how much of a
## defeat they feel, and `rating` is how they played, out of ten, or 0 if they didn't.
static func _mood(p: PlayerData, settles: int, minds: bool, lift: int, started: bool, played: bool, rating: float,
		margin: int, standard: int, blow: float) -> void:
	var target := float(_NEUTRAL)
	if rating > 0.0:
		target = clampf(_NEUTRAL + (rating - _USUAL_RATING) * _FORM_PER_MARK, 0.0, 100.0)
	p.form = clampi(roundi(lerpf(p.form, target, 0.3)), 0, 100)

	p.lift = 0
	p.talk_rest = maxi(p.talk_rest - 1, 0)
	var morale := lerpf(p.morale, settles, 0.06) + lift
	if played:
		morale += Nature.temper(p) * (_WIN_MORALE if margin > 0 else (_LOSS_MORALE * blow if margin < 0 else 0.0))
	if started or not is_available(p):
		p.weeks_out = 0
	elif played:
		p.weeks_out += 1
		if p.weeks_out >= Nature.patience(p, _PATIENCE) and SquadRules.natural_rating(p) >= standard:
			morale += _LEFT_OUT_MORALE
			if minds:
				FallingOut.upset(p, FallingOut.Cause.BENCH)
	# A promise is about matches they could have started.
	if p.promise_weeks > 0 and played and (started or is_available(p)):
		p.promised_starts -= int(started)
		p.promise_weeks -= 1
		if p.promised_starts <= 0:
			p.promise_weeks = 0
		elif p.promise_weeks == 0:
			morale -= 30.0
			if minds:
				FallingOut.upset(p, FallingOut.Cause.PROMISE)
	p.morale = clampi(roundi(morale), 0, 100)


static func _health(career: Career, club: ClubData, manager: ManagerData, p: PlayerData,
		stats: PlayerMatchStats, share: float, rng: RandomNumberGenerator) -> void:
	if p.injury_weeks > 0:
		p.injury_weeks -= 1
		if p.injury_weeks == 0:
			p.injury = ""
			Inbox.team_news(career, club, "%s is fit again" % p.display_name,
					"%s has recovered and can be picked." % p.display_name)
		return
	if stats != null and stats.injury_weeks > 0:   # hurt during the match itself
		if rng.randf() >= Bainisteoir.injury_rate(manager) * Backroom.injury_rate(club) * Facilities.injury_rate(club):
			Inbox.team_news(career, club, "%s has shaken it off" % p.display_name,
					"%s went off hurt, but it was only a knock and they can be picked." % p.display_name)
			return
		_is_out(career, club, p, stats.injury, stats.injury_weeks)
		return
	var chance := (0.0 if stats != null and stats.is_injury_known else _MATCH_INJURY * share) + _TRAINING_INJURY
	if rng.randf() >= chance * _tired(p) * _INJURY_RATE[club.training_intensity] \
			* Bainisteoir.injury_rate(manager) * Backroom.injury_rate(club) * Facilities.injury_rate(club):
		return
	var injury := pick_injury(rng)
	_is_out(career, club, p, injury[0], rng.randi_range(injury[1], injury[2]))


static func _is_out(career: Career, club: ClubData, p: PlayerData, injury: String, weeks: int) -> void:
	p.injury = injury
	p.injury_weeks = weeks
	Inbox.team_news(career, club, "%s is injured" % p.display_name,
			"%s has %s and will be out for %s." % [p.display_name, p.injury,
			weeks_text(p.injury_weeks)])


## A red card on its own costs the next match their team plays.
static func _discipline(career: Career, club: ClubData, p: PlayerData, stats: PlayerMatchStats, played: bool) -> void:
	if stats == null:
		if played:
			_serve_ban(career, club, p)
	elif stats.has_straight_red():
		p.ban = 1
		Inbox.team_news(career, club, "%s is banned" % p.display_name,
				"%s was sent off with a straight red card, and misses the next match." % p.display_name)


static func _serve_ban(career: Career, club: ClubData, p: PlayerData) -> void:
	if p.ban == 0:
		return
	p.ban -= 1
	if p.ban == 0:
		Inbox.team_news(career, club, "%s can play again" % p.display_name,
				"%s has served the ban and can be picked." % p.display_name)


static func _tired(p: PlayerData) -> float:
	return 1.0 + maxi(FRESH - p.condition, 0) / 25.0


## How likely somebody is to get hurt if they play the whole of a match.
static func match_injury_chance(p: PlayerData) -> float:
	return _MATCH_INJURY * _tired(p)


## One of _INJURIES: what it is, and the weeks out at least and at most.
static func pick_injury(rng: RandomNumberGenerator) -> Array:
	var total := 0
	for row in _INJURIES:
		total += row[3]
	var at := rng.randi_range(0, total - 1)
	for row in _INJURIES:
		at -= row[3]
		if at < 0:
			return row
	return _INJURIES[0]


static func weeks_text(weeks: int) -> String:
	return "a week" if weeks == 1 else "%d weeks" % weeks


## The rating of the weakest starter outside goal: anyone as good expects to play.
static func _starting_standard(club: ClubData) -> int:
	var lowest := 100
	var roles := SquadRules.line_up(club)
	for i in range(1, mini(SquadRules.STARTERS, club.squad.size())):
		lowest = mini(lowest, SquadRules.rating(club.squad[i], roles[i]))
	return lowest


## One unhappy player at a time comes to the manager.
static func _hear_from_players(career: Career, rng: RandomNumberGenerator) -> void:
	if ClubChampionship.is_on(career):
		return   # the county plays no matches until next season
	var asked := {}   # who has asked lately, answered or not
	for m in career.inbox:
		if m.kind != Inbox.WANTS_GAMES:
			continue
		if Inbox.can_answer(m):
			return
		if m.season == career.season and career.current_round - m.week < _ASKS_AGAIN_AFTER:
			asked[m.player_id] = true
	var club := career.managed_club
	var standard := _starting_standard(club)
	for p in club.squad:
		if p.weeks_out >= Nature.patience(p, _PATIENCE) and p.morale < _ASKS_BELOW and p.promise_weeks == 0 \
				and not p.is_at_odds and not asked.has(p.id) \
				and SquadRules.natural_rating(p) >= standard and rng.randf() < 0.5:
			var m := Inbox.ask(career, Inbox.WANTS_GAMES, "%s wants to play" % p.display_name,
					"%s has not started for %d weeks and thinks they are good enough to.\n\nIf you promise games, they will expect to start %d of the next %d matches." % [
					p.display_name, p.weeks_out, PROMISE_STARTS, PROMISE_WEEKS],
					["Promise games", "Tell them to earn it"], 2)
			Inbox.sign_as_player(career, m, p)
			return
