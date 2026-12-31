class_name Commentary
extends RefCounted
## Commentary — decides what is worth saying about a match, and picks the words from CommentaryLines.
## The match scene tells it what happens, and HUD.say() shows what comes back in `said`.
##
## Only for show: it has its own random numbers, and nothing in a match may depend on it. Each moment is
## called the most interesting thing that is true of it, and a line isn't used again until every other
## line for that moment has been.

## `team` is whose colour it goes in, or -1.
signal said(text: String, team: int, weight: Weight)

## SMALL can be left out, and BIG can cut in on anything else.
enum Weight { SMALL, USUAL, BIG }

## How much has to hang on the next score (CrowdMood.stakes()) for a moment to be a late one.
const LATE := 0.15
const PLAIN_CHANCE := 0.45     # of saying something about a point with nothing special about it
const SAVE_CHANCE := 0.6       # … and an easy save
const CLEARED_CHANCE := 0.4    # … and a ball won near goal
const RUN_FROM := 4            # scores without reply worth a mention, and every other one after
const TALLIES: Array[int] = [3, 5, 7, 9, 11, 13]   # scores by one player worth a mention
const WIDES: Array[int] = [4, 6, 8, 10, 12]        # wides by one team
const SAVES_FROM := 3
const DROUGHT := 9             # minutes without a score by either side …
const TEAM_DROUGHT := 12       # … or by one of them
const SLOW_START := 5          # minutes before a team's first score is "at last"
const CLEAR := 7               # points ahead that is pulling away
const CLOSE := 3               # points behind that is within reach of one score
const WAY_BACK := 6            # points down that make a win a comeback
const ROUT := 12
const MARKS: Array[int] = [10, 5, 2]   # minutes left that are called
const NUMBERS: Array[String] = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight",
		"nine", "ten", "eleven", "twelve"]
const ORDINALS: Dictionary[int, String] = {3: "third", 4: "fourth", 5: "fifth", 6: "sixth", 7: "seventh",
		8: "eighth", 9: "ninth"}

## What a shot was struck from.
enum From { PLAY, FREE, FORTY_FIVE, PENALTY }

## Enough that nobody's next score is called their first.
const EARLIER_SCORES := 10

var _teams: Array[String] = ["", ""]
var _passion := 0.0
var _is_final := false
var _is_derby := false
var _rng := RandomNumberGenerator.new()
var _left: Dictionary[StringName, Array] = {}   # lines not used yet, for each moment
var _last: Dictionary[StringName, String] = {}  # the last one used

var _lead := 0                          # the home team's
var _minute := 1
var _scores: Array[int] = [0, 0]        # times each team has scored
var _wides: Array[int] = [0, 0]
var _furthest_behind: Array[int] = [0, 0]
var _run_team := -1
var _run := 0
var _times_level := 0
var _scored_at: Array[int] = [0, 0]     # the minute of each team's last score
var _is_drought_told := false


func _init(home: String, away: String, occasion: MatchOccasion, match_seed: int) -> void:
	_teams = [home, away]
	_passion = CrowdMood.passion(occasion)
	_is_final = occasion != null and occasion.is_final
	_is_derby = occasion != null and occasion.is_derby
	_rng.seed = 0x5EA7 ^ match_seed


# ── What happens in a match ───────────────────────────────────────────────────

## The ball is thrown in for a period to start (see MatchEnding).
func started(period: int) -> void:
	if period == 1:
		_say(&"start_final" if _is_final else &"start_derby" if _is_derby else &"start",
				Weight.BIG if _is_final or _is_derby else Weight.USUAL, 0, {}, -1)
	elif period > MatchEnding.FULL_TIME:
		_say(&"extra", Weight.USUAL, 0, {}, -1)
	elif _lead == 0:
		_say(&"second_level", Weight.USUAL, 0, {}, -1)
	elif absi(_lead) < CLEAR:
		_say(&"second_close", Weight.USUAL, _leader())
	else:
		_say(&"second_led", Weight.USUAL, _leader())


## The match is joined at `minute` with the home team `lead` points ahead, so there is nothing to say of what came before.
func pick_up(lead: int, minute: int) -> void:
	_lead = lead
	_minute = minute
	_scores = [EARLIER_SCORES, EARLIER_SCORES]
	_scored_at = [minute, minute]


## A new minute has begun.
func minute_began(minute: int) -> void:
	_minute = minute
	var to_go := LateGame.minutes_left(minute) + 1   # this one is still to be played
	if to_go in MARKS:
		var names := {"left": _number(to_go)}
		if _lead == 0:
			_say(&"time_level", Weight.BIG, 0, names, -1)
		elif _is_late():
			_say(&"time_close", Weight.BIG, _leader(), names)
		elif absi(_lead) >= ROUT and to_go == MARKS[1]:
			_say(&"time_over", Weight.SMALL, _leader())
		return
	var since := minute - maxi(_scored_at[0], _scored_at[1])
	if since >= DROUGHT and not _is_drought_told:
		_is_drought_told = true
		_say(&"drought", Weight.SMALL, 0, {"count": _number(since)}, -1)


