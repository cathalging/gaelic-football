extends SceneTree
## Checks the things that keep a match smooth: nothing is loaded from disk during play, and the grass is
## painted again a slice at a time.
## Run: godot --headless --fixed-fps 60 --path . -s tests/smooth_test_cli.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _match: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var config := MatchConfig.new()
	config.match_seed = 5
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	_check_loaded()
	await _check_grass()
	print("Smoothness checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_loaded() -> void:
	var missing := (PlayerFrames.ANIMATIONS + MatchOfficial.ANIMATIONS).filter(
			func(anim: StringName) -> bool: return not PlayerFrames._sheets.has(anim))
	_check("every animation is loaded before play starts (missing: %s)" % [missing], missing.is_empty())


func _check_grass() -> void:
	var grass: PixelLayer = _match._pitch._grass
	var steps := 0
	while not grass.is_processing() and steps < 400:
		await process_frame
		steps += 1
	_check("the grass is painted again as it wears", grass.is_processing())
	var painted := 0.0
	var widest := 0.0
	var frames := 0
	while grass.is_processing() and frames < 200:
		await process_frame
		frames += 1
		if grass._window.position.x <= painted + 0.5:
			painted = maxf(painted, grass._window.position.x + grass._window.size.x)
		widest = maxf(widest, grass._window.size.x)
	_check("all of it, with no gaps", is_equal_approx(painted, grass._view.size.x))
	_check("but never much in one frame (%d of %d px)" % [widest, grass._view.size.x], widest < grass._view.size.x * 0.1)


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
