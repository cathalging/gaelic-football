extends SceneTree
## Plays whole Player Careers with instant results, answering whatever comes up, and checks that
## the player always has a club, a contract and somewhere to go. Prints how each career went, to
## judge the balance by. Exits 1 on any failure.
##
##   godot --headless --path . -s tests/player_career_test_cli.gd
##
## Takes a few minutes. Put "-- 1" after it to play only the second career, to the end.

const CAREERS: Array[Array] = [
	# Club, position, kind, effort, always moves to a bigger club, seasons
	["Tobernash", "FWD", 0, PlayerLife.Effort.NORMAL, false, 18],
	["Coventry Weavers", "MID", 1, PlayerLife.Effort.EXTRA, true, 6],
	["Cloonagh", "DEF", 0, PlayerLife.Effort.LIGHT, true, 6],
	["Tobernash", "GK", 0, PlayerLife.Effort.NORMAL, false, 6],
	["Coventry Weavers", "GK", 1, PlayerLife.Effort.EXTRA, true, 6],
]
const ALL_SEASONS := 18

var _failures := 0
var _asked := {}   # kinds of ambition picked


func _initialize() -> void:
	var chosen := OS.get_cmdline_user_args()
	for i in CAREERS.size():
		if chosen.is_empty():
			_play_career(CAREERS[i], 11 + i, CAREERS[i][5])
		elif int(chosen[0]) == i:
			_play_career(CAREERS[i], 11 + i, ALL_SEASONS)
	print("player career test: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(0 if _failures == 0 else 1)


func _play_career(plan: Array, career_seed: int, seasons: int) -> void:
	var career := _new_career(plan, career_seed)
	_check(CareerStore.to_text(career) == CareerStore.to_text(_new_career(plan, career_seed)),
			"the same seed gives the same career")
	print("\n%s at %s: %s" % [career.controlled_player.display_name, plan[0],
			PlayerLife.selection_text(career)])
	_check(not _decide(career, DecisionRules.PICK_BEST), "a player can't pick the team")
	_check(not _decide(career, PlayerDecisions.PLAN_WEEK, [9, 0, 0]), "nonsense is refused")
	_check(_decide(career, PlayerDecisions.PLAN_WEEK, [0, plan[3], 0]), "a week can be planned")
	_check(not _decide(career, PlayerDecisions.TRAIN, [PlayerSession.TRIES + 1])
			and _decide(career, PlayerDecisions.TRAIN, [PlayerSession.TRIES])
			and not _decide(career, PlayerDecisions.TRAIN, [1]), "one training session a week")
	var answers := {}
	while true:
		while not LeagueRules.is_season_over(career):
			_decide_things(career, plan, answers)
			_check_player(career)
			_check_series(career)
			WeekRules.finish_week(career)
		_report(career)
		if PlayerLife.is_over(career) or career.player_life.records.size() == seasons:
			break
		CareerFactory.start_next_season(career)
		_check(PlayerDeals.must_choose(career) or career.controlled_player.contract_until >= career.season,
				"a contract, or a choice of one")
		if career.season % 5 == 0:
			var text := CareerStore.to_text(career)
			career = CareerStore.from_text(text)
			_check(career != null and CareerStore.to_text(career) == text, "save and load")
	_check(PlayerLife.is_over(career) == (seasons == ALL_SEASONS), "plays until 35")
	_check(career.player_life.records.size() == seasons, "every season is on record")
	var matches := 0
	for r in career.player_life.records:
		matches += r.appearances
	_check(PlayerLife.totals(career).appearances == matches, "every match counts towards the totals")
	_check_story(career, matches)
	print("owns %s, best friends with %s" % [career.player_life.owned, PlayerCircle.friendship_text(career.player_life.friendship)])
	print("messages answered: %s" % answers)


## What they look back on agrees with what they did.
func _check_story(career: Career, matches: int) -> void:
	var life := career.player_life
	_check(PlayerStory.has(career, "First match") and life.bests.size() == PlayerStory.BESTS.size(), "a first match, and best ones")
	for round_number in [50, 100, 200]:
		_check(PlayerStory.has(career, "%d matches" % round_number) == (matches >= round_number), "%d matches are remembered" % round_number)
	var titles := {}
	for m in life.moments:
		var is_medal := life.records.any(func(r: PlayerCareerRecord) -> bool: return m.title in r.honours)
		_check(is_medal or m.title.begins_with("Joined") or m.title.begins_with("Did what") or not titles.has(m.title),
				"%s happens once" % m.title)
		titles[m.title] = true
	var for_clubs := 0
	for club in career.clubs:
		for spell in ClubLegends.spells(career, club):
			for_clubs += spell.appearances
	_check(for_clubs == matches - PlayerLife.caps(career), "matches for clubs and caps make up all of them")
	print("met %d of %d ambitions, asked for %s" % [life.moments.filter(func(m: CareerMoment) -> bool:
			return m.title.begins_with("Did what")).size(), life.records.size(), _asked])
	print("known as %s, stories: %s" % [Persona.KINDS[Persona.of(life)][0], life.stories_told])
	print("captain of: %s, managers they saw off: %d" % [life.moments.filter(func(m: CareerMoment) -> bool:
			return m.title.begins_with("Captain of")).map(func(m: CareerMoment) -> String: return "%s in %d" % [m.title.trim_prefix("Captain of "), m.season]),
			career.clubs.reduce(func(sum: int, c: ClubData) -> int: return sum + c.manager_terms, 0)])
	print("records: %s" % ", ".join(titles.keys().filter(func(t: String) -> bool: return " record: " in t)))


func _new_career(plan: Array, career_seed: int) -> Career:
	return PlayerCareerFactory.create(plan[0], career_seed, "Test", "de Burgh", "Ireland", plan[1],
			plan[2], LookData.new())


func _decide_things(career: Career, plan: Array, answers: Dictionary) -> void:
	for m: InboxMessage in career.inbox.duplicate():
		if not Inbox.can_answer(m):
			continue
		var choice := (m.id * 7) % m.choices.size()
		_check(m.sender != "" or m.kind != Inbox.LIFE or m.event not in PlayerEvents.FROM, "%s is signed" % m.event)
		_check(m.event not in PlayerEvents.BEFORE_A_MATCH or LeagueRules.club_fixture(career,
				SeriesRules.team_of(career), career.current_round) != null, "%s has a match to be about" % m.event)
		if m.kind == Inbox.STORY:
			_check(m.sender != "" and "{" not in m.title + m.text, "%s is signed and filled in" % m.event)
		if m.kind == Inbox.OWN_CONTRACT:
			choice = m.id % 2
		elif m.kind == Inbox.TRANSFER_OFFER:
			choice = 0 if plan[4] else 2
		elif m.kind == Inbox.AMBITION:
			var kind: String = Ambitions.Kind.keys()[m.offers[choice * 3]]
			_asked[kind] = _asked.get(kind, 0) + 1
		var ok := _decide(career, DecisionRules.ANSWER, [m.id, choice])
		_check(ok, "%s can be answered" % m.kind)
		_check(not _decide(career, DecisionRules.ANSWER, [m.id, choice]), "but only once")
		answers[m.kind] = answers.get(m.kind, 0) + 1
	_check(not PlayerDeals.must_choose(career), "nothing left to choose")
	var life := career.player_life
	_decide(career, PlayerDecisions.SET_AIM, [career.current_round % 3])
	for thing in PlayerBelongings.PRICES.size():
		var before := life.savings
		if before > PlayerBelongings.PRICES[thing] * 1.5 and thing not in life.owned:
			_check(_decide(career, PlayerDecisions.BUY, [thing]) and life.savings < before
					and not _decide(career, PlayerDecisions.BUY, [thing]), "a thing is bought once, for money")
	for helper in 3:
		var next := life.helpers[helper] + 1
		if next < PlayerLife.HELPER_COST.size() \
				and life.savings > PlayerLife.HELPER_COST[next] * 40:
			_decide(career, PlayerDecisions.SET_HELPER, [helper, next])
	if career.controlled_player.weeks_out > 3:
		if _decide(career, PlayerDecisions.ASK_FOR_LOAN):
			answers["loan"] = answers.get("loan", 0) + 1
		else:
			_decide(career, PlayerDecisions.ASK_FOR_GAMES)


func _decide(career: Career, kind: String, numbers: Array[int] = []) -> bool:
	return DecisionRules.apply(career, ManagerDecision.make(kind, career.managed_club, numbers))


func _check_player(career: Career) -> void:
	var p := career.controlled_player
	_check(p in career.managed_club.squad, "the player is at the club the career follows")
	var clubs := career.clubs.filter(func(c: ClubData) -> bool: return p in c.squad)
	_check(clubs.size() == 1 and p not in career.free_agents, "and at no other")
	var life := career.player_life
	if career.current_round > 1:
		_check(PlayerCircle.friend(career) != null and PlayerCircle.rival(career) != null
				and life.friend_id != life.rival_id, "and a friend and a rival there")
	_check(p.contract_until >= career.season and p.wage > 0, "and has a contract")
	_check(career.managed_club.squad.size() <= TransferRules.MOST_PLAYERS + 1, "in a squad of ordinary size")
	_check(p.injury_weeks == 0 or career.managed_club.squad.find(p) >= SquadRules.STARTERS,
			"and isn't picked when injured")


## The World Series teams, from the week they are picked.
func _check_series(career: Career) -> void:
	var number := SeriesRules.week(career)
	if number == 0:
		_check(SeriesRules.team_of(career) == career.managed_club, "with their club outside the series")
		return
	var seen := {}
	for team in career.series_teams:
		var counts := {}
		for p in team.squad:
			counts[p.position] = counts.get(p.position, 0) + 1
			_check(not seen.has(p), "nobody plays for two teams")
			seen[p] = true
			_check(SeriesRules.name_of_team(career, p) == team.club_name, "they play for their own")
			_check(p.injury_weeks == 0, "and are fit")
			_check(p.ban == 0 or team.squad.find(p) >= 15, "somebody with a ban doesn't start")
		_check(counts == SeriesRules.PANEL, "a whole panel for %s" % team.club_name)
	_check(LeagueRules.round_fixtures(career, career.current_round, 0).size() == (4 if number <= 3 else 1),
			"four matches a week, then the final")
	var text := CareerStore.to_text(career)
	if number == 2:
		_check(CareerStore.to_text(CareerStore.from_text(text)) == text, "save and load in the series")


func _report(career: Career) -> void:
	var r: PlayerCareerRecord = career.player_life.records[-1]
	var p := career.controlled_player
	print("%d age %d rated %d (could be %d), %s %s: %d apps %d-%02d %.2f, caps %d, trust %d fame %d, %d targets met, rival %d-%d, %s a week, %s saved. %s" % [
			r.season, p.age, r.rating, p.potential, r.club_name, PlayerWords.ordinal(r.league_position),
			r.appearances, r.goals, r.points, r.average, r.caps, p.trust, career.player_life.fame,
			r.targets_met, career.player_life.rival_won, career.player_life.rival_lost, PlayerMarket.money_text(p.wage), PlayerMarket.money_text(career.player_life.savings),
			", ".join(r.honours)])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		if _failures < 20:
			print("FAILED: %s" % what)
