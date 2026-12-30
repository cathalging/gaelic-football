class_name MatchCeremony
extends Node2D
## MatchCeremony — all that is seen while there is no play: the board, the parade before a final,
## players walking off at half time, huddles before extra time, and joy and despair at the end, with
## a cup after a final.
## PRESENTATION ONLY. The match scene says when each starts and ends.
##
## The players of the match stay where they are, hidden, and PitchActors who look like them take
## their places until go_on(). So nothing here can reach the match.

const JOG := 150.0
const DASH := 190.0
const TUNNEL := Vector2(46.0, -PitchGeometry.HALF_WIDTH - 14.0)   # one each side of the middle
const HUDDLE_AT := 230.0        # from halfway, in each team's own half
const HUDDLE_RADIUS := 44.0
const USUAL_CAPTAIN := 7        # place in the team, where nobody has picked one
const PODIUM_Y := -PitchGeometry.HALF_WIDTH + 62.0   # a cup is lifted in front of the main stand
const ROOM := 170.0             # losers keep this far from the winners
const CUP_AFTER := 5.0          # seconds from the final whistle until the cup goes up
const CHEER_EVERY := 1.2
const CONFETTI := 420
const CONFETTI_AREA := Vector2(260.0, 16.0)
const CONFETTI_HEIGHT := 210.0

# Before a final both teams walk behind a band, side by side, past the main stand.
const BAND_ROWS := 4
const BAND_FILES := 3
const BAND_GAP := 50.0          # between people side by side in the band …
const TEAM_GAP := 78.0          # … and between the two teams
const ROW_GAP := 25.0           # from one person to the next behind
const PARADE_Y := -PitchGeometry.HALF_WIDTH + 84.0
const PARADE_FROM := -40.0      # where the front of the band sets off
const PARADE_PACE := 50.0       # in step with the drums (see parade in make_sounds.py)
const PARADE_ZOOM := 2.3
const BAND_LEVEL := -9.0        # dB

const VIEW := Vector2(0.0, -110.0)   # what the camera looks at in a break, and how closely
const VIEW_ZOOM := 1.0
const WIN_ZOOM  := 2.3
const CUP_ZOOM  := 3.2
const FADE := 0.4

# After a goal.
const GOAL_ZOOM := 4.2
const GOAL_PACE := 3.5          # how quickly the camera gets to the scorer
const GOAL_RUN := 150.0         # flat px the scorer runs
const GOAL_FRIENDS := 5         # who run to them
const GOAL_GATHER := 1.1        # seconds they have to get there, if …
const GOAL_FASTEST := 300.0     # … they can
const GOAL_GROUP := 30.0        # how near they get

## This was shown, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)

## How to go on, for whoever plays at this computer, or "".
var prompt := ""
## How to talk to the team at half time, for a manager at this computer, or "".
var talk_prompt := ""

var _players: Array = []
var _crowd: Node2D
var _camera: BroadcastCamera
var _hud: HUD
var _board: BreakBoard
var _rng := RandomNumberGenerator.new()   # its own, so that the match's is left alone
## The place in the team of each captain, who leads the parade and lifts the cup.
var captains: Array[int] = [USUAL_CAPTAIN, USUAL_CAPTAIN]
var _hidden: Array = []
var _actors: Array[Array] = [[], []]      # PitchActors, home and away
var _actor_of: Dictionary[AIPlayer, PitchActor] = {}
var _winner := -1
var _cheer_in := 0.0
var _cup_in := INF
var _confetti: CPUParticles2D = null
var _band: AudioStreamPlayer = null


func _ready() -> void:
	_rng.randomize()
	set_process(false)


## `players` are everyone in the match.
func set_up(players: Array, crowd: Node2D, camera: BroadcastCamera, hud: HUD, board: BreakBoard) -> void:
	_players = players
	_crowd = crowd
	_camera = camera
	_hud = hud
	_board = board


## Before a final: the teams follow a band around the pitch. `note` goes under their names.
func show_parade(note: String) -> void:
	cued.emit(&"show_parade", [note])
	_start_break(Vector2(0.0, PARADE_Y), PARADE_ZOOM)
	_board.show_break("The teams parade", ["v", ""], note, [], prompt, true)
	_parade()
	_band = AudioStreamPlayer.new()
	_band.stream = SoundTakes.loop(&"parade")
	_band.volume_db = BAND_LEVEL
	_band.bus = CrowdAudio.BUS
	add_child(_band)
	_band.play()


