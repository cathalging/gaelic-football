extends SceneTree
## Runs SimSmokeTest from the command line. Exits 1 if the sim is not deterministic.
##
##   godot --headless --path . -s tests/sim_smoke_test_cli.gd

var _test := SimSmokeTest.new()


func _process(_delta: float) -> bool:
	if not _test.advance(1000.0):
		return false
	print(_test.report())
	quit(0 if _test.is_deterministic() else 1)
	return true
