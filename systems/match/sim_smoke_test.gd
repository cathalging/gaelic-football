class_name SimSmokeTest
extends RefCounted
## SimSmokeTest — a dev check for the headless sim: a few sample scorelines, a determinism
## check (same seed twice ⇒ identical result, event for event) and the average scoring rate,
## as a sanity read on whether results look GAA-shaped.
##
## A simulated match takes seconds, so nothing here blocks: call advance() once per frame
## with a time budget until it returns true, then read report(). F9 on the main menu drives
## it that way, and tests/sim_smoke_test_cli.gd runs it from the command line. Dropping the
## object cancels the run. Not part of shipping flow.

## Seeds simulated once each for the scorelines and the average.
const SEEDS: Array[int] = [1, 2, 3, 4, 5]
## Seed simulated a second time for the determinism check. Must be one of SEEDS.
const REPEAT_SEED := 1
## Ticks run between looks at the clock — well under a frame's worth of work.
const TICKS_PER_SLICE := 8

var _queue: Array[int] = []
var _results: Array[Dictionary] = []   # parallel to _queue
var _runner: MatchRunner = null


func _init() -> void:
	_queue.assign(SEEDS + [REPEAT_SEED])


## Work for about `budget_ms` milliseconds. Returns true once every match is done.
func advance(budget_ms: float) -> bool:
	var deadline := Time.get_ticks_usec() + int(budget_ms * 1000.0)
	while not is_done():
		if _runner == null:
			_runner = MatchRunner.new()
			_runner.begin(null, null, _queue[_results.size()])
		if _runner.step(TICKS_PER_SLICE):
			_results.append(_runner.result())
			_runner = null
		if Time.get_ticks_usec() >= deadline:
			break
	return is_done()


func is_done() -> bool:
	return _results.size() == _queue.size()


## Fraction of the whole run completed (0..1).
func progress() -> float:
	var current := _runner.progress() if _runner != null else 0.0
	return (float(_results.size()) + current) / float(_queue.size())


## True if the repeated seed gave exactly the same result. Meaningful once is_done().
func is_deterministic() -> bool:
	return is_done() and MatchReport.same_result(_results[SEEDS.find(REPEAT_SEED)], _results[-1])


## Multi-line printable report. Meaningful once is_done().
func report() -> String:
	var lines: Array[String] = ["── MatchRunner smoke test (even placeholder squads) ──"]
	for i in SEEDS.size():
		lines.append(_scoreline(SEEDS[i], _results[i]))
	lines.append("determinism (seed %d twice): %s" % [
		REPEAT_SEED, "OK — identical" if is_deterministic() else "MISMATCH!",
	])
	lines.append(_aggregate())
	return "\n".join(lines)


## One "Seed N: Home 1-12  Away 0-14  (26 scores)" line.
static func _scoreline(seed: int, r: Dictionary) -> String:
	var n: int = r["report"].events.size()
	return "seed %3d:  Home %s   Away %s   (%d score events)" % [
		seed, _score_str(r["home_score"]), _score_str(r["away_score"]), n,
	]


## GAA "G-PP" scoreline string from a {goals, points} score.
static func _score_str(score: Dictionary) -> String:
	return "%d-%02d" % [score["goals"], score["points"]]


## Average totals across SEEDS — a quick sanity read on the scoring rate.
func _aggregate() -> String:
	var home_total := 0.0
	var away_total := 0.0
	var home_goals := 0.0
	var away_goals := 0.0
	for i in SEEDS.size():
		var r := _results[i]
		home_total += _points_equiv(r["home_score"])
		away_total += _points_equiv(r["away_score"])
		home_goals += float(r["home_score"]["goals"])
		away_goals += float(r["away_score"]["goals"])
	var n := float(SEEDS.size())
	return "avg over %d fixtures:  Home %.1f pts (%.2f goals)  Away %.1f pts (%.2f goals)" % [
		SEEDS.size(), home_total / n, home_goals / n, away_total / n, away_goals / n,
	]


## A score's total in points (a goal is worth 3).
static func _points_equiv(score: Dictionary) -> float:
	return float(score["goals"]) * 3.0 + float(score["points"])
