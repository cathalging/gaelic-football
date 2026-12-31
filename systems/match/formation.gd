class_name Formation
extends RefCounted
## Formation — where a team lines out and what each place is asked to do. Shared by the played
## match, MatchRunner and the tactics editor.
##
## A formation is fifteen places (TacticsData.positions) in the order of the line-up, for a team
## attacking to the right, with an optional duty for each (TacticsData.duties). There is nothing
## else to it: a place's line, its name and who it marks all follow from where it is, so any
## shape a manager draws works.

enum Line { GOAL, FULL_BACK, HALF_BACK, MIDFIELD, HALF_FORWARD, FULL_FORWARD }
## What a player is asked for beyond their place. The middle one is the default.
enum Duty { HOLD = -1, BALANCED = 0, ATTACK = 1 }

const SIZE := 15

## Places are written, and saved in careers, for a pitch this many px from halfway to the end line, whatever
## the length of the real one. on_pitch() moves them out to fit it: a place beyond ENDS_FROM keeps its distance from
## the end line, and the ground between is spread over the rest.
const DRAWN_HALF := 900.0
const ENDS_FROM := 490.0   # the traditional full forwards

## The formation everyone starts with, and the first of PRESETS.
const TRADITIONAL: Array[Vector2] = [
	Vector2(-820, 0),
	Vector2(-630, -220), Vector2(-630, 0), Vector2(-630, 220),
	Vector2(-375, -275), Vector2(-375, 0), Vector2(-375, 275),
	Vector2(-105, -140), Vector2(-105, 140),
	Vector2(205, -275), Vector2(205, 0), Vector2(205, 275),
	Vector2(490, -180), Vector2(490, 0), Vector2(490, 180),
]
const PRESETS: Array[Dictionary] = [
	{"name": "Traditional", "help": "Three in every line and two in midfield. Everyone has a man.",
		"places": TRADITIONAL},
	{"name": "Sweeper", "help": "A spare back behind the full-back line, and one fewer up front.",
		"places": [
			Vector2(-820, 0),
			Vector2(-690, 0), Vector2(-590, -220), Vector2(-560, 60), Vector2(-590, 220),
			Vector2(-375, -275), Vector2(-375, 0), Vector2(-375, 275),
			Vector2(-105, -140), Vector2(-105, 140),
			Vector2(205, -275), Vector2(205, 0), Vector2(205, 275),
			Vector2(490, -180), Vector2(490, 180),
		]},
	{"name": "Extra midfielder", "help": "Three in midfield to win kickouts, with two up front.",
		"places": [
			Vector2(-820, 0),
			Vector2(-630, -220), Vector2(-630, 0), Vector2(-630, 220),
			Vector2(-375, -275), Vector2(-375, 0), Vector2(-375, 275),
			Vector2(-105, -220), Vector2(-60, 0), Vector2(-105, 220),
			Vector2(205, -275), Vector2(205, 0), Vector2(205, 275),
			Vector2(490, -130), Vector2(490, 130),
		]},
	{"name": "Packed defence", "help": "Eight behind midfield. Hard to break down, short of help up front.",
		"places": [
			Vector2(-820, 0),
			Vector2(-690, 0), Vector2(-590, -220), Vector2(-560, 60), Vector2(-590, 220),
			Vector2(-375, -330), Vector2(-375, -115), Vector2(-375, 115), Vector2(-375, 330),
			Vector2(-105, -140), Vector2(-105, 140),
			Vector2(205, -240), Vector2(205, 240),
			Vector2(490, -130), Vector2(490, 130),
		]},
	{"name": "All-out attack", "help": "Seven forwards. Expect scores at both ends.",
		"places": [
			Vector2(-820, 0),
			Vector2(-630, -220), Vector2(-630, 0), Vector2(-630, 220),
			Vector2(-375, -130), Vector2(-375, 130),   # near enough to pick up the centre half forward
			Vector2(-105, -140), Vector2(-105, 140),
			Vector2(205, -330), Vector2(205, -115), Vector2(205, 115), Vector2(205, 330),
			Vector2(490, -180), Vector2(490, 0), Vector2(490, 180),
		]},
]

