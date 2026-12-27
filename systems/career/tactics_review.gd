class_name TacticsReview
extends RefCounted
## TacticsReview — what a match's numbers say about each team's tactics, for the match menu and the
## report. Everything here is counted from the match (see TeamMatchStats), never guessed.

## One line that compares the teams. `choice` is the place in TacticsChoices it belongs to, or -1.
class Row:
	var choice := -1
	var title := ""
	var values: Array[String] = ["", ""]

	func _init(of_choice: int, about: String, home: String, away: String) -> void:
		choice = of_choice
		title = about
		values = [home, away]


## Something worth telling a manager. `good` is 1 or -1.
class Note:
	var text := ""
	var good := 0

	func _init(what: String, is_good: int) -> void:
		text = what
		good = is_good


const MOST_NOTES := 4


static func has_numbers(report: MatchReport) -> bool:
	return report != null and report.teams.size() == 2


## A line or two for each instruction with something to count, in the order they are shown.
static func rows(report: MatchReport) -> Array[Row]:
	var a := report.teams[0]
	var b := report.teams[1]
	return [
		Row.new(8, "Kickouts kept", _of(a.kickouts_won, a.kickouts), _of(b.kickouts_won, b.kickouts)),
		Row.new(8, "Kickouts that went long", _of(a.long_kickouts, a.kickouts), _of(b.long_kickouts, b.kickouts)),
		Row.new(4, "Passes that were kicked", _share(a.kick_passes, a.kick_passes + a.hand_passes),
				_share(b.kick_passes, b.kick_passes + b.hand_passes)),
		Row.new(1, "Shots", str(report.total(0, &"shots")), str(report.total(1, &"shots"))),
		Row.new(5, "Shots that scored", _scored(report, 0), _scored(report, 1)),
		Row.new(5, "Two-pointers", str(report.total(0, &"two_pointers")), str(report.total(1, &"two_pointers"))),
		Row.new(5, "Average distance of a shot", _distance(report, 0), _distance(report, 1)),
		Row.new(0, "Balls won in the other half", str(a.balls_won_high), str(b.balls_won_high)),
		Row.new(0, "Scored soon after winning it", _points(a.quick_scores), _points(b.quick_scores)),
		Row.new(6, "Balls won", str(a.balls_won), str(b.balls_won)),
		Row.new(6, "Frees given away", str(report.total(0, &"fouls")), str(report.total(1, &"fouls"))),
		Row.new(-1, "Energy left", "%d%%" % a.energy, "%d%%" % b.energy),
	]


## The clearest things that went well or badly for `team`, the most telling first.
static func notes(report: MatchReport, team: int) -> Array[Note]:
	var us := report.teams[team]
	var them := report.teams[1 - team]
	var found: Array[Array] = []   # [how telling, note]
	if us.kickouts >= 4:
		var kept := float(us.kickouts_won) / us.kickouts
		if kept < 0.5:
			found.append([(0.6 - kept) * 5.0, Note.new("You lost %d of your %d kickouts." % [
					us.kickouts - us.kickouts_won, us.kickouts], -1)])
		elif kept > 0.8:
			found.append([(kept - 0.6) * 4.0, Note.new("You kept %d of your %d kickouts." % [
					us.kickouts_won, us.kickouts], 1)])
	if them.kickouts >= 4 and them.kickouts_won < them.kickouts * 0.5:
		found.append([1.2, Note.new("You won %d of their %d kickouts." % [
				them.kickouts - them.kickouts_won, them.kickouts], 1)])
	if them.quick_scores >= 3:
		found.append([them.quick_scores / 3.0, Note.new(
				"They scored %s soon after taking the ball off you." % _points(them.quick_scores), -1)])
	if us.quick_scores >= 3:
		found.append([us.quick_scores / 3.0, Note.new(
				"You scored %s soon after winning the ball." % _points(us.quick_scores), 1)])
	var shots := report.total(team, &"shots")
	if shots >= 5:
		var scores := report.scores(team)
		var rate := float(scores) / shots
		if rate < 0.55:
			found.append([(0.8 - rate) * 3.0, Note.new("Only %d of your %d shots scored, from %s out on average." % [
					scores, shots, _distance(report, team)], -1)])
		elif rate > 0.85:
			found.append([(rate - 0.6) * 3.0, Note.new("%d of your %d shots scored." % [scores, shots], 1)])
	var difference := us.balls_won - them.balls_won
	if absi(difference) >= 3:
		found.append([absi(difference) / 4.0, Note.new("You took the ball off them %d times, and they took it off you %d times."
				% [us.balls_won, them.balls_won], signi(difference))])
	if absi(us.energy - them.energy) >= 5:
		found.append([absi(us.energy - them.energy) / 7.0, Note.new(
				"Your players have %d%% energy left, and theirs %d%%." % [us.energy, them.energy],
				signi(us.energy - them.energy))])
	if report.total(team, &"fouls") >= 3:
		found.append([1.0, Note.new("You gave away %d frees." % report.total(team, &"fouls"), -1)])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var out: Array[Note] = []
	for pair in found.slice(0, MOST_NOTES):
		out.append(pair[1])
	return out


## The name of the option a team was using, or "" if the report doesn't say.
static func option_of(report: MatchReport, team: int, choice: int) -> String:
	var used := report.teams[team].instructions
	return TacticsChoices.CHOICES[choice]["options"][used[choice]] if choice >= 0 and choice < used.size() else ""


static func _of(count: int, out_of: int) -> String:
	return "%d of %d" % [count, out_of]


static func _share(count: int, out_of: int) -> String:
	return "%d%%" % roundi(100.0 * count / out_of) if out_of > 0 else "-"


static func _points(count: int) -> String:
	return "%d point%s" % [count, "" if count == 1 else "s"]


static func _scored(report: MatchReport, team: int) -> String:
	return _of(report.scores(team), report.total(team, &"shots"))


static func _distance(report: MatchReport, team: int) -> String:
	var shots := report.total(team, &"shots")
	return "%d m" % roundi(float(report.teams[team].shot_metres) / shots) if shots > 0 else "-"
