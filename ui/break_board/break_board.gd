class_name BreakBoard
extends CanvasLayer
## The scoreboard over the pitch while there is no play: at half time with who scored and the
## numbers so far, and at the end with just the result. The match scene shows and hides it.

const EDGE := 36       # px from the edge of the screen
const SCORERS := 5   # the most named for each team
const TOTALS: Array[Array] = [["Shots", &"shots"], ["Tackles won", &"tackles"], ["Passes", &"passes"]]

var _fade: Tween = null


## Who is playing and where, for the whole match. `occasion` can be null.
func set_match(names: Array[String], colours: Array[Color], occasion: MatchOccasion) -> void:
	for team in 2:
		var label: Label = [%HomeName, %AwayName][team]
		label.text = names[team]
		label.add_theme_color_override("font_color", colours[team])
	%Place.text = "" if occasion == null else ", ".join(
			[occasion.title, occasion.place].filter(func(part: String) -> bool: return part != ""))
	%Place.visible = %Place.text != ""


## Put the board up. `scores` are each team's [goals, points], `note` is a line under the score or
## "", `report` brings the scorers and numbers with it, or null, and `prompt` says how to go on.
## It is at the top of the screen, or low down to leave the main stand in view.
func show_break(title: String, scores: Array[Array], note: String, report: MatchReport, prompt: String,
		is_low: bool) -> void:
	%Title.text = title
	for team in 2:
		([%HomeScore, %AwayScore][team] as Label).text = "%d-%02d" % scores[team]
	%Note.text = note
	%Note.visible = note != ""
	%Prompt.text = prompt
	%Prompt.visible = prompt != ""
	%Details.visible = report != null
	if report != null:
		%HomeScorers.text = _scorers(report, 0)
		%AwayScorers.text = _scorers(report, 1)
		_show_totals(report)
	if _fade != null:
		_fade.kill()
	%Shade.color.a = 0.0
	visible = true
	%Panel.modulate.a = 0.0
	%Panel.set_anchors_and_offsets_preset(
			Control.PRESET_CENTER_BOTTOM if is_low else Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, EDGE)
	_fade = create_tween()
	_fade.tween_property(%Panel, "modulate:a", 1.0, 0.25)


## Go dark, so that everyone can take their places unseen.
func fade_out(seconds: float) -> void:
	_fade = create_tween()
	_fade.tween_property(%Shade, "color:a", 1.0, seconds)
	_fade.parallel().tween_property(%Panel, "modulate:a", 0.0, seconds)


## Take the board down and let the light back in.
func close(seconds: float) -> void:
	if _fade != null:
		_fade.kill()
	%Panel.modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(%Shade, "color:a", 0.0, seconds)
	_fade.tween_callback(hide)


## "S. Murphy 1-02" for each of a team's best scorers, one to a line.
func _scorers(report: MatchReport, team: int) -> String:
	var found := report.of_team(team).filter(func(s: PlayerMatchStats) -> bool: return s.goals + s.points > 0)
	found.sort_custom(func(a: PlayerMatchStats, b: PlayerMatchStats) -> bool:
		return a.goals * 3 + a.points > b.goals * 3 + b.points)
	var lines: Array[String] = []
	for s: PlayerMatchStats in found.slice(0, SCORERS):
		lines.append("%s  %d-%02d" % [MatchReportView.short_name(s.player_name), s.goals, s.points])
	if found.size() > SCORERS:
		lines.append("and %d more" % (found.size() - SCORERS))
	return "\n".join(lines) if not lines.is_empty() else "No scores"


func _show_totals(report: MatchReport) -> void:
	for child in %Totals.get_children():
		child.free()
	_add_total("%d%%" % report.home_possession, "Possession", "%d%%" % (100 - report.home_possession))
	for row in TOTALS:
		_add_total(str(report.total(0, row[1])), row[0], str(report.total(1, row[1])))


func _add_total(home: String, title: String, away: String) -> void:
	for text: String in [home, title, away]:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if text == title:
			label.theme_type_variation = &"SmallLabel"
		%Totals.add_child(label)
