class_name SeasonAwards
extends RefCounted
## SeasonAwards — who is honoured in a Manager Career: a team of the week, a manager of the month, and the
## awards and team of the season when it ends. They are for the managers' own leagues, or in a county career
## for the whole country at the end. In a Player Career AwardRules gives the awards, and uses the teams from here.

## Weeks to a month of the league.
const MONTH := 4
const YOUNG := 21
const _SEASONS_KEPT := 20
## The places of each role in a team, in the order of the line-up.
const TEAM_OF := {"GK": 1, "DEF": 6, "MID": 2, "FWD": 6}
## Morale for a player who wins an award, or a place in the team of the season.
const _PROUD := 10
const _PLEASED := 6
## What the board thinks of having the manager of the month, in confidence.
const _BOARD := 3
## What each point of margin, and each point of reputation below the rest, counts beside a win, which is 2.
const _PER_POINT := 0.03
const _PER_REPUTATION := 0.08
const _MOST_MARGIN := 12


## Call when a week's matches are in, before the career moves on. `appearances` is what everyone who
## played did, by player id.
static func after_week(career: Career, appearances: Dictionary[int, PlayerMatchStats]) -> void:
	for league in _leagues(career):
		_team_of_the_week(career, league, appearances)
		if career.current_round % MONTH == 0 and career.current_round <= LeagueRules.league_rounds(career):
			_manager_of_the_month(career, league)
	if career.current_round == LeagueRules.main_season_end(career):
		_end_of_season(career)


## The teams of the week alone, for a Player Career.
static func teams_of_the_week(career: Career, appearances: Dictionary[int, PlayerMatchStats]) -> void:
	for league in _leagues(career):
		_team_of_the_week(career, league, appearances)


## Put a Player Career's awards on record, once a season for each league.
static func file_awards(career: Career, league: int) -> void:
	if career.awards.any(func(a: AwardRecord) -> bool:
			return a.season == career.season and a.league == league and a.kind == AwardRecord.Kind.AWARD):
		return
	_forget_old(career)
	career.awards.append_array(_awards_for(career, LeagueRules.clubs_in(career, league), league))


## The leagues that people's clubs play in.
static func _leagues(career: Career) -> Array[int]:
	var out: Array[int] = []
	for m in career.managers:
		var league := (m.county if m.county != null else m.club).division
		if league > 0 and league not in out:
			out.append(league)
	return out


# ── The week ───────────────────────────────────────────────────────────────────

## In the championship it is picked from every county.
static func _team_of_the_week(career: Career, league: int, appearances: Dictionary[int, PlayerMatchStats]) -> void:
	var rows: Array[Array] = []   # [rating, player, club]
	var title := ""
	for f in career.fixtures:
		if f.round_number != career.current_round or not f.played or f.home.county_id != 0 \
				or (f.division != league and f.cup == ""):
			continue
		title = "%s, team of the week" % (LeagueRules.league(career, league).league_name if f.cup == "" else "Championship")
		for club: ClubData in [f.home, f.away]:
			for p in club.squad:
				var stats: PlayerMatchStats = appearances.get(p.id)
				if stats != null:
					rows.append([stats.rating, p, club])
	var team := _team(career, rows, AwardRecord.Kind.WEEK, title, league, "%.1f")
	if team.is_empty():
		return
	career.awards.assign(career.awards.filter(func(a: AwardRecord) -> bool:
		return a.kind != AwardRecord.Kind.WEEK or a.league != league))
	career.awards.append_array(team)


## The best rated in each position as awards, or nothing if there are too few of any.
static func _team(career: Career, rows: Array[Array], kind: AwardRecord.Kind, title: String, league: int,
		note: String) -> Array[AwardRecord]:
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	var out: Array[AwardRecord] = []
	for role: String in TEAM_OF:
		var best := rows.filter(func(row: Array) -> bool: return row[1].position == role).slice(0, TEAM_OF[role])
		if best.size() < TEAM_OF[role]:
			return []
		for row: Array in best:
			var a := _award(career, kind, title, row[1].display_name, row[2], note % row[0], league)
			a.place = out.size()
			out.append(a)
	return out


static func _award(career: Career, kind: AwardRecord.Kind, title: String, winner: String, club: ClubData,
		note: String, league: int) -> AwardRecord:
	var a := AwardRecord.new()
	a.kind = kind
	a.season = career.season
	a.week = career.current_round
	a.title = title
	a.winner = winner
	a.club_id = club.id
	a.club_name = club.club_name
	a.note = note
	a.league = league
	return a


# ── The month ──────────────────────────────────────────────────────────────────

