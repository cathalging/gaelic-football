class_name TacticsEdits
extends RefCounted
## TacticsEdits — every way a manager can change one TacticsData, as a kind and plain numbers.
##
## DecisionRules uses it for a club's tactics between matches and MatchSquad for a team's during
## one, so the tactics editor can report the same edits in both. Each function returns false,
## having changed nothing, if the edit isn't allowed: the numbers may come from another computer.

## A choice and an option from TacticsChoices.
const SET_CHOICE := "set_tactic"
## A place in Formation.PRESETS. Everyone's duty goes back to balanced.
const SET_FORMATION := "set_formation"
## A place in the line-up, and the x and y of its new spot.
const MOVE_PLACE := "move_place"
## A place in the line-up, and a Formation.Duty.
const SET_DUTY := "set_duty"
## RUN_NUMBERS numbers: Restart, the run's place in the list (its size to add one), the runner's
## jersey, wait_at x and y, run_to x and y, and the start in tenths of a second.
const SET_RUN := "set_run"
## Restart, and the run's place in the list.
const REMOVE_RUN := "remove_run"
## Restart. Goes back to the standard runs.
const STANDARD_RUNS := "standard_runs"

const KINDS: Array[String] = [SET_CHOICE, SET_FORMATION, MOVE_PLACE, SET_DUTY, SET_RUN, REMOVE_RUN,
		STANDARD_RUNS]

enum Restart { KICKOUT, FREE }

const RUN_NUMBERS := 8
const MAX_RUNS := 10
const LATEST_START := 40   # tenths of a second
## How far from the ball a run can be, in RestartRun's terms.
const RUN_AREA := Rect2(-300.0, -600.0, 1700.0, 1200.0)


static func apply(tactics: TacticsData, kind: String, numbers: Array[int]) -> bool:
	var done := false
	match kind:
		SET_CHOICE:
			done = numbers.size() == 2 and _set_choice(tactics, numbers[0], numbers[1])
		SET_FORMATION:
			done = numbers.size() == 1 and _set_formation(tactics, numbers[0])
		MOVE_PLACE:
			done = numbers.size() == 3 and _move(tactics, numbers[0], Vector2(numbers[1], numbers[2]))
		SET_DUTY:
			done = numbers.size() == 2 and _set_duty(tactics, numbers[0], numbers[1])
		SET_RUN:
			done = numbers.size() == RUN_NUMBERS and _set_run(tactics, numbers)
		REMOVE_RUN:
			done = numbers.size() == 2 and _remove_run(tactics, numbers[0], numbers[1])
		STANDARD_RUNS:
			done = numbers.size() == 1 and numbers[0] in Restart.values()
			if done:
				_own_runs(tactics, numbers[0]).clear()
	if done:
		tactics.title = ""   # no longer the one that was saved
		tactics.style = TeamStyle.Kind.NONE
	return done


## The runs a team makes, its own or the standard ones.
static func runs_of(tactics: TacticsData, restart: Restart) -> Array[RestartRun]:
	var own := _own_runs(tactics, restart)
	if not own.is_empty():
		return own
	return RestartRuns.standard_kickout() if restart == Restart.KICKOUT else RestartRuns.standard_free()


static func has_own_runs(tactics: TacticsData, restart: Restart) -> bool:
	return not _own_runs(tactics, restart).is_empty()


## A separate copy, sharing nothing that can be edited.
static func copy(tactics: TacticsData) -> TacticsData:
	var out := tactics.duplicate() as TacticsData
	out.positions = tactics.positions.duplicate()
	out.duties = tactics.duties.duplicate()
	for restart: Restart in Restart.values():
		var runs: Array[RestartRun] = []
		for run in _own_runs(tactics, restart):
			runs.append(run.duplicate())
		_set_runs(out, restart, runs)
	return out


## The team's places if the one at `index` moved to `spot`.
static func moved(tactics: TacticsData, index: int, spot: Vector2) -> Array[Vector2]:
	var places := Formation.places_of(tactics).duplicate()
	places[index] = Formation.inside(spot)
	return places


static func _set_choice(tactics: TacticsData, choice: int, option: int) -> bool:
	if choice < 0 or choice >= TacticsChoices.CHOICES.size() or option < 0 or option > 2:
		return false
	TacticsChoices.apply(tactics, choice, option)
	return true


static func _set_formation(tactics: TacticsData, preset: int) -> bool:
	if preset < 0 or preset >= Formation.PRESETS.size():
		return false
	tactics.positions.assign(Formation.PRESETS[preset]["places"] if preset > 0 else [])
	tactics.duties.clear()
	return true


static func _move(tactics: TacticsData, index: int, spot: Vector2) -> bool:
	if index < 1 or index >= Formation.SIZE:
		return false
	var places := moved(tactics, index, spot)
	if Formation.problem_with(places) != "":
		return false
	tactics.positions.assign(places)
	return true


static func _set_duty(tactics: TacticsData, index: int, duty: int) -> bool:
	if index < 1 or index >= Formation.SIZE or duty not in Formation.Duty.values():
		return false
	tactics.duties.resize(Formation.SIZE)
	tactics.duties[index] = duty
	return true


static func _set_run(tactics: TacticsData, n: Array[int]) -> bool:
	if n[0] not in Restart.values():
		return false
	var runs := runs_of(tactics, n[0])
	var at := n[1]
	var jersey := n[2]
	if at < 0 or at > runs.size() or at >= MAX_RUNS or n[7] < 0 or n[7] > LATEST_START:
		return false
	if jersey != 0 and (jersey < 2 or jersey > Formation.SIZE):
		return false
	for i in runs.size():
		if i != at and jersey != 0 and runs[i].jersey == jersey:
			return false   # nobody can make two runs at once
	var wait_at := Vector2(n[3], n[4])
	var run_to := Vector2(n[5], n[6])
	if wait_at != inside(wait_at) or run_to != inside(run_to):
		return false
	var run := RestartRun.make(jersey, wait_at, run_to, n[7] / 10.0)
	if at < runs.size():
		run.stay = runs[at].stay
		runs[at] = run
	else:
		runs.append(run)
	_set_runs(tactics, n[0], runs)
	return true


## A spot of a run moved to somewhere it is allowed to be.
static func inside(offset: Vector2) -> Vector2:
	return offset.clamp(RUN_AREA.position, RUN_AREA.end).round()


static func _remove_run(tactics: TacticsData, restart: int, at: int) -> bool:
	if restart not in Restart.values():
		return false
	var runs := runs_of(tactics, restart)
	if at < 0 or at >= runs.size() or runs.size() == 1:   # an empty list means the standard runs
		return false
	runs.remove_at(at)
	_set_runs(tactics, restart, runs)
	return true


static func _own_runs(tactics: TacticsData, restart: Restart) -> Array[RestartRun]:
	return tactics.kickout_runs if restart == Restart.KICKOUT else tactics.free_runs


static func _set_runs(tactics: TacticsData, restart: Restart, runs: Array[RestartRun]) -> void:
	if restart == Restart.KICKOUT:
		tactics.kickout_runs = runs
	else:
		tactics.free_runs = runs
