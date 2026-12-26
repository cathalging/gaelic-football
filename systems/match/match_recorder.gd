class_name MatchRecorder
extends RefCounted
## MatchRecorder — keeps the MatchReport while a match goes on. The played match and
## MatchRunner tell it what happens; it never affects the match.
##
## Players are passed as their PlayerMatchStats, from add_player().

## Length of a half in game-minutes, as in match_scene and MatchRunner.
const HALF_MINUTES := 30

var report := MatchReport.new()
## The minute being played, from 1.
var minute := 1

var _passer: PlayerMatchStats = null     # the last pass, until somebody gathers it
var _provider: PlayerMatchStats = null   # whose pass the player now on the ball took
var _on_ball: PlayerMatchStats = null
var _time_on_ball: Array[float] = [0.0, 0.0]


## Somebody takes the field, playing as `role` (see SquadRules.ROLES).
func add_player(team: int, role: String, shirt: int, data: PlayerData) -> PlayerMatchStats:
	var s := PlayerMatchStats.new()
	s.team = team
	s.shirt = shirt
	s.role = role
	s.player_name = "No. %d" % shirt
	if data != null and data.id != 0:
		s.player_id = data.id
		s.player_name = data.display_name
	report.players.append(s)
	return s


## `off` is replaced by a substitute.
func substituted(off: PlayerMatchStats, shirt: int, data: PlayerData, role: String) -> PlayerMatchStats:
	var on := add_player(off.team, role, shirt, data)
	on.came_on = minute
	off.went_off = minute
	var event := MatchEvent.new()
	event.minute = minute
	event.team = off.team
	event.kind = MatchEvent.Kind.SUBSTITUTION
	event.player_id = on.player_id
	event.player_name = on.player_name
	event.other_id = off.player_id
	event.other_name = off.player_name
	report.events.append(event)
	return on


## Set the clock: the half, and the game-seconds played in it.
func set_clock(half: int, seconds: float) -> void:
	minute = (half - 1) * HALF_MINUTES + mini(int(seconds / 60.0) + 1, HALF_MINUTES)


## Count time on the ball for `team`, or for nobody if it is -1.
func hold(team: int, seconds: float) -> void:
	if team != -1:
		_time_on_ball[team] += seconds


func passed(by: PlayerMatchStats) -> void:
	by.passes += 1
	_passer = by


## A shot. Whoever passed to the shooter sets it up if it scores.
func shot(by: PlayerMatchStats) -> void:
	by.shots += 1
	_passer = null
	if by != _on_ball:   # struck first time, so nobody is credited with a pass
		_provider = null


## `by` has the ball, whether from a pass, a tackle or the ground.
func gathered(by: PlayerMatchStats) -> void:
	_provider = null
	if _passer != null:
		if _passer.team != by.team:
			by.interceptions += 1
		elif _passer != by:
			_passer.passes_completed += 1
			_provider = _passer
	_passer = null
	_on_ball = by


## The ball is dead: whatever pass was in the air is over.
func ball_dead() -> void:
	_passer = null
	_provider = null


func tackled(by: PlayerMatchStats, victim: PlayerMatchStats) -> void:
	by.tackles += 1
	victim.times_tackled += 1


func scored(by: PlayerMatchStats, is_goal: bool) -> void:
	if is_goal:
		by.goals += 1
	else:
		by.points += 1
	var event := MatchEvent.new()
	event.minute = minute
	event.team = by.team
	event.kind = MatchEvent.Kind.GOAL if is_goal else MatchEvent.Kind.POINT
	event.player_id = by.player_id
	event.player_name = by.player_name
	if _provider != null and _provider.team == by.team:
		_provider.assists += 1
		event.other_id = _provider.player_id
		event.other_name = _provider.player_name
	report.events.append(event)
	ball_dead()


## The report as it stands, with minutes, possession and ratings worked out. The scores are in
## points. Can be called during a match too.
func up_to_date(home_score: int, away_score: int) -> MatchReport:
	for s in report.players:
		s.minutes = (s.went_off if s.went_off > 0 else minute) - s.came_on
	var held := _time_on_ball[0] + _time_on_ball[1]
	report.home_possession = roundi(100.0 * _time_on_ball[0] / held) if held > 0.0 else 50
	MatchRatings.rate(report, home_score, away_score)
	return report