## Goes by points won, then by how well they won them and with how little.
static func _manager_of_the_month(career: Career, league: int) -> void:
	var clubs := LeagueRules.clubs_in(career, league)
	var usual := 0.0
	for club in clubs:
		usual += float(club.reputation) / clubs.size()
	var best: ClubData = null
	var best_worth := -INF
	var best_note := ""
	for club in clubs:
		var tally: Array[int] = [0, 0, 0]
		var margins := 0
		for week in range(career.current_round - MONTH + 1, career.current_round + 1):
			var f := LeagueRules.club_fixture(career, club, week)
			if f == null or not f.played:
				continue
			var outcome := LeagueRules.outcome(f, club)
			tally[1 - outcome] += 1
			var margin := LeagueRules.home_total(f) - LeagueRules.away_total(f)
			margins += clampi(margin if f.home == club else -margin, -_MOST_MARGIN, _MOST_MARGIN)
		var worth := tally[0] * 2 + tally[1] + margins * _PER_POINT + (usual - club.reputation) * _PER_REPUTATION
		if worth > best_worth:
			best = club
			best_worth = worth
			best_note = "%d-%d-%d" % tally
	var manager := Managers.of(career, best)
	var title := "Manager of rounds %d to %d" % [career.current_round - MONTH + 1, career.current_round]
	career.awards.append(_award(career, AwardRecord.Kind.MONTH, title, Managers.name_of(career, career.managers.find(manager)) \
			if manager != null else People.name_of(career, People.MANAGER, best), best, best_note, league))
	if manager == null:
		return
	best.board_confidence = mini(best.board_confidence + _BOARD, 100)
	Inbox.tell(career, best, "You are manager of the month",
			"The managers in %s voted for you. Your last %d rounds: %s (won, drawn, lost).\n\nThe board's confidence +%d." % [
			LeagueRules.league(career, league).league_name, MONTH, best_note, _BOARD], People.GAMES)


# ── The season ─────────────────────────────────────────────────────────────────

static func _end_of_season(career: Career) -> void:
	_forget_old(career)
	var given: Array[AwardRecord] = []
	if career.world == Career.COUNTY:
		given = _awards_for(career, career.clubs, 0)
	else:
		for league in _leagues(career):
			given.append_array(_awards_for(career, LeagueRules.clubs_in(career, league), league))
		var world := AwardRules.world_ranking(career, 1)
		if not world.is_empty():
			given.append(_award(career, AwardRecord.Kind.AWARD, "World player of the year", world[0].display_name,
					TransferRules.club_of(career, world[0].id), "", 0))
	career.awards.append_array(given)
	Managers.each_in_turn(career, _tell.bind(career, given))


static func _forget_old(career: Career) -> void:
	career.awards.assign(career.awards.filter(func(a: AwardRecord) -> bool:
		return a.season > career.season - _SEASONS_KEPT))


static func _awards_for(career: Career, clubs: Array[ClubData], league: int) -> Array[AwardRecord]:
	var out: Array[AwardRecord] = []
	var rated := SeasonStats.top_rated(clubs, career.season, 10000)
	if rated.is_empty():
		return out
	var is_country := league == 0
	var add := func(title: String, row: Array, note: String) -> void:
		out.append(_award(career, AwardRecord.Kind.AWARD, title, row[0].display_name, row[1].club, note, league))
		row[0].morale = mini(row[0].morale + _PROUD, 100)
	add.call("Footballer of the year" if is_country else "Player of the season", rated[0],
			"%.2f" % rated[0][1].average_rating())
	var young := rated.filter(func(row: Array) -> bool: return row[0].age <= YOUNG)
	if not young.is_empty():
		add.call("Young player of the year" if is_country else "Young player of the season", young[0],
				"%.2f" % young[0][1].average_rating())
	for row in SeasonStats.top_scorers(clubs, career.season, 1):
		add.call("Top scorer in the country" if is_country else "Top scorer", row,
				"%d-%02d" % [row[1].goals, row[1].points])
	var gloves := SeasonStats.most_clean_sheets(clubs, career.season, 1)
	if not gloves.is_empty():
		add.call("Golden gloves", gloves[0],
				"%d clean sheets" % gloves[0][1].clean_sheets)
	var rows: Array[Array] = []
	for row in rated:
		rows.append([row[1].average_rating(), row[0], row[1].club])
	var team := _team(career, rows, AwardRecord.Kind.TEAM, team_title(career, league), league, "%.2f")
	for a in team:   # the rows are in order now, so the first of that name is them
		for row in rows:
			if row[1].display_name == a.winner and row[2].id == a.club_id:
				row[1].morale = mini(row[1].morale + _PLEASED, 100)
				break
	return out + team


static func team_title(career: Career, league: int) -> String:
	return "The %d All Stars" % career.season if league == 0 \
			else "%s team of the season" % LeagueRules.league(career, league).league_name


## The awards that count for the manager whose turn it is.
static func _tell(career: Career, given: Array[AwardRecord]) -> void:
	var club := career.managed_club
	var lines: Array[String] = []
	var ours: Array[String] = []
	var in_team: Array[String] = []
	for a in given:
		if a.league != 0 and a.league != club.division:
			continue
		if a.kind == AwardRecord.Kind.TEAM:
			if a.club_id == club.id:
				in_team.append(a.winner)
			continue
		lines.append("%s: %s, %s%s" % [a.title, a.winner, a.club_name, " (%s)" % a.note if a.note != "" else ""])
		if a.club_id == club.id and a.winner not in ours:
			ours.append(a.winner)
	if lines.is_empty():
		return
	var title := team_title(career, 0 if club.is_county else club.division)
	title = title if club.is_county else "the " + title
	var text := "\n".join(lines) + "\n\n"
	text += "None of yours made %s." % title if in_team.is_empty() \
			else "Of yours, %s made %s." % [Managers.names_text(in_team), title]
	if not ours.is_empty():
		text = "Congratulations to %s!\n\n%s" % [Managers.names_text(ours), text]
	Inbox.post(career, Inbox.NEWS, "The %d awards" % career.season, text + "\n\nThe whole team is on the History page.", People.GAMES)