## Progress up the pitch at which each line after the full-back line begins.
const _LINE_STARTS: Array[float] = [-500.0, -245.0, 50.0, 350.0]
const LINE_NAMES: Array[String] = [
	"Goalkeeper", "Full-back line", "Half-back line", "Midfield", "Half-forward line",
	"Full-forward line",
]
## The PlayerData.position that suits each line.
const ROLES: Array[String] = ["GK", "DEF", "DEF", "MID", "FWD", "FWD"]
const CENTRE := 90.0   # nearer the middle than this is a centre back rather than a left or right

# What is allowed. Everyone keeps clear of the goals, the lines and each other.
const AREA := Rect2(-700.0, -460.0, 1230.0, 920.0)
const MIN_GAP := 70.0
const MIN_BACKS := 4
const MIN_FORWARDS := 4

# How far, in px up the pitch, a duty moves a player from their place, by line. HOLD without the
# ball only moves forwards, who drop back to help.
const _ATTACK_PUSH := {Line.FULL_BACK: 160.0, Line.HALF_BACK: 200.0, Line.MIDFIELD: 240.0}
const _HOLD_BACK := {
	Line.FULL_BACK: 120.0, Line.HALF_BACK: 90.0, Line.MIDFIELD: 140.0, Line.HALF_FORWARD: 150.0, Line.FULL_FORWARD: 100.0,
}
const _HOLD_HELP := {Line.HALF_FORWARD: 200.0, Line.FULL_FORWARD: 60.0}

## What being one line out costs when working out who lines out against whom, in px.
const _LINE_COST := 200.0
## How far past halfway the free man goes in attack when the other team is a player short, in px.
const FREE_MAN_AT := 260.0


## The fifteen places of a team, as if it attacks to the right.
static func places_of(tactics: TacticsData) -> Array[Vector2]:
	return tactics.positions if tactics.positions.size() == SIZE else TRADITIONAL


## Where a place in a formation is on the pitch.
static func on_pitch(place: Vector2) -> Vector2:
	return Vector2(place.x + (PitchGeometry.HALF_LENGTH - DRAWN_HALF) * clampf(place.x / ENDS_FROM, -1.0, 1.0), place.y)


## The place in a formation that is at `spot` on the pitch.
static func from_pitch(spot: Vector2) -> Vector2:
	var added := PitchGeometry.HALF_LENGTH - DRAWN_HALF
	if absf(spot.x) >= ENDS_FROM + added:
		return Vector2(spot.x - signf(spot.x) * added, spot.y)
	return Vector2(spot.x * ENDS_FROM / (ENDS_FROM + added), spot.y)


static func duty_of(tactics: TacticsData, index: int) -> Duty:
	return tactics.duties[index] as Duty if index < tactics.duties.size() else Duty.BALANCED


## The line of the player at `index` in the line-up, who stands at `place`.
static func line_of(index: int, place: Vector2) -> Line:
	if index == 0:
		return Line.GOAL
	var line := Line.FULL_BACK as int
	for start in _LINE_STARTS:
		if place.x >= start:
			line += 1
	return line as Line


## The role (PlayerData.position) that suits each place, in the order of the line-up.
static func roles_of(tactics: TacticsData) -> Array[String]:
	var out: Array[String] = []
	var places := places_of(tactics)
	for i in SIZE:
		out.append(ROLES[line_of(i, places[i])])
	return out


## The places in each line from the forwards back to the goalkeeper, each from left to right.
static func rows_of(tactics: TacticsData) -> Array[Array]:
	var places := places_of(tactics)
	var out: Array[Array] = []
	for line in range(Line.FULL_FORWARD, Line.GOAL - 1, -1):
		var row := range(SIZE).filter(func(i: int) -> bool: return line_of(i, places[i]) == line)
		row.sort_custom(func(a: int, b: int) -> bool: return places[a].y < places[b].y)
		if not row.is_empty():
			out.append(row)
	return out


