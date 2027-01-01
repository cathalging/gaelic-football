extends SceneTree
## Checks formations: who lines out where, who marks whom, and that every formation and duty
## can be played with.
##   godot --headless --fixed-fps 60 --path . -s tests/formation_test_cli.gd

## Who marks whom when both teams line out the traditional way, as places in the line-up.
const USUAL_PAIRS := {1: 12, 2: 13, 3: 14, 4: 9, 5: 10, 6: 11, 7: 7, 8: 8}
const USUAL_RUN_ORDER := [12, 11, 14, 9, 13, 10]
const TICKS := 6000

var _failures := 0


func _init() -> void:
	_check_traditional()
	_check_presets()
	_check_problems()
	_check_duties()
	_check_saving()
	_check_halves()
	print("Formation checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check_traditional() -> void:
	var teams := Formation.briefs(TacticsData.new(), TacticsData.new())
	for team in 2:
		var pairs := {}
		var order := range(6)
		for i in Formation.SIZE:
			var b := teams[team][i] as PlayerBrief
			if b.marks:
				pairs[i] = b.opponent - 1
			if b.run_slot != -1:
				order[b.run_slot] = i
		_check("the usual marking", pairs == USUAL_PAIRS)
		_check("forwards take the usual turns to run", order == USUAL_RUN_ORDER)
	_check("it is called traditional", Formation.name_of(TacticsData.new()) == "Traditional"
			and Formation.shape_of(Formation.TRADITIONAL) == "3-3-2-3-3")


func _check_presets() -> void:
	for a in Formation.PRESETS.size():
		var t := _with(a)
		var name: String = Formation.PRESETS[a]["name"]
		_check("%s is allowed" % name, Formation.problem_with(t.positions) == "")
		_check("%s knows its name" % name, Formation.name_of(t) == name)
		for b in Formation.PRESETS.size():
			var teams := Formation.briefs(t, _with(b))
			var used := {}
			var both_ways := true
			for i in range(1, Formation.SIZE):
				var brief := teams[0][i] as PlayerBrief
				used[brief.opponent] = true
				both_ways = both_ways \
						and (teams[1][brief.opponent - 1] as PlayerBrief).opponent == i + 1
			_check("%s v %d: everyone has their own opponent" % [name, b],
					used.size() == 14 and both_ways)
		_check_plays(name, t)


## Three outfielders stay in each half, whoever leaves them short.
func _check_halves() -> void:
	var progress := PackedFloat32Array([-850.0, -500.0, -500.0, -500.0, -300.0, -300.0, -300.0, -90.0, -20.0,
			-60.0, -200.0, 200.0, 300.0, 400.0, -50.0])
	var is_busy := PackedByteArray()
	is_busy.resize(15)
	var orders := HalfwayRule.orders(progress, is_busy)
	_check("the last three up the pitch stay there", orders[11] == 1 and orders[12] == 1 and orders[13] == 1
			and orders.count(0) == 12)
	progress[12] = -10.0   # a person has brought them back over halfway
	is_busy[12] = 1
	orders = HalfwayRule.orders(progress, is_busy)
	_check("if one leaves, the nearest goes up instead", orders[8] == 1 and orders[12] == 0 and orders.count(1) == 3)
	var goes := HalfwayRule.keep(Vector2(120.0, 50.0), 1, -1.0)
	_check("and is sent just over halfway", goes == Vector2(-HalfwayRule.MARGIN, 50.0)
			and HalfwayRule.keep(Vector2(-120.0, 50.0), 1, -1.0) == Vector2(-120.0, 50.0))


## Players stay on the pitch and the match goes on.
func _check_plays(what: String, tactics: TacticsData) -> void:
	var club := ClubData.new()
	club.tactics = tactics
	var runner := MatchRunner.new()
	runner.begin(club, null, 7)
	runner.step(TICKS)
	var passes := 0
	for s in runner._recorder.report.players:
		passes += s.passes if s.team == 0 else 0
	var fine := true
	for p in runner._st.players:
		fine = fine and p.pos.is_finite() and absf(p.pos.x) < PitchGeometry.HALF_LENGTH + 100.0 and absf(p.pos.y) < 700.0
	_check("%s can be played with (%d passes)" % [what, passes], fine and passes > 5)


func _check_problems() -> void:
	var places := Formation.TRADITIONAL.duplicate()
	places[5] = Vector2(-630, 30)
	_check("players can't share a spot", Formation.problem_with(places) != "")
	places = Formation.TRADITIONAL.duplicate()
	places[5] = Vector2(-2000, 0)
	_check("or line out off the pitch", Formation.problem_with(places) != "")
	places = Formation.TRADITIONAL.duplicate()
	for i in range(4, 7):
		places[i].x = 0.0
	_check("a team needs backs", Formation.problem_with(places) != "")
	places = Formation.TRADITIONAL.duplicate()
	for i in range(9, 12):
		places[i].x = 0.0
	_check("and forwards", Formation.problem_with(places) != "")


func _check_duties() -> void:
	var t := TacticsData.new()
	t.duties.resize(Formation.SIZE)
	t.duties[4] = Formation.Duty.ATTACK
	t.duties[7] = Formation.Duty.ATTACK
	t.duties[12] = Formation.Duty.HOLD
	var team := Formation.briefs(TacticsData.new(), t)[1]
	var back := team[4] as PlayerBrief
	var middle := team[7] as PlayerBrief
	var forward := team[12] as PlayerBrief
	_check("an attacking back goes up the pitch and still marks",
			back.attack_home.x < back.home.x and back.marks and not back.is_forward())
	_check("an attacking midfielder joins the forwards", middle.is_forward() and middle.run_slot != -1)
	_check("a forward told to drop deep helps the defence", forward.defend_home.x > forward.home.x)
	_check_plays("A mix of duties", t)


func _check_saving() -> void:
	var career := CareerFactory.create("Kerry", 1)
	var t := career.managed_club.tactics
	t.positions = _with(2).positions
	t.duties.resize(Formation.SIZE)
	t.duties[4] = Formation.Duty.ATTACK
	var loaded := CareerStore.from_text(CareerStore.to_text(career)).managed_club.tactics
	_check("a formation is saved", loaded.positions == t.positions and loaded.duties == t.duties)
	var shapes := {}
	for club in career.clubs:
		shapes[Formation.name_of(club.tactics)] = true
	_check("other counties line out in different ways", shapes.size() >= 4)


func _with(preset: int) -> TacticsData:
	var t := TacticsData.new()
	t.positions.assign(Formation.PRESETS[preset]["places"])
	return t


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
