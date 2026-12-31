class_name TacticsEditor
extends VBoxContainer
## TacticsEditor — a team's formation, duties, instructions and runs, on a pitch. Used between
## matches by the career hub and during one by the match menu.
##
## It is handed what to show and reports every change as a TacticsEdits kind with its numbers
## (or a DecisionRules kind for saved tactics). Whoever carries it out calls show_team() again.

signal edited(kind: String, numbers: Array[int], words: Array[String])

const RUN_START_STEP := 2   # tenths of a second between the choices of when a run starts
## The kickout spot, and an example free. Runs are placed from the ball.
const BALL_AT: Array[Vector2] = [Vector2(-KickoutRules.SPOT_X, 0.0), Vector2(-60.0, -160.0)]
## Where the ball is when the board shows where players go with it, and without it.
const BALL_WITH := Vector2(150.0, 0.0)
const BALL_WITHOUT := Vector2(-250.0, 0.0)
const NEW_RUN: Array[int] = [0, 250, 0, 350, 120, 5]   # as TacticsEdits.SET_RUN has it
const HINTS: Array[String] = [
	"Drag players to where they line out, or press accept to pick one up. Arrows: gold with the ball, blue without it.",
	"Your changes count in the practice match at once. Look at an instruction to see what it does.",
	"Drag a player to where they wait, and the arrow to where they run. Runs repeat until the ball is kicked.",
	"An example free. The runs follow the ball, and flip over when it is on the other side of the pitch.",
	"",
]

var _tactics: TacticsData = null
var _players: Array = []          # 15 PlayerData, or fewer
var _kits: Array[KitData] = []    # outfield, goalkeeper
var _saved: Array[TacticsData] = []
var _can_save := true
var _tab := 0
var _picked := [5, -1, 0, 0]      # the selected spot of each tab with a board
var _briefs: Array[PlayerBrief] = []
var _who: Array[int] = []         # the jerseys offered for the selected run

@onready var _tabs: Array[Button] = [%FormationTab, %StyleTab, %KickoutsTab, %FreesTab, %SavedTab]


func _ready() -> void:
	for i in _tabs.size():
		_tabs[i].pressed.connect(_open.bind(i))
	for i in Formation.PRESETS.size():
		var button := Button.new()
		button.theme_type_variation = &"SmallButton"
		button.text = Formation.PRESETS[i]["name"]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_send.bind(TacticsEdits.SET_FORMATION, [i]))
		%Presets.add_child(button)
	# Straight down from the formations is the role, though the pitch beside them is nearer.
	for i in range(maxi(%Presets.get_child_count() - %Presets.columns, 0), %Presets.get_child_count()):
		%Presets.get_child(i).focus_neighbor_bottom = %Presets.get_child(i).get_path_to(%Duty)
	%Duty.focus_neighbor_top = %Duty.get_path_to(%Presets.get_child(-1))
	var starts: PackedStringArray = []
	for tenths in range(0, TacticsEdits.LATEST_START + 1, RUN_START_STEP):
		starts.append("%.1f s" % (tenths / 10.0))
	%Start.options = starts
	%Style.option_chosen.connect(func(choice: int, option: int) -> void:
		_send(TacticsEdits.SET_CHOICE, [choice, option]))
	_open(0)


## Show a team. `players` are its line-up in order, and `kits` the outfield and goalkeeper's.
## `saved` are the named tactics to choose from; with `can_save` false they can only be used.
func show_team(tactics: TacticsData, players: Array, kits: Array[KitData],
		saved: Array[TacticsData], can_save: bool = true) -> void:
	_tactics = tactics
	_players = players
	_kits = kits
	_saved = saved
	_can_save = can_save
	%SavedTab.visible = can_save or not saved.is_empty()
	%SaveLine.visible = can_save
	_refresh()


## Say who the team plays next, or plays now, to practise against. Null for nobody.
func show_opponent(opponent_name: String, tactics: TacticsData) -> void:
	%Style.show_opponent(opponent_name, tactics)


