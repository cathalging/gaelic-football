class_name ClubLegends
extends RefCounted
## ClubLegends — the club records that a player in a Player Career can break: most matches, most scored,
## the best season and, for a goalkeeper, clean sheets. Whoever holds them played long ago, and is made up
## from the career's seed, so nothing is stored.

enum Record { MATCHES, SCORED, SEASON, CLEAN_SHEETS }

const NAMES: Dictionary[Record, String] = {
	Record.MATCHES: "Most matches", Record.SCORED: "Record scorer",
	Record.SEASON: "Most in a season", Record.CLEAN_SHEETS: "Most clean sheets",
}
const _UNITS: Dictionary[Record, String] = {
	Record.MATCHES: "matches", Record.SCORED: "points", Record.SEASON: "points", Record.CLEAN_SHEETS: "clean sheets",
}
## The least and the most each record can be. A regular plays about 20 matches a season.
const _RANGES: Dictionary[Record, Vector2i] = {
	Record.MATCHES: Vector2i(110, 190), Record.SCORED: Vector2i(220, 380),
	Record.SEASON: Vector2i(52, 76), Record.CLEAN_SHEETS: Vector2i(14, 26),
}
const FAME := 8
const _MORALE := 10


## The records somebody in this position could think of breaking.
static func for_position(position: String) -> Array[Record]:
	if position == "GK":
		return [Record.MATCHES, Record.CLEAN_SHEETS]
	return [Record.SCORED, Record.SEASON, Record.MATCHES]


static func amount(career: Career, club: ClubData, record: Record) -> int:
	return _rng(career, club, record).randi_range(_RANGES[record].x, _RANGES[record].y)


## Who holds it, e.g. "Pat Rowe, 1988 to 1999".
static func holder(career: Career, club: ClubData, record: Record) -> String:
	var rng := _rng(career, club, record)
	rng.randi()   # the amount's
	var full := PlayerFactory.make_name(club.country, rng)
	var first := CareerFactory.FIRST_SEASON - rng.randi_range(18, 45)
	return "%s, %d" % [full, first] if record == Record.SEASON \
			else "%s, %d to %d" % [full, first, first + rng.randi_range(9, 14)]


static func amount_text(record: Record, count: int) -> String:
	return "%d %s" % [count, _UNITS[record]]


## How many of it the person's player has at a club, this season included.
static func own(career: Career, club: ClubData, record: Record) -> int:
	var sum := 0
	var best := 0
	for spell in spells(career, club):
		best = maxi(best, spell.scored())
		match record:
			Record.MATCHES: sum += spell.appearances
			Record.SCORED: sum += spell.scored()
			Record.CLEAN_SHEETS: sum += spell.clean_sheets
	return best if record == Record.SEASON else sum


## Their seasons at a club, as one ClubSpell each.
static func spells(career: Career, club: ClubData) -> Array[ClubSpell]:
	var out: Array[ClubSpell] = []
	var is_filed := false
	for record in career.player_life.records:
		is_filed = is_filed or record.season == career.season
		if record.spells.is_empty() and record.club_name == club.club_name:   # from before they were kept
			var whole := ClubSpell.new()
			whole.appearances = record.appearances - record.caps
			whole.goals = record.goals
			whole.points = record.points
			whole.clean_sheets = record.clean_sheets
			out.append(whole)
		out.append_array(record.spells.filter(func(s: ClubSpell) -> bool: return s.club_id == club.id))
	if not is_filed:
		out.append_array(this_season(career).filter(func(s: ClubSpell) -> bool: return s.club_id == club.id))
	return out


## What they have done this season for each of their clubs. Matches in the World Series are for no club.
static func this_season(career: Career) -> Array[ClubSpell]:
	var out: Array[ClubSpell] = []
	for total in career.controlled_player.seasons:
		if total.season != career.season or total.club == null or total.club in career.series_teams:
			continue
		var spell := ClubSpell.new()
		spell.club_id = total.club.id
		spell.club_name = total.club.club_name
		spell.appearances = total.appearances
		spell.goals = total.goals
		spell.points = total.points
		spell.clean_sheets = total.clean_sheets
		out.append(spell)
	return out


## Tell them of each record that this week's match broke. `stats` is what they did in it.
static func after_week(career: Career, stats: PlayerMatchStats) -> void:
	var club := career.managed_club
	if stats == null or SeriesRules.team_of(career) != club:
		return
	var p := career.controlled_player
	for record in for_position(p.position):
		var had := own(career, club, record)
		var added := 1
		match record:
			Record.SCORED, Record.SEASON: added = stats.goals * 3 + stats.points
			Record.CLEAN_SHEETS: added = int(stats.role == "GK" and stats.conceded == 0 \
					and stats.minutes >= MatchRatings.FULL_MATCH)
		var to_beat := amount(career, club, record)
		if had <= to_beat or had - added > to_beat:
			continue
		if record == Record.SEASON and PlayerStory.has(career, _title(club, record)):
			continue   # beating your own is for the table
		career.player_life.fame = mini(career.player_life.fame + FAME, 100)
		p.morale = mini(p.morale + _MORALE, 100)
		var line := "%s: %s, past the %d of %s." % [NAMES[record], amount_text(record, had), to_beat,
				holder(career, club, record)]
		PlayerStory.remember(career, _title(club, record), line)
		Inbox.post(career, Inbox.NEWS, "A club record!", "%s\n\nNobody in the history of %s has done it before. They are talking about where to put the picture.\n\nFame up, morale up." % [
				line, club.club_name], People.CHAIR)


static func _title(club: ClubData, record: Record) -> String:
	return "%s record: %s" % [club.club_name, NAMES[record].to_lower()]


static func _rng(career: Career, club: ClubData, record: Record) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, club.id, "legend", record])
	return rng