## `team` has scored `worth` points, by `by`, who may be on the other side. `set_up_by` is whoever gave the
## pass, or "".
func scored(team: int, by: PlayerMatchStats, worth: int, from: From, set_up_by: String) -> void:
	var before := _lead_of(team)
	var after := before + worth
	var was_late := _is_late()
	var waited := _minute - _scored_at[team]
	_lead += worth if team == 0 else -worth
	_scores[team] += 1
	_scored_at[team] = _minute
	_is_drought_told = false
	_run = _run + 1 if _run_team == team else 1
	_run_team = team
	_times_level += int(after == 0)
	_furthest_behind[1 - team] = maxi(_furthest_behind[1 - team], after)
	var names := {"who": called(by.player_name), "other": called(set_up_by)}
	if worth == 3:
		_say_goal(team, by, from, before, after, names)
		return
	var weight := Weight.BIG if was_late else Weight.USUAL
	if was_late and before < 0 and after == 0:
		_say(&"late_level", weight, team, names)
	elif was_late and before <= 0 and after > 0:
		_say(&"late_lead", weight, team, names)
	elif was_late and after < 0 and after >= -CLOSE:
		_say(&"late_gap", weight, team, names)
	elif _scores[0] + _scores[1] == 1:
		_say(&"first", weight, team, names)
	elif _scores[team] == 1 and waited >= SLOW_START:
		_say(&"off_the_mark", weight, team, names)
	elif after == 0:
		if ORDINALS.has(_times_level):
			_say(&"level_again", weight, team, {"nth": ORDINALS[_times_level], "count": _number(_times_level)})
		else:
			_say(&"level", weight, team, names)
	elif before <= 0 and after > 0:
		_say(&"lead", weight, team, names)
	elif by.scores() in TALLIES:
		_say(&"tally", weight, team, names.merged({"count": _number(by.scores())}))
	elif _run >= RUN_FROM and _run % 2 == RUN_FROM % 2:
		_say(&"run", weight, team, names.merged({"count": _number(_run)}))
	elif waited >= TEAM_DROUGHT:
		_say(&"drought_over", weight, team, names)
	elif by.came_on > 0 and by.scores() == 1:
		_say(&"sub", weight, team, names)
	elif worth == 2:
		_say(&"two_free" if from == From.FREE else &"two", weight, team, names)
	elif before < CLEAR and after >= CLEAR:
		_say(&"clear", weight, team, names)
	elif before < -CLOSE and after >= -CLOSE:
		_say(&"closer", weight, team, names)
	elif _rng.randf() < PLAIN_CHANCE:
		var kind := &"free" if from == From.FREE else &"forty_five" if from == From.FORTY_FIVE \
				else &"set_up" if set_up_by != "" and _rng.randf() < 0.6 else &"point"
		_say(kind, Weight.SMALL, team, names)


func _say_goal(team: int, by: PlayerMatchStats, from: From, before: int, after: int, names: Dictionary) -> void:
	var kind := &"goal"
	if by.team != team:
		kind = &"goal_odd"
	elif _is_late_with(before) and before <= 0 and after >= 0:
		kind = &"goal_turns"
	elif from == From.PENALTY:
		kind = &"goal_penalty"
	elif by.goals > 1:
		kind = &"goal_again"
		names["count"] = _number(by.goals)
	elif before < -CLOSE and after < 0 and after >= -CLOSE:
		kind = &"goal_back_in"
	elif before >= CLOSE and after >= CLEAR and LateGame.minutes_left(_minute) <= 20:
		kind = &"goal_seals"
	elif names["other"] != "" and _rng.randf() < 0.5:
		kind = &"goal_set_up"
	_say(kind, Weight.BIG, team, names)


## A shot by `by` went wide, `is_close` or not.
func wide(by: PlayerMatchStats, is_close: bool, from: From) -> void:
	_wides[by.team] += 1
	var names := {"who": called(by.player_name), "count": _number(_wides[by.team])}
	if from == From.PENALTY:
		_say(&"penalty_missed", Weight.BIG, by.team, names)
	elif _is_late() and _lead_of(by.team) in [0, -1, -2]:
		_say(&"wide_late", Weight.BIG, by.team, names)
	elif _wides[by.team] in WIDES:
		_say(&"wides", Weight.USUAL, by.team, names)
	else:
		_say(&"wide_close" if is_close else &"wide", Weight.USUAL if is_close else Weight.SMALL, by.team, names)


## `keeper` stopped a shot, at full stretch if `is_great`. It is one of their saves already.
func saved(keeper: PlayerMatchStats, is_great: bool, from: From) -> void:
	var names := {"who": called(keeper.player_name), "count": _number(keeper.saves)}
	if from == From.PENALTY:
		_say(&"save_penalty", Weight.BIG, keeper.team, names)
	elif _is_late() and is_great:
		_say(&"save_late", Weight.BIG, keeper.team, names)
	elif keeper.saves >= SAVES_FROM:
		_say(&"save_again", Weight.USUAL, keeper.team, names)
	elif is_great:
		_say(&"save_great", Weight.USUAL, keeper.team, names)
	elif _rng.randf() < SAVE_CHANCE:
		_say(&"save", Weight.SMALL, keeper.team, names)