## True while a player or a run is being moved.
func is_busy() -> bool:
	return %Board.is_busy()


func _open(tab: int) -> void:
	_tab = tab
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == tab)
	%BoardPage.visible = tab in [0, 2, 3]
	%FormationSide.visible = tab == 0
	%Tests.visible = tab == 0
	%RunsSide.visible = tab in [2, 3]
	%Style.visible = tab == 1
	%SavedPage.visible = tab == 4
	_refresh()


func _refresh() -> void:
	if _tactics == null:
		return
	%Hint.text = HINTS[_tab]
	match _tab:
		0: _refresh_formation()
		1: %Style.show_tactics(_tactics, _kits[0].primary)
		4: _refresh_saved()
		_: _refresh_runs()


func _send(kind: String, numbers: Array, words: Array = []) -> void:
	var typed: Array[int] = []
	typed.assign(numbers)
	var typed_words: Array[String] = []
	typed_words.assign(words)
	edited.emit(kind, typed, typed_words)
	_refresh()   # shows it as it was if the edit was refused


# ── Formation ─────────────────────────────────────────────────────────────────

func _refresh_formation() -> void:
	var places := Formation.places_of(_tactics)
	var spots: Array[BoardSpot] = []
	for i in Formation.SIZE:
		var spot := _player_spot(i, Formation.on_pitch(places[i]))
		spot.is_fixed = i == 0
		spots.append(spot)
	%Board.ball = Vector2.INF
	_guide_board()
	%Board.show_spots(spots, _picked[0])
	var name := Formation.name_of(_tactics)
	var shape := Formation.shape_of(places)
	%Shape.text = shape if name == shape else "%s  %s" % [name, shape]
	%ShapeHelp.text = "Your own formation."
	%ShapeEffects.show_effects(TacticsEffects.of_formation(-1))
	for i in Formation.PRESETS.size():
		var is_this: bool = Formation.PRESETS[i]["name"] == name
		%Presets.get_child(i).set_pressed_no_signal(is_this)
		if is_this:
			%ShapeEffects.show_effects(TacticsEffects.of_formation(i),
					"" if i == 0 else TacticsEffects.NO_DIFFERENCE)
			%ShapeHelp.text = Formation.PRESETS[i]["help"]
	_refresh_player()


## Show where players go in play, from the same rules that the match moves them by.
func _guide_board() -> void:
	_briefs.assign(Formation.briefs(_tactics, TacticsData.new())[0])
	%Board.with_ball.clear()
	%Board.without_ball.clear()
	%Board.always_guided.clear()
	for i in Formation.SIZE:
		var place := _briefs[i].home
		%Board.with_ball.append(place if i == 0 else TeamPlanner.usual_spot(_briefs[i], _tactics,
				BALL_WITH, Vector2.RIGHT, true))
		%Board.without_ball.append(place if i == 0 else TeamPlanner.usual_spot(_briefs[i], _tactics,
				BALL_WITHOUT, Vector2.RIGHT, false))
		if _briefs[i].duty != Formation.Duty.BALANCED:
			%Board.always_guided.append(i)


func _refresh_player() -> void:
	var i: int = _picked[0]
	var place := Formation.places_of(_tactics)[i]
	%Player.text = "%d %s" % [i + 1, _name_of(i)]
	%PlaceName.text = Formation.place_name(i, place)
	%Duty.locked = i == 0
	%Duty.options = PackedStringArray(Formation.duty_names(Formation.line_of(i, place)))
	%Duty.selected = Formation.duty_of(_tactics, i) + 1
	%DutyHelp.text = "" if i == 0 else Formation.duty_help(Formation.line_of(i, place),
			Formation.duty_of(_tactics, i))
	%DutyEffects.show_effects(TacticsEffects.of_duty(Formation.line_of(i, place),
			Formation.duty_of(_tactics, i)), "" if Formation.duty_of(_tactics, i) == Formation.Duty.BALANCED \
			else TacticsEffects.NO_DIFFERENCE)
	if i > 0 and _briefs[i].marks and _briefs[i].opponent > 0:
		%PlaceName.text += ", marks number %d" % _briefs[i].opponent