static func place_name(index: int, place: Vector2) -> String:
	var side := "" if absf(place.y) <= CENTRE else ("Left " if place.y < 0.0 else "Right ")
	match line_of(index, place):
		Line.GOAL:
			return "Goalkeeper"
		Line.FULL_BACK:
			if side != "":
				return side + "corner back"
			return "Sweeper" if place.x < -660.0 else "Full back"
		Line.HALF_BACK:
			return "Centre back" if side == "" else side + "half back"
		Line.MIDFIELD:
			return side + "midfield" if side != "" else "Midfield"
		Line.HALF_FORWARD:
			return "Centre forward" if side == "" else side + "half forward"
	return "Full forward" if side == "" else side + "corner forward"


## What the three duties are called for a player in this line, from HOLD to ATTACK.
static func duty_names(line: Line) -> Array[String]:
	if line == Line.FULL_BACK or line == Line.HALF_BACK:
		return ["Stay home", "Balanced", "Push up"]
	if line == Line.MIDFIELD:
		return ["Sit back", "Balanced", "Join the attack"]
	return ["Drop deep", "Balanced", "Run in behind"]


static func duty_help(line: Line, duty: Duty) -> String:
	if duty == Duty.BALANCED:
		return "Plays their usual part in attack and defence."
	var attacks := duty == Duty.ATTACK
	if line <= Line.HALF_BACK:
		return "Comes up the pitch when you have the ball, and has to get back to mark." if attacks \
				else "Stays deeper when you have the ball, and never goes forward on a quick break."
	if line == Line.MIDFIELD:
		return "Plays as another forward when you have the ball." if attacks \
				else "Stays behind the ball to protect the backs."
	return "Every run goes in behind the backs." if attacks \
			else "Comes back to help defend, and shows for short passes."


## The formation's name if it is one of PRESETS, otherwise the number in each line.
static func name_of(tactics: TacticsData) -> String:
	var places := places_of(tactics)
	for preset in PRESETS:
		if places == (preset["places"] as Array):
			return preset["name"]
	return shape_of(places)


## Players in each outfield line, such as "3-3-2-3-3".
static func shape_of(places: Array[Vector2]) -> String:
	var counts := _count(places)
	return "-".join(counts.slice(1).map(func(n: int) -> String: return str(n)))


## A place moved inside the area outfielders can line out in.
static func inside(place: Vector2) -> Vector2:
	return place.clamp(AREA.position, AREA.end).round()


## Why this formation can't be used, or an empty string if it can.
static func problem_with(places: Array[Vector2]) -> String:
	if places.size() != SIZE or places[0] != TRADITIONAL[0]:
		return "A team needs a goalkeeper and fourteen others."
	for i in range(1, SIZE):
		if not places[i].is_finite() or places[i] != inside(places[i]):
			return "Everyone must line out on the pitch."
		for j in range(1, i):
			if places[i].distance_to(places[j]) < MIN_GAP:
				return "Two players are too close together."
	var counts := _count(places)
	if counts[Line.FULL_BACK] + counts[Line.HALF_BACK] < MIN_BACKS:
		return "Keep at least %d backs." % MIN_BACKS
	if counts[Line.HALF_FORWARD] + counts[Line.FULL_FORWARD] < MIN_FORWARDS:
		return "Keep at least %d forwards." % MIN_FORWARDS
	return ""


static func _count(places: Array[Vector2]) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0]
	for i in places.size():
		counts[line_of(i, places[i])] += 1
	return counts


## The briefs of both teams, as [home, away], each in the order of the line-up. Home attacks to
## the right. `off` has the places of those off the pitch for a card in each team.
static func briefs(home: TacticsData, away: TacticsData, off: Array[Array] = [[], []]) -> Array[Array]:
	var out: Array[Array] = [_team_briefs(home, 1.0), _team_briefs(away, -1.0)]
	_pair_up(out[0], out[1])
	for team in 2:
		for gone: int in off[1 - team]:
			for b: PlayerBrief in out[team]:
				if b.opponent == gone + 1:
					_set_free(b, out[team], off[team])
	return out