## Half time: both teams walk off, and the board has the numbers so far. Arguments are as for
## BreakBoard.show_break().
func show_half_time(title: String, scores: Array, details: Array) -> void:
	cued.emit(&"show_half_time", [title, scores, details])
	_start_break(VIEW, VIEW_ZOOM)
	_board.show_break(title, scores, "", details,
			". ".join([prompt, talk_prompt].filter(func(part: String) -> bool: return part != "")), true)
	_walk_off()


## A short break in which the teams stay on the pitch.
func show_huddles(title: String, scores: Array, note: String) -> void:
	cued.emit(&"show_huddles", [title, scores, note])
	_start_break(VIEW, VIEW_ZOOM)
	_board.show_break(title, scores, note, [], prompt, false)
	_huddle()


## It is over. `winner` is 0, 1, or -1 for a draw; `has_cup` if they have won a competition.
func show_ending(title: String, scores: Array, note: String, winner: int, has_cup: bool) -> void:
	cued.emit(&"show_ending", [title, scores, note, winner, has_cup])
	_board.show_break(title, scores, note, [], prompt if has_cup else "", has_cup)
	var spot := _finish(winner, has_cup)
	if spot.is_finite():
		_start_break(spot, CUP_ZOOM if has_cup else WIN_ZOOM)
	else:
		_start_break(VIEW, VIEW_ZOOM)


## A goal by the player at `scorer` in the list of everybody: they run off, those near them follow, and
## heads go down on the other side.
func show_goal(scorer: int) -> void:
	cued.emit(&"show_goal", [scorer])
	if scorer < 0 or scorer >= _players.size() or (_players[scorer] as AIPlayer).is_off:
		return
	_take_places()
	var hero := _players[scorer] as AIPlayer
	var actor := _actor_of[hero]
	# Towards the camera if there is room, and away from the goal.
	var way := Vector2(-0.6 * signf(hero.global_position.x), 1.0 if hero.global_position.y < 220.0 else -0.25)
	var spot := actor.position + way.normalized() * GOAL_RUN
	actor.go_to(spot, DASH, &"celebrate", spot + Vector2(0.0, 100.0))
	var friends := _actors[hero.team].filter(func(a: PitchActor) -> bool:
		return a != actor and a != _actors[hero.team][0])
	friends.sort_custom(func(a: PitchActor, b: PitchActor) -> bool:
		return a.position.distance_squared_to(spot) < b.position.distance_squared_to(spot))
	for i in friends.size():
		var friend := friends[i] as PitchActor
		if i < GOAL_FRIENDS:   # behind and beside, so that the scorer is seen
			var at := spot + Vector2.LEFT.rotated(PI * i / (GOAL_FRIENDS - 1.0)) * GOAL_GROUP
			var pace := clampf(friend.position.distance_to(at) / GOAL_GATHER, DASH, GOAL_FASTEST)
			friend.go_to(at, pace * _rng.randf_range(1.0, 1.1), &"celebrate", spot, _rng.randf_range(0.0, 0.2))
		else:
			friend.perform(&"celebrate" if _rng.randf() < 0.6 else &"applaud", spot)
	for other: PitchActor in _actors[1 - hero.team]:
		other.perform(&"dejected")
	_camera.rest_on(spot + Vector2(0.0, -50.0), GOAL_ZOOM, GOAL_PACE)


## The replay or the kickout comes next.
func end_goal() -> void:
	cued.emit(&"end_goal", [])
	_clear()
	_camera.follow_play()


## Go dark, FADE seconds before go_on().
func fade_out() -> void:
	cued.emit(&"fade_out", [])
	_board.fade_out(FADE)


## Play goes on, with everyone where they are in the match.
func go_on() -> void:
	cued.emit(&"go_on", [])
	_clear()
	_camera.follow_play()
	_hud.set_break(false)
	_board.close(FADE)


func _start_break(spot: Vector2, zoomed: float) -> void:
	_hud.set_break(true)
	_camera.rest_on(spot, zoomed)


## Both teams jog off to the dressing rooms.
func _walk_off() -> void:
	_take_places()
	for team in 2:
		for actor: PitchActor in _actors[team]:
			var door := Vector2(TUNNEL.x * (-1.0 if team == 0 else 1.0), TUNNEL.y)
			actor.leave_by(door, JOG * _rng.randf_range(0.9, 1.1), _rng.randf_range(0.0, 0.7))


