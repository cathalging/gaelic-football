class_name Calendar
extends RefCounted
## Calendar — turns a career's day numbers into dates. A career moves a week at a time:
## Career.current_round is the week being played, and week 1 is day 0.
## In a county career there are free weekends between some rounds.

const DAYS_PER_ROUND := 7
## Weekends from the first match day to each round of a county season: the league, its finals, the
## provinces and the All-Ireland series.
const _COUNTY_WEEKENDS: Array[int] = [0, 1, 3, 4, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 20, 21, 23, 25]
## Weekends to each round of the clubs' championship, in the autumn and winter.
const _CLUB_WEEKENDS: Array[int] = [28, 30, 32, 35, 37, 41, 43, 46, 49]
const _DAY_SECONDS := 86400
const _SATURDAY := 6
## The first match day is the first Saturday on or after this month and day.
const _SEASON_START := {
	Career.COUNTY: [1, 24],
	Career.PRO: [3, 1],
}
const _MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
		"Oct", "Nov", "Dec"]


## The day a week of this season falls on. A replay is played a weekend or two after the match that
## was level, and the rounds after it keep their dates.
static func day_of(career: Career, round_number: int) -> int:
	var club_round := ClubChampionship.round_at(career, round_number)
	if club_round > 0:
		return _CLUB_WEEKENDS[club_round - 1] * DAYS_PER_ROUND
	if ClubChampionship.rounds(career) > 0 and round_number > LeagueRules.last_round(career):
		return (_CLUB_WEEKENDS[ClubChampionship.rounds(career) - 1] + 1) * DAYS_PER_ROUND
	var replay := ChampionshipRules.provincial_replay_week(career)
	if replay != 0 and round_number > replay:
		round_number -= 1
	elif round_number == replay:
		return day_of_round(career.world, round_number - 1) + DAYS_PER_ROUND
	if career.world == Career.COUNTY and round_number > _COUNTY_WEEKENDS.size():
		return day_of_round(career.world, round_number) + DAYS_PER_ROUND   # the All-Ireland replay
	return day_of_round(career.world, round_number)


## The same for a season without replays.
static func day_of_round(world: String, round_number: int) -> int:
	if world == Career.COUNTY:
		var last := _COUNTY_WEEKENDS.size()
		return (_COUNTY_WEEKENDS[clampi(round_number, 1, last) - 1] + maxi(round_number - last, 0)) \
				* DAYS_PER_ROUND
	return (round_number - 1) * DAYS_PER_ROUND


## The year a day of this season falls in, as the last club matches are in January.
static func year_of(career: Career, day: int) -> int:
	return Time.get_date_dict_from_unix_time(
			_first_match_day(career.world, career.season) + day * _DAY_SECONDS)["year"]


## "Sat 6 Mar" for a day of a season, by default the one being played.
static func date_text(career: Career, day: int, season: int = 0) -> String:
	var date := Time.get_date_dict_from_unix_time(
			_first_match_day(career.world, season if season > 0 else career.season)
			+ day * _DAY_SECONDS)
	return "%s %d %s" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][date["weekday"]],
			date["day"], _MONTHS[date["month"] - 1]]


## The month (1 to 12) of a day of this season.
static func month_of(career: Career, day: int) -> int:
	return Time.get_date_dict_from_unix_time(
			_first_match_day(career.world, career.season) + day * _DAY_SECONDS)["month"]


static func _first_match_day(world: String, season: int) -> int:
	var start: Array = _SEASON_START[world]
	var unix := Time.get_unix_time_from_datetime_dict(
			{"year": season, "month": start[0], "day": start[1]})
	var weekday: int = Time.get_date_dict_from_unix_time(unix)["weekday"]
	return unix + wrapi(_SATURDAY - weekday, 0, 7) * _DAY_SECONDS
