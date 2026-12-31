class_name MatchRecorder
extends RefCounted
## MatchRecorder — keeps the MatchReport while a match goes on. The played match and
## MatchRunner tell it what happens; it never affects the match.
##
## Players are passed as their PlayerMatchStats, from add_player().

## A score this soon after winning the ball, in seconds of play, came from winning it.
const QUICK_SCORE := 10.0
## A kickout gathered this far up the pitch, from the middle and towards the other goal, was long.
const LONG_KICKOUT_FROM := 340.0 - KickoutRules.SPOT_X

var report := MatchReport.new()
## The minute being played, from 1.
var minute := 1

var _passer: PlayerMatchStats = null     # the last pass, until somebody gathers it
var _provider: PlayerMatchStats = null   # whose pass the player now on the ball took
var _on_ball: PlayerMatchStats = null
var _time_on_ball: Array[float] = [0.0, 0.0]
var _team_on_ball := -1         # who last had it in open play, or -1 after a dead ball
var _since_won := INF           # seconds of play since they took it off the other team
var _kickout_team := -1         # whose kickout has yet to be taken, …
var _is_kickout_away := false   # …or gathered
var _kicked_out: PlayerMatchStats = null   # who took it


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


## A foul was given against `by`.
func carded(by: PlayerMatchStats, card: Referee.Card) -> void:
	by.cards.append(card)
	_happened(by, {Referee.Card.YELLOW: MatchEvent.Kind.YELLOW_CARD, Referee.Card.BLACK: MatchEvent.Kind.BLACK_CARD,
			Referee.Card.RED: MatchEvent.Kind.RED_CARD}[card])


func hurt(who: PlayerMatchStats, injury: String, weeks: int) -> void:
	who.injury = injury
	who.injury_weeks = weeks
	_happened(who, MatchEvent.Kind.INJURY)


func _happened(to: PlayerMatchStats, kind: MatchEvent.Kind) -> void:
	var event := MatchEvent.new()
	event.minute = minute
	event.team = to.team
	event.kind = kind
	event.player_id = to.player_id
	event.player_name = to.player_name
	report.events.append(event)


## Set the clock: the period (see MatchEnding), and the game-seconds played in it.
func set_clock(period: int, seconds: float) -> void:
	minute = MatchEnding.minutes_before(period) \
			+ mini(int(seconds / 60.0) + 1, MatchEnding.minutes(period))


## Count time on the ball for `team`, or for nobody if it is -1.
func hold(team: int, seconds: float) -> void:
	if team != -1:
		_time_on_ball[team] += seconds
	_since_won += seconds


## A pass or a clearance, by hand or, if `is_kick`, by foot.
func passed(by: PlayerMatchStats, is_kick: bool = false) -> void:
	by.passes += 1
	_passer = by
	_is_kickout_away = _kickout_team == by.team
	if _is_kickout_away:
		_kicked_out = by
	if is_kick and not _is_kickout_away:
		_team(by.team).kick_passes += 1
	elif not is_kick:
		_team(by.team).hand_passes += 1


## `team` has a kickout, not yet taken.
func kickout(team: int) -> void:
	_kickout_team = team
	_is_kickout_away = false


## A shot from `distance` px. Whoever passed to the shooter sets it up if it scores.
func shot(by: PlayerMatchStats, distance: float = 0.0) -> void:
	by.shots += 1
	_team(by.team).shot_metres += roundi(distance / PitchGeometry.PX_PER_METRE)
	_passer = null
	if by != _on_ball:   # struck first time, so nobody is credited with a pass
		_provider = null


## `by` has the ball, whether from a pass, a tackle or the ground, `progress` px past halfway
## towards the goal they attack.
func gathered(by: PlayerMatchStats, progress: float = 0.0) -> void:
	if _is_kickout_away:
		_kickout_gathered(by.team, progress if by.team == _kickout_team else -progress)
	elif _team_on_ball == 1 - by.team:
		_team(by.team).balls_won += 1
		_team(by.team).balls_won_high += int(progress > 0.0)
		_since_won = 0.0
	if _kickout_team == -1:
		_team_on_ball = by.team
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
	_team_on_ball = -1
	_since_won = INF
	_kickout_team = -1
	_is_kickout_away = false


## `progress` is from the side of the team that kicked it out.
func _kickout_gathered(team: int, progress: float) -> void:
	var kicking := _team(_kickout_team)
	var is_long := progress >= LONG_KICKOUT_FROM
	var is_kept := team == _kickout_team
	kicking.kickouts += 1
	kicking.kickouts_won += int(is_kept)
	_kicked_out.kickouts += 1
	_kicked_out.kickouts_kept += int(is_kept)
	kicking.long_kickouts += int(is_long)
	kicking.long_kickouts_won += int(is_long and is_kept)
	_kickout_team = -1
	_is_kickout_away = false


func _team(team: int) -> TeamMatchStats:
	while report.teams.size() < 2:
		report.teams.append(TeamMatchStats.new())
	return report.teams[team]


func tackled(by: PlayerMatchStats, victim: PlayerMatchStats) -> void:
	by.tackles += 1
	victim.times_tackled += 1


## A goal, or else a point, worth two if `is_two`.
func scored(by: PlayerMatchStats, is_goal: bool, is_two: bool = false) -> void:
	var worth := 3 if is_goal else 2 if is_two else 1
	if is_goal:
		by.goals += 1
		for s in report.players:
			s.conceded += int(s.team != by.team and s.role == "GK" and s.went_off == 0 and not s.is_away)
	else:
		by.points += worth
		by.two_pointers += int(is_two)
	if _since_won <= QUICK_SCORE:
		_team(by.team).quick_scores += worth
	var event := MatchEvent.new()
	event.minute = minute
	event.team = by.team
	event.kind = MatchEvent.Kind.GOAL if is_goal \
			else MatchEvent.Kind.TWO_POINTS if is_two else MatchEvent.Kind.POINT
	event.player_id = by.player_id
	event.player_name = by.player_name
	if _provider != null and _provider.team == by.team:
		_provider.assists += 1
		event.other_id = _provider.player_id
		event.other_name = _provider.player_name
	report.events.append(event)
	ball_dead()


## The report as it stands, with minutes, possession and ratings worked out. The scores are in
## points. Can be called during a match too. `squads` are the two teams, where there are any.
func up_to_date(home_score: int, away_score: int, squads: Array[MatchSquad] = []) -> MatchReport:
	for squad in squads:
		var t := _team(squad.team)
		t.energy = squad.team_energy(minute)
		t.formation = Formation.name_of(squad.tactics)
		t.instructions.assign(range(TacticsChoices.CHOICES.size()).map(
				func(i: int) -> int: return TacticsChoices.current(squad.tactics, i)))
	for s in report.players:
		s.minutes = (s.went_off if s.went_off > 0 else minute) - s.came_on
	var held := _time_on_ball[0] + _time_on_ball[1]
	report.home_possession = roundi(100.0 * _time_on_ball[0] / held) if held > 0.0 else 50
	MatchRatings.rate(report, home_score, away_score)
	return report
