class_name SeriesRules
extends RefCounted
## SeriesRules — the World Series, which ends the season of a Player Career: the four provinces of
## Ireland and four other countries, with teams picked from the players of every club. Two groups
## of four play each other over three weeks, and the group winners meet in a final.
##
## The teams are Career.series_teams, best first once they are picked, which is also what puts
## them in their groups. A career without any has no World Series. The players in them stay at
## their clubs as well. Series fixtures belong to no league, and have FixtureData.cup set.

const NAME := "World Series"
const PROVINCES: Array[String] = ["Connacht", "Leinster", "Munster", "Ulster"]
const GROUP_ROUNDS := 3
const PANEL := {"GK": 2, "DEF": 10, "MID": 4, "FWD": 10}

const _IRELAND := "Ireland"
## Name, short name, home country and the colours they play in.
const _TEAMS: Array[Array] = [
	["Connacht", "CON", KitData.Pattern.YOKE, Appearance.WHITE, Appearance.ROYAL],
	["Leinster", "LEI", KitData.Pattern.SLEEVES, Appearance.GREEN, Appearance.WHITE],
	["Munster", "MUN", KitData.Pattern.BAND, Appearance.ROYAL, Appearance.WHITE],
	["Ulster", "ULS", KitData.Pattern.CHEVRON, Appearance.GOLD, Appearance.BLACK],
	["Australia", "AUS", KitData.Pattern.YOKE, Appearance.NAVY, Appearance.GOLD],
	["Britain", "BRI", KitData.Pattern.BAND, Appearance.RED, Appearance.NAVY],
	["North America", "NAM", KitData.Pattern.SLEEVES, Appearance.WHITE, Appearance.RED],
	["Europe", "EUR", KitData.Pattern.PLAIN, Appearance.SKY, Appearance.GOLD],
]
## Places in Career.series_teams that make up each group.
const _GROUPS: Array[Array] = [[0, 3, 4, 7], [1, 2, 5, 6]]
## Who meets each week, as places in a group.
const _MEETINGS: Array[Array] = [[[0, 3], [1, 2]], [[2, 0], [3, 1]], [[0, 1], [2, 3]]]
## The big stage: what these matches do for a player's name (see ClubData.reputation).
const _REPUTATION := 95
## The week of the season when the selectors let the player know where they stand.
const _WORD_WEEK := 12


# ── The weeks ──────────────────────────────────────────────────────────────────

static func rounds(career: Career) -> int:
	return 0 if career.series_teams.is_empty() else GROUP_ROUNDS + 1


## The week before the first match, when the teams are picked.
static func call_up_week(career: Career) -> int:
	return LeagueRules.league_rounds(career) + CupRules.rounds(career)


## Which week of the series is being played: 1 to rounds(), or 0 outside it.
static func week(career: Career) -> int:
	var number := career.current_round - call_up_week(career)
	return number if number >= 1 and number <= rounds(career) else 0


static func round_name(number: int) -> String:
	return "%s final" % NAME if number > GROUP_ROUNDS else "%s round %d" % [NAME, number]


## Make the teams, with nobody in them, if there aren't any, and empty them for a new season.
static func start_season(career: Career) -> void:
	if career.series_teams.is_empty():
		for row in _TEAMS:
			career.series_teams.append(_make_team(career, row))
	for team in career.series_teams:
		team.squad.clear()


## Call when a week is finished, with everyone rested, before moving on to the next.
static func after_week(career: Career) -> void:
	if rounds(career) == 0:
		return
	var ended := career.current_round
	var first := call_up_week(career)
	if ended == _WORD_WEEK:
		Managers.each_playing(career, _send_word.bind(career))
	elif ended == first:
		_call_up(career)
		_draw_groups(career, first)
		Managers.each_playing(career, _tell_of_call_up.bind(career))
	elif ended > first and ended < first + rounds(career):
		replace_injured(career)
		if ended == first + GROUP_ROUNDS:
			_draw_final(career, ended + 1)
	elif ended == first + rounds(career):
		Managers.each_playing(career, _tell_of_final.bind(career))


# ── Questions ──────────────────────────────────────────────────────────────────

## The team a player would be picked for. Most Irish players only have a province by their id.
static func name_of_team(career: Career, p: PlayerData) -> String:
	if p.nationality != _IRELAND:
		return p.nationality
	var person := Managers.owner_of(career, p)
	if person != null and person.life.province != "":
		return person.life.province
	return PROVINCES[p.id % PROVINCES.size()]