## The band in front, then each team in a file of its own behind its captain.
func _parade() -> void:
	_take_places()
	var kit := Appearance.make_kit(KitData.Pattern.PLAIN, Appearance.NAVY, Appearance.GOLD,
			Appearance.ORANGE, Appearance.NAVY)
	for row in BAND_ROWS:
		for file in BAND_FILES:
			var player := PitchActor.new(Appearance.make_look(_rng), kit, 0, Vector2.ZERO, Vector2.RIGHT, 0.0)
			player.held = MatchSprites.drum() if row % 2 == 0 else MatchSprites.horn()
			add_child(player)
			_actors[0].append(player)
			_march(player, row, (file - (BAND_FILES - 1) * 0.5) * BAND_GAP, &"march")
	for team in 2:
		var line: Array = _actors[team].slice(0, _players.size() / 2)
		line.erase(_captain(team))
		line.push_front(_captain(team))
		for i in line.size():
			_march(line[i], BAND_ROWS + 1 + i, (team - 0.5) * TEAM_GAP, &"walk")


## Set off along the main stand in a place of the parade, `across` px from its middle.
func _march(actor: PitchActor, row: int, across: float, gait: StringName) -> void:
	actor.gait = gait
	actor.position = Vector2(PARADE_FROM - row * ROW_GAP, PARADE_Y + across)
	actor.go_to(actor.position + Vector2(10000.0, 0.0), PARADE_PACE)


## Each team comes together to talk before play goes on.
func _huddle() -> void:
	_take_places()
	for team in 2:
		var middle := Vector2(HUDDLE_AT * (-1.0 if team == 0 else 1.0), 0.0)
		var group := _actors[team]
		group.sort_custom(func(a: PitchActor, b: PitchActor) -> bool:
			return (a.position - middle).angle() < (b.position - middle).angle())
		for i in group.size():
			var at := middle + Vector2.RIGHT.rotated(TAU * i / group.size() - PI) * HUDDLE_RADIUS
			(group[i] as PitchActor).go_to(at, DASH, &"idle", middle, _rng.randf_range(0.2, 0.7))


## Returns the spot where the winners gather, for the camera.
func _finish(winner: int, has_cup: bool) -> Vector2:
	_take_places()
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
		_confetti = _make_confetti(middle, _kit_of(winner))
		add_child(_confetti)
	return middle


func _clear() -> void:
	set_process(false)
	if _band != null:
		_band.queue_free()
		_band = null
	for team in 2:
		for actor: PitchActor in _actors[team]:
			actor.queue_free()
		_actors[team] = []
	_actor_of.clear()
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
		var captain := _captain(_winner)
		captain.held = MatchSprites.cup()
		captain.perform(&"lift", captain.position + Vector2(0.0, 100.0))
		_confetti.emitting = true


func _take_places() -> void:
	_clear()
	for t in _players:
		var p := t as AIPlayer
		if p.is_off_for_good:
			continue
		var actor := PitchActor.new(p.look, p.kit, p.shirt, p.global_position, p.facing, _rng.randf())
		add_child(actor)
		_actors[p.team].append(actor)
		_actor_of[p] = actor
		p.visible = false
		_hidden.append(p)


## Who stands in for the captain of a team, or for somebody else if they were sent off.
func _captain(team: int) -> PitchActor:
	var place := captains[team]
	var half := _players.size() / 2
	while not _actor_of.has(_players[team * half + place]):
		place = (place + 1) % half
	return _actor_of[_players[team * half + place]]


## The captain in front and the rest in two rows behind, all facing the camera.
func _gather(team: Array, middle: Vector2) -> void:
	var places: Array[Vector2] = []
	for i in team.size() - 1:
		var row := i % 2
		var across := (i / 2 - (team.size() - 2) / 4.0) * 27.0 + row * 13.0
		places.append(middle + Vector2(across, -26.0 - 22.0 * row + absf(across) * 0.16))
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var others := team.filter(func(a: PitchActor) -> bool: return a != _captain(_winner))
	others.sort_custom(func(a: PitchActor, b: PitchActor) -> bool: return a.position.x < b.position.x)
	for i in others.size():
		(others[i] as PitchActor).go_to(places[i], DASH, &"celebrate", places[i] + Vector2(0.0, 100.0),
				_rng.randf_range(0.0, 0.4))
	_captain(_winner).go_to(middle, DASH, &"celebrate", middle + Vector2(0.0, 100.0), 0.1)


func _kit_of(team: int) -> KitData:
	for t in _players:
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
