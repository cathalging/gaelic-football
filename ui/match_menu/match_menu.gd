class_name MatchMenu
extends CanvasLayer
## The menu over a paused match, and the report at full time. The match scene opens it, which
## stops the game, and every button is reported as a signal. It keeps working while the game
## is paused.

signal resumed
signal leave_requested
## Only where can_start_again is set.
signal start_again_requested
## The manager wants a change: a MatchSquad order. Call show_team() again once it is carried out.
signal ordered(kind: String, numbers: Array[int])
## The manager of the other team wants the menu.
signal other_team_requested

## Seconds the report ignores buttons at full time, so that a press meant for the match
## doesn't skip it.
const FULL_TIME_GUARD := 0.8

## The match can be started again from here.
var can_start_again := false

## Leaving takes a second press when it would lose the match.
var _warning := ""
var _is_over := false

## Nav button → the panel it opens.
@onready var _panels: Dictionary[Button, Control] = {
	%StatsButton: %Report,
	%ControlsButton: %Controls,
	%BenchButton: %Bench,
	%TacticsButton: %Tactics,
	%TalkButton: %Talk,
}


func _ready() -> void:
	visible = false
	for button in _panels:
		button.pressed.connect(_open.bind(button))
	%Bench.ordered.connect(func(kind: String, numbers: Array[int]) -> void: ordered.emit(kind, numbers))
	%Talk.talked.connect(func(talk: int) -> void: ordered.emit(MatchSquad.HALF_TIME_TALK, [talk] as Array[int]))
	%Tactics.edited.connect(func(kind: String, numbers: Array[int], _words: Array[String]) -> void:
		ordered.emit(kind, numbers))


## Show the menu for a match in progress. `leave_warning` is shown on the first press of Leave;
## empty leaves at once. `colors` are the two teams' own, and `team` the side of whoever reads it,
## or -1.
func open(score: String, leave_warning: String, report: MatchReport, colors: Array[Color],
		team: int = -1) -> void:
	%Score.text = score
	_warning = leave_warning
	%AgainButton.visible = can_start_again
	%Note.text = ""
	%Report.show_report("", report, colors, _is_over, team)
	visible = true
	_open(%StatsButton)
	%ResumeButton.grab_focus()


## Say something under the score, such as why the match has stopped.
func tell(words: String) -> void:
	%Note.text = words


## Show the manager their own team, to change. Without this the menu has only the report. Where
## both teams have a manager, `club_name` says whose this is.
func show_team(squad: MatchSquad, minute: int, kits: Array[KitData], club_name: String = "") -> void:
	%Team.visible = club_name != ""
	%Team.text = club_name
	%OtherTeamButton.visible = club_name != ""
	%BenchButton.visible = true
	%TacticsButton.visible = true
	%TalkButton.visible = squad.can_talk() or squad.talk != -1
	%Talk.show_squad(squad)
	%Bench.show_squad(squad, minute)
	%Tactics.show_team(squad.tactics, squad.players, kits, squad.saved_tactics, false)


## Show a captain who is playing only what they can say to the team.
func show_talk(squad: MatchSquad) -> void:
	%TalkButton.visible = squad.can_talk() or squad.talk != -1
	%Talk.show_squad(squad)


## Go straight to the talk, if there is still something to say. Call after show_team().
func open_talk() -> void:
	if %TalkButton.visible and %Talk.can_talk():
		_open(%TalkButton)
		%Talk.focus_first()


## Let the manager practise against how the other team is playing.
func show_opponent(club_name: String, tactics: TacticsData) -> void:
	%Tactics.show_opponent(club_name, tactics)


## Show the final report, with nothing to do but leave.
func show_full_time(score: String, report: MatchReport, colors: Array[Color], team: int = -1) -> void:
	_is_over = true
	open(score, "", report, colors, team)
	%Title.text = "Full time"
	%ResumeButton.visible = false
	%StatsButton.visible = false
	%ControlsButton.visible = false
	%BenchButton.visible = false
	%TacticsButton.visible = false
	%TalkButton.visible = false
	%Team.visible = false
	%OtherTeamButton.visible = false
	%LeaveButton.text = "Continue"
	%LeaveButton.disabled = true
	await get_tree().create_timer(FULL_TIME_GUARD).timeout
	%LeaveButton.disabled = false
	%LeaveButton.grab_focus()


func close() -> void:
	if visible and not _is_over:
		visible = false
		resumed.emit()


func _input(event: InputEvent) -> void:
	if %Tactics.is_busy():
		return   # cancel puts back the player being moved
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func _open(button: Button) -> void:
	for other in _panels:
		other.button_pressed = other == button
		_panels[other].visible = other == button


func _on_other_team_pressed() -> void:
	other_team_requested.emit()


func _on_again_pressed() -> void:
	start_again_requested.emit()


func _on_leave_pressed() -> void:
	if _warning.is_empty():
		leave_requested.emit()
	else:
		%Note.text = _warning
		_warning = ""
