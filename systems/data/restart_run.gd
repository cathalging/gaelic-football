extends Resource
class_name RestartRun
## One player's run while a kickout or a free is being taken. A team's runs are lists of these
## in TacticsData, so a tactics editor can change who runs, where and when. RestartRuns plays
## them out.
##
## Places are in px from the ball: x towards the goal being attacked, y towards the side of the
## pitch with more room (for a ball in the middle, down the screen).

## Who makes the run: 2 (corner back) to 15 (corner forward), or 0 for whoever is nearest to
## `wait_at`, which suits a free that could be anywhere.
@export_range(0, 15) var jersey: int = 0
## Where they stand before the run and between runs.
@export var wait_at := Vector2.ZERO
## Where they run to, to be available for the ball.
@export var run_to := Vector2.ZERO
## Seconds from the restart being given to the first run.
@export var start: float = 0.0
## Seconds from setting off to giving up and going back to `wait_at`. After a rest they go again.
@export var stay: float = 2.6


static func make(who: int, from: Vector2, to: Vector2, start_at: float) -> RestartRun:
	var run := RestartRun.new()
	run.jersey  = who
	run.wait_at = from
	run.run_to  = to
	run.start   = start_at
	return run
