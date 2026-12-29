extends SceneTree
## Checks what is seen and felt when players meet, and that none of it changes a match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/impact_test_cli.gd
## Exits with code 1 if any check fails.

const STEPS := 60 * 60   # of a match, played with the impacts and without
const KIND := MatchImpacts.Kind


## A seat with a controller that notes how it is shaken.
class Pad extends PlayerInput:
	var shaken := 0

	func rumble(_weak: float, _strong: float, _seconds: float) -> void:
		shaken += 1


var _match: Node = null
var _impacts: MatchImpacts = null
var _seen: Array[Array] = []
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _open()
	await _check_rocked()
	await _check_landing()
	await _check_shoulders()
	await _check_bursts()
	_check_rumble()
	_check_cue()
	_match.free()
	var with := await _play(true)
	var without := await _play(false)
	_check("a minute plays out the same without any of it", with == without)
	print("Impact checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _open() -> void:
	_seen.clear()
	var config := MatchConfig.new()
	config.match_seed = 5
	root.get_node("GameManager").match_config = config
	_match = load("res://scenes/match/MatchScene.tscn").instantiate()
	root.add_child(_match)
	_impacts = _match._impacts
	_impacts.cued.connect(func(_what: StringName, args: Array) -> void: _seen.append(args))
	await _steps(3)


## Two opponents alone, with the match itself stopped.
func _pair() -> Array[AIPlayer]:
	_match.set_physics_process(false)
	var pair: Array[AIPlayer] = [_match._team_a[8], _match._team_b[8]]
	for p: AIPlayer in _match._all_players():
		p.frozen = p not in pair
		p._stun_timer = 0.0
		p.is_carrying = false
		p.set_physics_process(false)
		p.velocity = Vector2.ZERO
		p.global_position = Vector2(-700.0 + p.jersey * 40.0, 300.0 + p.team * 60.0)
	pair[0].global_position = Vector2.ZERO
	pair[1].global_position = Vector2(19.0, 0.0)
	_seen.clear()
	for i in _impacts._waits.size():
		_impacts._waits[i] = 0.0
		_impacts._velocities[i] = Vector2.ZERO
	return pair


func _check_rocked() -> void:
	var pair := _pair()
	pair[0].facing = Vector2.RIGHT
	_impacts.strike(KIND.TACKLE, pair[0], pair[1])
	pair[0].apply_stun(0.6)
	await _steps(4)
	_check("somebody tackled from in front staggers back", pair[0]._render.animator.anim == &"stagger_back")
	_check("and is drawn knocked away from it", pair[0]._render._rock_now().x < -0.3)
	_check("the tackler is jolted the other way", pair[1]._render._rock_now().x > 0.0)
	_check("nobody has moved", pair[0].global_position == Vector2.ZERO)
	await _steps(40)
	_check("then they are back on their spot", pair[0]._render._rock_now() == Vector2.ZERO)
	pair[0].facing = Vector2.LEFT
	pair[0].apply_stun(0.6)
	_impacts.strike(KIND.TACKLE, pair[0], pair[1])
	await _steps(4)
	_check("from behind they stumble forward", pair[0]._render.animator.anim == &"stagger_forward")


func _check_landing() -> void:
	var pair := _pair()
	pair[0].fall(Vector2.RIGHT)
	var step := 1.0 / 60.0
	for i in 60:
		pair[0]._down_time -= step
		_impacts.watch(null, true, step)
	_check("a fall lands once", _seen.map(func(args: Array) -> int: return args[0]) == [KIND.LANDING])
	pair[0].get_up()
	_impacts.watch(null, true, step)


func _check_shoulders() -> void:
	_check("two opponents at full tilt are a shoulder", await _meet(200.0, -150.0) == 1)
	_check("jogging into somebody isn't", await _meet(60.0, 0.0) == 0)
	_check("nor is running away from them", await _meet(-200.0, 150.0) == 0)
	var pair := _pair()
	var mate: AIPlayer = _match._team_a[9]
	pair[1].global_position = Vector2(400.0, 0.0)
	mate.global_position = Vector2(19.0, 0.0)
	_check("nor are team-mates", _shoulders(pair[0], mate, 200.0, -150.0) == 0)


func _meet(pace: float, other_pace: float) -> int:
	var pair := _pair()
	return _shoulders(pair[0], pair[1], pace, other_pace)


## How many shoulders are seen in ten steps in which they run at each other.
func _shoulders(a: AIPlayer, b: AIPlayer, pace: float, other_pace: float) -> int:
	a.velocity = Vector2(pace, 0.0)
	b.velocity = Vector2(other_pace, 0.0)
	for i in 10:
		_impacts.watch(a, true, 1.0 / 60.0)
	return _seen.filter(func(args: Array) -> bool: return args[0] == KIND.SHOULDER).size()


func _check_bursts() -> void:
	var pair := _pair()
	for i in 30:
		_impacts.strike(KIND.TACKLE, pair[0], pair[1])
	await _steps(2)
	_check("there is never too much turf in the air (%d)" % _impacts.get_child_count(),
			_impacts.get_child_count() == MatchImpacts.MOST_BURSTS)
	await _steps(120)
	_check("and it is all gone soon after", _impacts.get_child_count() == 0)


func _check_rumble() -> void:
	var pair := _pair()
	var pad := Pad.new()
	pad.controlled = pair[0]
	var slots: Array = _match._slots.duplicate()
	_match._slots.assign([pad])
	var settings: GameSettings = root.get_node("GameManager").settings
	var before := settings.rumble
	settings.rumble = true
	_impacts.strike(KIND.TACKLE, pair[0], pair[1])
	_check("a controller shakes when its player is tackled", pad.shaken == 1)
	_impacts.strike(KIND.TACKLE, pair[1], pair[0])
	_check("and when they make the tackle", pad.shaken == 2)
	_impacts.strike(KIND.TACKLE, _match._team_b[3], _match._team_a[3])
	_check("but not for anybody else's", pad.shaken == 2)
	settings.rumble = false
	_impacts.strike(KIND.TACKLE, pair[0], pair[1])
	_check("nor with rumble turned off", pad.shaken == 2)
	settings.rumble = before
	_match._slots.assign(slots)
	pad.free()


## It goes to other computers as JSON, which has no whole numbers.
func _check_cue() -> void:
	_pair()
	_impacts.strike(KIND.BLOCK, _match._team_a[8], _match._team_b[8], 1.0, _match._ball)
	var sent: Array = JSON.parse_string(JSON.stringify(_seen[0]))
	var bursts := _impacts.get_child_count()
	_impacts.callv(&"hit", sent)
	_check("a guest can show it", &"hit" in load("res://scenes/match/match_broadcast.gd").CUES["Impacts"] and _impacts.get_child_count() == bursts + 1)
	_impacts.callv(&"hit", [99, 400, -7, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
	_check("and nonsense shows nothing", _impacts.get_child_count() == bursts + 1)


## Where everybody is through a minute of a match.
func _play(shown: bool) -> int:
	await _steps(10)   # so that nothing is left of the match before
	await _open()
	if not shown:
		_impacts._players = []
	var out := 0
	for i in STEPS:
		await physics_frame
		if i % 10 == 0:
			for p: AIPlayer in _match._all_players():
				out = hash([out, p.global_position])
			out = hash([out, _match._ball.global_position])
	if shown:
		_check("there is something to see in it (%d)" % _seen.size(), _seen.size() > 0)
	_match.free()
	return out


func _steps(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
