class_name RoundSimulator
extends RefCounted
## RoundSimulator — simulates a round's matches on a background thread, one at a time.
##
## It is one thread on purpose: GDScript running on two threads slows both down, so more
## threads finish no sooner, and the played match loses frames. Pause it while a match is
## being played, and resume it in the menus. A paused match carries on where it stopped.
##
## Everything here is called from the main thread. The clubs in the queue must not change
## while it runs.

## Ticks between looks at the stop flag, a few milliseconds of work.
const TICKS_PER_SLICE := 8

var _queue: Array[FixtureData] = []
var _reacting: Array[Array] = []       # parallel to _queue: which teams the computer runs (home, away)
var _results: Array[Dictionary] = []   # parallel to _queue, as far as it has got
var _runner: MatchRunner = null
var _runner_progress := 0.0
var _thread: Thread = null
var _stop := false


## Add a match to the end of the queue. Call resume() to start work on it. `reacting` is for
## MatchRunner.begin().
func add(fixture: FixtureData, reacting: Array[bool] = [false, false]) -> void:
	if fixture in _queue:
		return
	pause()
	_queue.append(fixture)
	_reacting.append(reacting)


func resume() -> void:
	if _thread != null or is_done():
		return
	_stop = false
	_thread = Thread.new()
	_thread.start(_work, Thread.PRIORITY_LOW)


## Stop working, keeping what is done so far. Returns once the thread has ended.
func pause() -> void:
	if _thread == null:
		return
	_stop = true
	_thread.wait_to_finish()
	_thread = null


func is_done() -> bool:
	return _results.size() == _queue.size()


## Fraction of the queue simulated (0..1).
func progress() -> float:
	if _queue.is_empty():
		return 1.0
	return minf((_results.size() + _runner_progress) / _queue.size(), 1.0)


## Write the results to their fixtures. Call once is_done().
func apply() -> void:
	pause()
	for i in _queue.size():
		_queue[i].result = _results[i]
		_queue[i].played = true


func _work() -> void:
	while not _stop and not is_done():
		if _runner == null:
			var f := _queue[_results.size()]
			_runner = MatchRunner.new()
			_runner.begin(f.home, f.away, f.match_seed, ChampionshipRules.ending_of(f), _reacting[_results.size()])
		if _runner.step(TICKS_PER_SLICE):
			var result := _runner.result()
			_runner = null
			_runner_progress = 0.0
			_results.append(result)
		else:
			_runner_progress = _runner.progress()