## `by` blocked a shot.
func blocked(by: PlayerMatchStats) -> void:
	_say(&"block", Weight.USUAL, by.team, {"who": called(by.player_name)})


## `by` won the ball when it was needed: near their own goal if `is_danger`, or else because it is so late.
func won_ball(by: PlayerMatchStats, is_danger: bool) -> void:
	if _is_late() or _rng.randf() < CLEARED_CHANCE:
		_say(&"cleared" if is_danger else &"won_late", Weight.SMALL, by.team, {"who": called(by.player_name)})


func penalty_given(team: int) -> void:
	_say(&"penalty", Weight.BIG, team)


## `who` has been shown the last of their cards.
func carded(who: PlayerMatchStats) -> void:
	var names := {"who": called(who.player_name)}
	match who.cards[-1]:
		Referee.Card.YELLOW: _say(&"yellow", Weight.USUAL, who.team, names)
		Referee.Card.BLACK:  _say(&"black", Weight.BIG, who.team, names)
		Referee.Card.RED:    _say(&"red" if who.has_straight_red() else &"red_second", Weight.BIG, who.team, names)


## `who` is back from the sin bin.
func came_back(who: PlayerMatchStats) -> void:
	_say(&"back_on", Weight.USUAL, who.team, {"who": called(who.player_name)})


func hurt(who: PlayerMatchStats) -> void:
	_say(&"hurt", Weight.USUAL, who.team, {"who": called(who.player_name)})


func shootout_started() -> void:
	_say(&"shootout", Weight.BIG, 0, {}, -1)


## A kick in the shoot-out by `taker` was a goal, or `is_saved` by `keeper`, or neither.
func shootout_kick(taker: PlayerMatchStats, keeper: PlayerMatchStats, is_goal: bool, is_saved: bool) -> void:
	var by := keeper if is_saved else taker
	_say(&"shootout_goal" if is_goal else &"shootout_saved" if is_saved else &"shootout_missed", Weight.BIG,
			by.team, {"who": called(by.player_name)})


## The last word on a match that `winner` won, or nobody did if it is -1.
func verdict(winner: int) -> String:
	if winner == -1:
		return _words(&"end_draw", _names(0))
	var by := absi(_lead)
	var names := _names(winner)
	if _furthest_behind[winner] >= WAY_BACK:
		names["count"] = _number(_furthest_behind[winner])
		return _words(&"end_comeback", names)
	return _words(&"end_point" if by <= 1 else &"end_close" if by <= CLOSE else &"end_rout" if by >= ROUT else &"end",
			names)


# ── Words ─────────────────────────────────────────────────────────────────────

## What a commentator calls a player: by surname, or by number in a team where nobody has a name.
static func called(player_name: String) -> String:
	if player_name.begins_with("No. "):
		return "number " + player_name.trim_prefix("No. ")
	return player_name.substr(player_name.find(" ") + 1)


static func gap_words(points: int) -> String:
	return "a point" if points == 1 else "%s points" % _number(points)


static func _number(n: int) -> String:
	return NUMBERS[n] if n < NUMBERS.size() else str(n)


## `text` with a capital at the start of every sentence.
static func _with_capitals(text: String) -> String:
	var out := ""
	var is_start := true
	for letter in text:
		out += letter.to_upper() if is_start else letter
		if letter != " ":
			is_start = letter in [".", "!", "?"]
	return out


func _names(team: int) -> Dictionary:
	return {"team": _teams[team], "rival": _teams[1 - team], "gap": gap_words(absi(_lead))}


## Say one of the lines for `kind`, about `team`. It goes in their colour, or in that of `colour`.
func _say(kind: StringName, weight: Weight, team: int, names: Dictionary = {}, colour: int = team) -> void:
	said.emit(_words(kind, _names(team).merged(names)), colour, weight)


func _words(kind: StringName, names: Dictionary) -> String:
	var lines: Array = _left.get(kind, [])
	if lines.is_empty():
		lines = CommentaryLines.LINES[kind].duplicate()
		if lines.size() > 1:
			lines.erase(_last.get(kind, ""))
		_left[kind] = lines
	var line: String = lines.pop_at(_rng.randi_range(0, lines.size() - 1))
	_last[kind] = line
	return _with_capitals(line.format(names))


# ── The state of the match ────────────────────────────────────────────────────

func _lead_of(team: int) -> int:
	return _lead if team == 0 else -_lead


func _leader() -> int:
	return 0 if _lead > 0 else 1


func _is_late() -> bool:
	return _is_late_with(_lead)


func _is_late_with(margin: int) -> bool:
	return CrowdMood.stakes(margin, _minute, _passion) >= LATE