func _on_duty_changed(index: int) -> void:
	_send(TacticsEdits.SET_DUTY, [_picked[0], index - 1])


# ── Kickouts and frees ────────────────────────────────────────────────────────

func _restart() -> TacticsEdits.Restart:
	return TacticsEdits.Restart.KICKOUT if _tab == 2 else TacticsEdits.Restart.FREE


## Two spots for each run: where the runner waits, then where they run to.
func _refresh_runs() -> void:
	var restart := _restart()
	var runs := TacticsEdits.runs_of(_tactics, restart)
	var spots: Array[BoardSpot] = []
	for run in runs:
		spots.append(_player_spot(run.jersey - 1, BALL_AT[restart] + run.wait_at))
		spots.append(BoardSpot.run_end(BALL_AT[restart] + run.run_to, spots.size() - 1))
	_picked[_tab] = clampi(_picked[_tab], 0, spots.size() - 1)
	%Board.ball = BALL_AT[restart]
	%Board.with_ball.clear()
	%Board.always_guided.clear()
	%Board.show_spots(spots, _picked[_tab])
	%RunsHeading.text = "Kickouts" if restart == TacticsEdits.Restart.KICKOUT else "Frees"
	%RunsHelp.text = "%s, %d runs" % ["Your own" if TacticsEdits.has_own_runs(_tactics, restart)
			else "Standard", runs.size()]
	if restart == TacticsEdits.Restart.FREE and not TacticsEdits.has_own_runs(_tactics, restart):
		%RunsHelp.text = "Standard, from midfield"   # nearer either goal they are others (RestartRuns.Where)
	%StandardRuns.disabled = not TacticsEdits.has_own_runs(_tactics, restart)
	%AddRun.disabled = runs.size() >= TacticsEdits.MAX_RUNS
	%RemoveRun.disabled = runs.size() == 1
	_refresh_run()


func _refresh_run() -> void:
	var runs := TacticsEdits.runs_of(_tactics, _restart())
	var run := runs[_picked[_tab] / 2]
	_who = [0]
	for jersey in range(2, Formation.SIZE + 1):
		if jersey == run.jersey or not runs.any(func(r: RestartRun) -> bool: return r.jersey == jersey):
			_who.append(jersey)
	var names: PackedStringArray = []
	for jersey in _who:
		names.append("Nearest" if jersey == 0 else "%d %s" % [jersey, _name_of(jersey - 1)])
	%Who.options = names
	%Who.selected = _who.find(run.jersey)
	%Start.selected = roundi(run.start * 10.0 / RUN_START_STEP)


## Send run `at` with some of its numbers changed. `changes` is by place in SET_RUN's numbers.
func _change_run(at: int, changes: Dictionary) -> void:
	var run := TacticsEdits.runs_of(_tactics, _restart())[at]
	var numbers := [_restart(), at, run.jersey, roundi(run.wait_at.x), roundi(run.wait_at.y),
			roundi(run.run_to.x), roundi(run.run_to.y), roundi(run.start * 10.0)]
	for i: int in changes:
		numbers[i] = changes[i]
	_send(TacticsEdits.SET_RUN, numbers)


func _on_who_changed(index: int) -> void:
	_change_run(_picked[_tab] / 2, {2: _who[index]})


func _on_start_changed(index: int) -> void:
	_change_run(_picked[_tab] / 2, {7: index * RUN_START_STEP})


func _on_add_run_pressed() -> void:
	var at := TacticsEdits.runs_of(_tactics, _restart()).size()
	_picked[_tab] = at * 2
	_send(TacticsEdits.SET_RUN, [_restart(), at] + NEW_RUN)