static func team_named(career: Career, name: String) -> ClubData:
	for team in career.series_teams:
		if team.club_name == name:
			return team
	return null


## The World Series team the person's own player is in now, or null.
static func own_series_team(career: Career) -> ClubData:
	for team in career.series_teams:
		if career.controlled_player in team.squad:
			return team
	return null


## The team whose match matters to the person in the seat this week: their club, except when
## their player is away at the World Series.
static func team_of(career: Career) -> ClubData:
	if career.is_player_career() and week(career) > 0:
		var team := own_series_team(career)
		if team != null:
			return team
	return career.managed_club


## The final standings of a group (0 or 1) so far, best team first.
static func table(career: Career, group: int) -> Array[LeagueRow]:
	var rows: Array[LeagueRow] = []
	var by_team := {}
	for place: int in _GROUPS[group]:
		var row := LeagueRow.new()
		row.club = career.series_teams[place]
		rows.append(row)
		by_team[row.club] = row
	for f in career.fixtures:
		if f.cup == NAME and not f.is_final and f.played and by_team.has(f.home):
			LeagueRules.count_result(by_team[f.home], LeagueRules.home_total(f), LeagueRules.away_total(f))
			LeagueRules.count_result(by_team[f.away], LeagueRules.away_total(f), LeagueRules.home_total(f))
	rows.sort_custom(LeagueRules.ranks_above)
	return rows


static func group_of(career: Career, team: ClubData) -> int:
	return 0 if career.series_teams.find(team) in _GROUPS[0] else 1


## The team that won this season's series, or null if it isn't over.
static func winner(career: Career) -> ClubData:
	for f in career.fixtures:
		if f.cup == NAME and f.is_final:
			return LeagueRules.winner(f)
	return null


# ── Picking teams ──────────────────────────────────────────────────────────────

## Everyone who could be called up by a team, best first: how good they are and the form they are in. Somebody
## with a ban only misses the first match.
static func candidates(career: Career, team: ClubData) -> Array[PlayerData]:
	var rows: Array[Array] = []
	for club in career.clubs:
		for p in club.squad:
			if p.injury_weeks == 0 and name_of_team(career, p) == team.club_name:
				rows.append([SquadRules.rating_today(p, p.position), p])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	var out: Array[PlayerData] = []
	for row in rows:
		out.append(row[1])
	return out


static func _pick(career: Career, team: ClubData) -> void:
	var wanted := PANEL.duplicate()
	team.squad.clear()
	for p in candidates(career, team):
		if wanted[p.position] > 0:
			wanted[p.position] -= 1
			team.squad.append(p)
	SquadRules.pick_best(team)


## Pick every team, and put them in order of strength.
static func _call_up(career: Career) -> void:
	var strength := {}
	for team in career.series_teams:
		_pick(career, team)
		strength[team] = SquadRules.team_rating(team)
	career.series_teams.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return strength[a] > strength[b] if strength[a] != strength[b] else a.id < b.id)


## Send injured players home and call up somebody for each. Does nothing outside the series.
static func replace_injured(career: Career) -> void:
	if week(career) == 0 and career.current_round != call_up_week(career):
		return   # the teams aren't picked yet
	for team in career.series_teams:
		for p: PlayerData in team.squad.duplicate():
			if p.injury_weeks == 0:
				continue
			for other in candidates(career, team):
				if other.position == p.position and other not in team.squad:
					team.squad[team.squad.find(p)] = other
					if Managers.owner_of(career, p) != null:
						Managers.as_owner_of(career, p, Inbox.post.bind(career, Inbox.NEWS, "Your %s is over" % NAME,
								"%s have sent you home to get over your injury. %s takes your place." % [
								team.club_name, other.display_name]))
					if Managers.owner_of(career, other) != null:
						Managers.as_owner_of(career, other, Inbox.post.bind(career, Inbox.NEWS,
								"A late call from %s" % team.club_name,
								"%s is injured, and %s want you to come at once." % [p.display_name, team.club_name]))
					break
		SquadRules.pick_best(team)


# ── The draw ───────────────────────────────────────────────────────────────────

