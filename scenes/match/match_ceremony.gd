class_name MatchCeremony
extends Node2D
## MatchCeremony — what everyone does while there is no play: walking off at half time, huddles
## before extra time, and joy and despair at the end, with a cup after a final. PRESENTATION ONLY.
##
## The players of the match stay where they are, hidden, and PitchActors who look like them take
## their places until clear(). So nothing here can reach the match.

const JOG := 150.0
const DASH := 190.0
const TUNNEL := Vector2(46.0, -PitchGeometry.HALF_WIDTH - 14.0)   # one each side of the middle
const HUDDLE_AT := 230.0        # from halfway, in each team's own half
const HUDDLE_RADIUS := 44.0
const CAPTAIN := 7              # place in the team
const PODIUM_Y := -PitchGeometry.HALF_WIDTH + 62.0   # a cup is lifted in front of the main stand
const ROOM := 170.0             # losers keep this far from the winners
const CUP_AFTER := 5.0          # seconds from the final whistle until the cup goes up
const CHEER_EVERY := 1.2
const CONFETTI := 420
const CONFETTI_AREA := Vector2(260.0, 16.0)
const CONFETTI_HEIGHT := 210.0

var _crowd: Node2D
var _rng := RandomNumberGenerator.new()   # its own, so that the match's is left alone
var _hidden: Array = []
var _actors: Array[Array] = [[], []]      # PitchActors, home and away
var _winner := -1
var _cheer_in := 0.0
var _cup_in := INF
var _confetti: CPUParticles2D = null


func _init(crowd: Node2D) -> void:
	_crowd = crowd
	_rng.randomize()


func _ready() -> void:
	y_sort_enabled = true
	set_process(false)


## Both teams jog off to the dressing rooms.
func walk_off(players: Array) -> void:
	_take_places(players)
	for team in 2:
		for actor: PitchActor in _actors[team]:
			var door := Vector2(TUNNEL.x * (-1.0 if team == 0 else 1.0), TUNNEL.y)
			actor.leave_by(door, JOG * _rng.randf_range(0.9, 1.1), _rng.randf_range(0.0, 0.7))


## Each team comes together to talk before play goes on.
func huddle(players: Array) -> void:
	_take_places(players)
	for team in 2:
		var middle := Vector2(HUDDLE_AT * (-1.0 if team == 0 else 1.0), 0.0)
		var group := _actors[team]
		group.sort_custom(func(a: PitchActor, b: PitchActor) -> bool:
			return (a.position - middle).angle() < (b.position - middle).angle())
		for i in group.size():
			var at := middle + Vector2.RIGHT.rotated(TAU * i / group.size() - PI) * HUDDLE_RADIUS
			(group[i] as PitchActor).go_to(at, DASH, &"idle", middle, _rng.randf_range(0.2, 0.7))


## It is over. `winner` is 0, 1, or -1 for a draw; `has_cup` if they have won a competition.
## Returns the spot where the winners gather, for the camera.
func finish(players: Array, winner: int, has_cup: bool) -> Vector2:
	_take_places(players)
	_winner = winner
	if winner == -1:
		for actor: PitchActor in _actors[0] + _actors[1]:
			actor.perform(&"applaud", actor.position + Vector2(0.0, -100.0 if _rng.randf() < 0.6 else 100.0))
		return Vector2.INF
	set_process(true)
	var middle := Vector2.ZERO
	for actor: PitchActor in _actors[winner]:
		middle += actor.position / _actors[winner].size()
	middle = Vector2(clampf(middle.x, -380.0, 380.0), clampf(middle.y * 0.4, -80.0, 80.0))
	if has_cup:
		middle = Vector2(0.0, PODIUM_Y)
	_gather(_actors[winner], middle)
	for actor: PitchActor in _actors[1 - winner]:
		var away := actor.position - middle
		if away.length() < ROOM:   # leave them room
			actor.go_to(middle + (away.normalized() if away.length() > 1.0 else Vector2.DOWN) * ROOM, 70.0,
					&"dejected", Vector2.INF, 0.4)
		else:
			actor.perform(&"dejected")
	if has_cup:
		_cup_in = CUP_AFTER
		_confetti = _make_confetti(middle, _kit_of(players, winner))
		add_child(_confetti)
	return middle


## The match goes on: everyone is where they were.
func clear() -> void:
	set_process(false)
	for team in 2:
		for actor: PitchActor in _actors[team]:
			actor.queue_free()
		_actors[team] = []
	for p: Node2D in _hidden:
		p.visible = true
	_hidden = []


func _process(delta: float) -> void:
	_cheer_in -= delta
	if _cheer_in <= 0.0:
		_cheer_in = CHEER_EVERY
		_crowd.cheer(_winner, _cup_in <= 0.0 or _confetti == null)
	var before := _cup_in
	_cup_in -= delta
	if _cup_in <= 0.0 and before > 0.0:
		var captain: PitchActor = _actors[_winner][CAPTAIN]
		captain.held = MatchSprites.cup()
		captain.perform(&"lift", captain.position + Vector2(0.0, 100.0))
		_confetti.emitting = true


func _take_places(players: Array) -> void:
	clear()
	for t in players:
		var p := t as AIPlayer
		var actor := PitchActor.new(p.look, p.kit, p.shirt, p.global_position, p.facing, _rng.randf())
		add_child(actor)
		_actors[p.team].append(actor)
		p.visible = false
		_hidden.append(p)


## The captain in front and the rest in two rows behind, all facing the camera.
func _gather(team: Array, middle: Vector2) -> void:
	var places: Array[Vector2] = []
	for i in team.size() - 1:
		var row := i % 2
		var across := (i / 2 - (team.size() - 2) / 4.0) * 27.0 + row * 13.0
		places.append(middle + Vector2(across, -26.0 - 22.0 * row + absf(across) * 0.16))
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var others := team.filter(func(a: PitchActor) -> bool: return a != team[CAPTAIN])
	others.sort_custom(func(a: PitchActor, b: PitchActor) -> bool: return a.position.x < b.position.x)
	for i in others.size():
		(others[i] as PitchActor).go_to(places[i], DASH, &"celebrate", places[i] + Vector2(0.0, 100.0),
				_rng.randf_range(0.0, 0.4))
	(team[CAPTAIN] as PitchActor).go_to(middle, DASH, &"celebrate", middle + Vector2(0.0, 100.0), 0.1)


func _kit_of(players: Array, team: int) -> KitData:
	for t in players:
		if (t as AIPlayer).team == team and not (t as AIPlayer).is_keeper:
			return (t as AIPlayer).kit
	return KitData.new()


func _make_confetti(at: Vector2, kit: KitData) -> CPUParticles2D:
	var out := CPUParticles2D.new()
	out.emitting = false
	out.position = PitchProjection.ground(at) - Vector2(0.0, CONFETTI_HEIGHT)
	out.z_index = 3
	out.amount = CONFETTI
	out.lifetime = 5.0
	out.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	out.emission_rect_extents = CONFETTI_AREA
	out.direction = Vector2.DOWN
	out.spread = 60.0
	out.gravity = Vector2(6.0, 12.0)
	out.initial_velocity_min = 25.0
	out.initial_velocity_max = 60.0
	out.scale_amount_min = PixelLayer.PIXEL * 1.5
	out.scale_amount_max = PixelLayer.PIXEL * 2.5
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.colors = PackedColorArray([kit.primary, kit.secondary, Color.WHITE])
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 0.8])
	out.color_initial_ramp = ramp
	return out
