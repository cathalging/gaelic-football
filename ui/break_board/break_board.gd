class_name BreakBoard
extends CanvasLayer
## The scoreboard over the pitch while there is no play: at half time with who scored and the
## numbers so far, and at the end with just the result. The match scene shows and hides it.

const EDGE := 36       # px from the edge of the screen
const GAP := 12        # px above `stay_above`
const SCORERS := 5   # the most named for each team
const TOTALS: Array[Array] = [["Shots", &"shots"], ["Tackles won", &"tackles"], ["Passes", &"passes"]]

## Something at the foot of the screen to stay above while it is showing, such as the speed controls.
var stay_above: Control = null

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


## Put the board up. `scores` are both teams' as text, `note` is a line under them or "", and
## `prompt` says how to go on. `details` come from details_of(), or are empty for only the result.
## It is at the top of the screen, or low down to leave the main stand in view.
func show_break(title: String, scores: Array, note: String, details: Array, prompt: String,
		is_low: bool) -> void:
	%Title.text = title
	for team in 2:
		var score: Label = [%HomeScore, %AwayScore][team]
		score.text = scores[team]
		score.visible = score.text != ""
	%Note.text = note
	%Note.visible = note != ""
	%Prompt.text = prompt
	%Prompt.visible = prompt != ""
	%Details.visible = not details.is_empty()
	if not details.is_empty():
		%HomeScorers.text = details[0]
		%AwayScorers.text = details[1]
		_show_totals(details.slice(2))
	if _fade != null:
		_fade.kill()
	%Shade.color.a = 0.0
	visible = true
	%Panel.modulate.a = 0.0
	var edge := EDGE
	if is_low and stay_above != null and stay_above.is_visible_in_tree():
		edge = ceili(get_viewport().get_visible_rect().size.y - stay_above.get_global_rect().position.y) + GAP
	%Panel.set_anchors_and_offsets_preset(
			Control.PRESET_CENTER_BOTTOM if is_low else Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, edge)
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


## What the board shows of a report, as text: each team's scorers, and then for each number the home
## team's, what it is and the away team's.
static func details_of(report: MatchReport) -> Array:
	var out := [_scorers(report, 0), _scorers(report, 1), "%d%%" % report.home_possession, "Possession",
			"%d%%" % (100 - report.home_possession)]
	for row in TOTALS:
		out.append_array([str(report.total(0, row[1])), row[0], str(report.total(1, row[1]))])
	return out


## "S. Murphy 1-02" for each of a team's best scorers, one to a line.
static func _scorers(report: MatchReport, team: int) -> String:
	var found := report.of_team(team).filter(func(s: PlayerMatchStats) -> bool: return s.goals + s.points > 0)
	found.sort_custom(func(a: PlayerMatchStats, b: PlayerMatchStats) -> bool:
		return a.goals * 3 + a.points > b.goals * 3 + b.points)
	var lines: Array[String] = []
	for s: PlayerMatchStats in found.slice(0, SCORERS):
		lines.append("%s  %d-%02d" % [MatchReportView.short_name(s.player_name), s.goals, s.points])
	if found.size() > SCORERS:
		lines.append("and %d more" % (found.size() - SCORERS))
	return "\n".join(lines) if not lines.is_empty() else "No scores"


func _show_totals(cells: Array) -> void:
	for child in %Totals.get_children():
		child.free()
	for i in cells.size():
		var label := Label.new()
		label.text = cells[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i % 3 == 1:
			label.theme_type_variation = &"SmallLabel"
		%Totals.add_child(label)