## Whoever lined out against somebody who has gone off has nobody to mark. A back or a midfielder comes up to be
## the extra man in attack, which is what being a player short costs.
static func _set_free(b: PlayerBrief, team: Array, off: Array) -> void:
	b.marks = false
	if b.line == Line.GOAL or b.line >= Line.HALF_FORWARD or team.find(b) in off:
		return
	b.duty = Duty.ATTACK
	b.attack_line = Line.HALF_FORWARD
	b.attack_home.x = -on_pitch(Vector2(FREE_MAN_AT, 0.0)).x * signf((team[0] as PlayerBrief).home.x)
	_order_runs(team)


static func _team_briefs(tactics: TacticsData, attack_x: float) -> Array[PlayerBrief]:
	var out: Array[PlayerBrief] = []
	var places := places_of(tactics)
	for i in SIZE:
		var b := PlayerBrief.new()
		b.line = line_of(i, places[i])
		b.attack_line = b.line
		b.duty = duty_of(tactics, i) if i > 0 else Duty.BALANCED
		var attack := places[i]
		var defend := places[i]
		if b.duty == Duty.ATTACK:
			attack.x += _ATTACK_PUSH.get(b.line, 0.0)
			if b.line == Line.MIDFIELD:
				b.attack_line = Line.HALF_FORWARD
		elif b.duty == Duty.HOLD:
			attack.x -= _HOLD_BACK.get(b.line, 0.0)
			defend.x -= _HOLD_HELP.get(b.line, 0.0)
		# Told to come back, the inside forwards still stay up, for somebody to give the ball to.
		if b.line == Line.HALF_FORWARD or (b.line > Line.HALF_FORWARD and tactics.track_back < 0.0):
			defend.x -= tactics.track_back
		var facing := Vector2(attack_x, 1.0)
		b.home = on_pitch(places[i]) * facing
		b.attack_home = on_pitch(attack) * facing
		b.defend_home = on_pitch(defend) * facing
		out.append(b)
	_order_runs(out)
	return out


## Forwards take turns to run, alternating between the two lines and from side to side, so that
## runs come one after another from different places and never as a pack.
static func _order_runs(team: Array) -> void:
	var inside_line := team.filter(func(b: PlayerBrief) -> bool: return b.is_inside_forward())
	var half_line := team.filter(func(b: PlayerBrief) -> bool:
		return b.is_forward() and not b.is_inside_forward())
	_widest_first(inside_line, -1.0)
	_widest_first(half_line, 1.0)
	var slot := 0
	for i in maxi(inside_line.size(), half_line.size()):
		for line: Array in [inside_line, half_line]:
			if i < line.size():
				line[i].run_slot = slot
				slot += 1
	for b in team:
		b.runners = slot


## Sort a line from the widest player to the most central. `side` says which of two equally wide
## players comes first.
static func _widest_first(line: Array, side: float) -> void:
	line.sort_custom(func(a: PlayerBrief, b: PlayerBrief) -> bool:
		var wide_a := absf(a.home.y)
		var wide_b := absf(b.home.y)
		return a.home.y * side > b.home.y * side if is_equal_approx(wide_a, wide_b) \
				else wide_a > wide_b)


## Give every outfielder an opponent: the nearest pairs first, facing lines before others. Where
## one team has more players in a line than the other has against it, the most distant is left
## with somebody far away, whom they don't mark. That is the spare player.
static func _pair_up(home: Array, away: Array) -> void:
	var pairs: Array[Vector3] = []   # cost, home index, away index
	for i in range(1, SIZE):
		for j in range(1, SIZE):
			var a := home[i] as PlayerBrief
			var b := away[j] as PlayerBrief
			var lines_out := absi((Line.FULL_BACK + Line.FULL_FORWARD) - a.line - b.line)
			pairs.append(Vector3(a.home.distance_to(b.home) + lines_out * _LINE_COST, i, j))
	pairs.sort()
	for pair in pairs:
		var a := home[int(pair.y)] as PlayerBrief
		var b := away[int(pair.z)] as PlayerBrief
		if a.opponent == 0 and b.opponent == 0:
			a.opponent = int(pair.z) + 1
			b.opponent = int(pair.y) + 1
			a.marks = a.line <= Line.MIDFIELD and b.line >= Line.MIDFIELD
			b.marks = b.line <= Line.MIDFIELD and a.line >= Line.MIDFIELD