static func _draw_groups(career: Career, after: int) -> void:
	var rng := _rng(career, "groups")
	for i in GROUP_ROUNDS:
		for group in _GROUPS.size():
			for meeting: Array in _MEETINGS[i]:
				var f := LeagueRules.make_fixture(career, career.series_teams[_GROUPS[group][meeting[0]]],
						career.series_teams[_GROUPS[group][meeting[1]]], after + 1 + i, 0, rng)
				f.cup = NAME
				f.competition = "%s Group %s" % [NAME, "AB"[group]]
				career.fixtures.append(f)


static func _draw_final(career: Career, round_number: int) -> void:
	var tops: Array[LeagueRow] = [table(career, 0)[0], table(career, 1)[0]]
	tops.sort_custom(LeagueRules.ranks_above)
	var f := LeagueRules.make_fixture(career, tops[0].club, tops[1].club, round_number, 0, _rng(career, "final"))
	f.cup = NAME
	f.is_final = true
	f.competition = "%s Final" % NAME
	career.fixtures.append(f)


# ── What the player hears ──────────────────────────────────────────────────────

## Where they stand with a while to go, so that there is something to aim for.
static func _send_word(career: Career) -> void:
	var me := career.controlled_player
	var team := team_named(career, name_of_team(career, me))
	var ahead := 0
	for p in candidates(career, team):
		if p == me:
			break
		ahead += int(p.position == me.position)
	var places: int = PANEL[me.position]
	var role: String = PlayerWords.ROLE_NAMES[me.position].to_lower()
	if ahead >= places * 3:
		return   # nobody is thinking of them yet
	var text := "The %s selectors have been at your matches. They will bring %d %ss to the %s at the end of the season. " % [
			team.club_name, places, role, NAME]
	if ahead < places:
		text += "If they picked today, you would be one of them."
	else:
		text += "Today you would miss out: they have %d ahead of you. They look at how good you are, and at form and energy." % ahead
	Inbox.post(career, Inbox.NEWS, "%s are watching" % team.club_name, text)


static func _tell_of_call_up(career: Career) -> void:
	var me := career.controlled_player
	var team := own_series_team(career)
	if team == null:
		var wanted := team_named(career, name_of_team(career, me))
		Inbox.post(career, Inbox.NEWS, "The %s teams are picked" % NAME,
				"%s have picked their panel for the %s, and you are %s." % [wanted.club_name, NAME,
				"injured, so they have gone without you" if me.injury_weeks > 0 else "not in it"])
		return
	var others: Array[String] = []
	for row in table(career, group_of(career, team)):
		if row.club != team:
			others.append(row.club.club_name)
	var starts := team.squad.find(me) < SquadRules.STARTERS
	Inbox.post(career, Inbox.NEWS, "%s have called you up" % team.club_name,
			"You are in the %s panel for the %s, picked from the players of every club. %s\n\nYou meet %s, %s and %s, one a week, and the winners of the two groups play the final." % [
			team.club_name, NAME, "You miss the first match for your red card." if me.ban > 0 else "You start the first match." if starts \
			else "You start on the bench." if me in MatchSquad.bench_of(team) \
			else "You will have to fight for a place in the squad for each match.",
			others[0], others[1], others[2]])


static func _tell_of_final(career: Career) -> void:
	var champions := winner(career)
	var best := SeasonStats.top_rated(career.series_teams, career.season, 1)
	Inbox.post(career, Inbox.NEWS, "%s win the %s" % [champions.club_name, NAME],
			"%s are the champions.\n\nPlayer of the series: %s, %s." % [champions.club_name,
			best[0][0].display_name, best[0][1].club.club_name])


# ── Internals ──────────────────────────────────────────────────────────────────

static func _make_team(career: Career, row: Array) -> ClubData:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, row[0], "series team"])
	var team := ClubData.new()
	team.id = career.next_club_id
	career.next_club_id += 1
	team.club_name = row[0]
	team.short_name = row[1]
	team.country = _IRELAND if row[0] in PROVINCES else row[0]
	team.reputation = _REPUTATION
	team.tactics = TacticsData.new()
	CareerFactory.give_style(team, career.career_seed, rng)
	team.home_kit = Appearance.make_kit(row[2], row[3], row[4], row[4], row[3])
	Appearance.assign_kits(team, rng)
	return team


static func _rng(career: Career, purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, career.season, "series " + purpose])
	return rng
