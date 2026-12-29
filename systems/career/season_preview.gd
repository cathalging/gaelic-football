class_name SeasonPreview
extends RefCounted
## SeasonPreview — a newspaper's guess at the final table, sent to each manager as a season starts. Only something to
## prove right or wrong: no rule goes by it.

## How far out the paper can be about a team, in rating points.
const _WRONG_BY := 3.0


## The teams of a league from first to last, as the paper sees them. The same for everybody.
static func predicted(career: Career, division: int) -> Array[ClubData]:
	var seems := {}
	for club in LeagueRules.clubs_in(career, division):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([career.career_seed, career.season, club.id, "preview"])
		seems[club] = SquadRules.team_rating(club) + rng.randf_range(-_WRONG_BY, _WRONG_BY)
	var out: Array[ClubData] = []
	out.assign(seems.keys())
	out.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return seems[a] > seems[b] if seems[a] != seems[b] else a.id < b.id)
	return out


## For the manager whose turn it is.
static func publish(career: Career) -> void:
	var club := career.managed_club
	if club == null or club.division == 0 or career.is_sacked:
		return
	var order := predicted(career, club.division)
	var place := order.find(club) + 1
	career.managers[career.seat].tipped = place
	var lines: Array[String] = []
	for i in order.size():
		lines.append("%d. %s" % [i + 1, order[i].club_name])
	var league := LeagueRules.league_of(career, club).league_name
	Inbox.post(career, Inbox.NEWS, "We tip %s for %s" % [club.club_name, PlayerWords.ordinal(place)],
			"%s\n\nHow we see the %s finishing in %d:\n%s" % [_verdict(club, place, order), league, career.season, "\n".join(lines)],
			People.PAPER)


static func _verdict(club: ClubData, place: int, order: Array[ClubData]) -> String:
	if place == 1:
		return "Anything but first would be a surprise. %s look the strongest, and %s the most likely to stop them." % [
				club.club_name, order[1].club_name]
	if place <= 3:
		return "%s should be there at the end, though %s are our favourites." % [club.club_name, order[0].club_name]
	if place >= order.size() - 1:
		return "It could be a long year for %s. We would love to be wrong." % club.club_name
	return "We can't see %s winning it, or in much trouble. %s are our favourites." % [club.club_name, order[0].club_name]