func _on_remove_run_pressed() -> void:
	_send(TacticsEdits.REMOVE_RUN, [_restart(), _picked[_tab] / 2])


func _on_standard_runs_pressed() -> void:
	_send(TacticsEdits.STANDARD_RUNS, [_restart()])


# ── The board ─────────────────────────────────────────────────────────────────

func _on_board_picked(index: int) -> void:
	_picked[_tab] = index
	if _tab == 0:
		_refresh_player()
	else:
		_refresh_run()


func _on_board_moved(index: int, place: Vector2) -> void:
	if _tab == 0:
		place = Formation.from_pitch(place)
		var problem := Formation.problem_with(TacticsEdits.moved(_tactics, index, place))
		_send(TacticsEdits.MOVE_PLACE, [index, roundi(place.x), roundi(place.y)])
		if problem != "":
			%Hint.text = problem
			UiAudio.play(&"back")
		return
	var offset := TacticsEdits.inside(place - BALL_AT[_restart()])
	var first := 3 if index % 2 == 0 else 5
	_change_run(index / 2, {first: roundi(offset.x), first + 1: roundi(offset.y)})


## The spot of the player at `index` in the line-up, or of nobody in particular for -1.
func _player_spot(index: int, place: Vector2) -> BoardSpot:
	if index < 0:
		return BoardSpot.player(place, "Any", LookData.new(), _kits[0])
	var look := Appearance.look_of(_players[index]) if index < _players.size() else LookData.new()
	# The keeper stands too near the full back for a name.
	return BoardSpot.player(place, "%d %s" % [index + 1, _name_of(index)] if index > 0 else "1", look,
			_kits[1 if index == 0 else 0])


func _name_of(index: int) -> String:
	return _players[index].display_name.get_slice(" ", 1) if index < _players.size() else ""


# ── Saved tactics ─────────────────────────────────────────────────────────────

func _refresh_saved() -> void:
	for child in %SavedList.get_children():
		child.queue_free()
	%Current.text = "Your team is using “%s”." % _tactics.title if _tactics.title != "" \
			else "The tactics your team is using now aren't saved."
	if %TitleEdit.text.is_empty():
		%TitleEdit.text = Formation.name_of(_tactics)
	for i in _saved.size():
		%SavedList.add_child(_saved_line(i))
	if _saved.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"SmallLabel"
		empty.text = "Nothing saved yet. Save one for each kind of opponent and switch between them."
		%SavedList.add_child(empty)
	%SaveButton.disabled = _saved.size() >= DecisionRules.MAX_SAVED \
			and not _saved.any(func(t: TacticsData) -> bool: return t.title == %TitleEdit.text)


func _saved_line(i: int) -> Control:
	var line := HBoxContainer.new()
	var label := Label.new()
	label.text = _saved[i].title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var shape := Label.new()
	shape.theme_type_variation = &"SmallLabel"
	shape.text = Formation.shape_of(Formation.places_of(_saved[i]))
	shape.custom_minimum_size.x = 160.0
	line.add_child(shape)
	var actions := [["Use", DecisionRules.USE_TACTICS]]
	if _can_save:
		actions += [["Rename", DecisionRules.RENAME_TACTICS], ["Delete", DecisionRules.DELETE_TACTICS]]
	for what: Array in actions:
		var button := Button.new()
		button.text = what[0]
		button.pressed.connect(_on_saved_pressed.bind(what[1], i))
		line.add_child(button)
	return line


func _on_saved_pressed(kind: String, i: int) -> void:
	(%SaveButton if _can_save else %SavedTab).grab_focus()   # the pressed button is about to go
	_send(kind, [i], [%TitleEdit.text] if kind == DecisionRules.RENAME_TACTICS else [])


func _on_save_pressed() -> void:
	_send(DecisionRules.SAVE_TACTICS, [], [%TitleEdit.text])


func _on_title_submitted(_text: String) -> void:
	_on_save_pressed()
	%SaveButton.grab_focus()
