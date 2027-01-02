extends Control
## Draws a ChampionshipBracket: a column for each round, a box for each match, and lines from a match to
## the one its winner went on to. It fits itself to the room it has, and can't be pressed.

const GAP := 26.0        ## between columns, where the lines go
const HEADING := 44.0
const LARGE := 30       ## size of a round's name, if there is room
const LINE := 31.0       ## height of a team's line in a box
const PAD := 8.0
const BOX := LINE * 2.0 + 8.0
const REPLAY_GAP := 32.0

var _rounds: Array[ChampionshipBracket.Round] = []
var _own: ClubData = null
var _friends: Array = []   # the counties of other people
var _at: Array[Array] = []   # the middle of each match, by column


## `friends` are the counties of the others, if several people play.
func show_rounds(rounds: Array[ChampionshipBracket.Round], own: ClubData, friends: Array = []) -> void:
	_friends = friends
	_rounds = rounds
	_own = own
	queue_redraw()


func _draw() -> void:
	if _rounds.is_empty():
		return
	var width := (size.x - GAP * (_rounds.size() - 1)) / _rounds.size()
	_place()
	for i in _rounds.size():
		var x := (width + GAP) * i
		_write(_rounds[i].title, Vector2(x, 28.0), width, HORIZONTAL_ALIGNMENT_CENTER, &"HeadingLabel", true)
		if i > 0:
			_draw_lines(i, x)
		for place in _at[i].size():
			var matches := _rounds[i].matches
			var f: FixtureData = matches[place] if place < matches.size() else null
			var top := Vector2(x, _at[i][place] - BOX / 2.0)
			_draw_match(f, Rect2(top, Vector2(width, BOX)))
			if _rounds[i].replays.has(f):
				top.y += BOX + REPLAY_GAP
				_write("Replay", top + Vector2(0, -8), width, HORIZONTAL_ALIGNMENT_CENTER, &"SmallLabel")
				_draw_match(_rounds[i].replays[f], Rect2(top, Vector2(width, BOX)))


## Work out where matches go, from the last round back. Matches that are known to lead to one go beside
## it, and the rest are spread evenly.
func _place() -> void:
	var height := size.y - HEADING
	_at.clear()
	_at.resize(_rounds.size())
	for i in range(_rounds.size() - 1, -1, -1):
		var count := maxi(_rounds[i].size, _rounds[i].matches.size())
		var even: Array[float] = []
		for place in count:
			even.append(HEADING + height * (place + 0.5) / count)
		_at[i] = even
		if not _rounds[i].leads_on or i + 1 == _rounds.size() or _rounds[i + 1].matches.is_empty():
			continue
		var next := _rounds[i].matches.map(func(f: FixtureData) -> int:
			return ChampionshipBracket.next_place(f, _rounds[i + 1]))
		if -1 in next:
			continue
		var apart := height / _at[i + 1].size() / 4.0
		for place in next.size():
			_at[i][place] = _at[i + 1][next[place]]
			if next.count(next[place]) > 1:
				_at[i][place] += apart * (-1.0 if next.find(next[place]) == place else 1.0)


## Lines into a column from the one before it.
func _draw_lines(column: int, x: float) -> void:
	var before := _rounds[column - 1]
	if not before.leads_on:
		return
	for i in before.matches.size():
		var next := ChampionshipBracket.next_place(before.matches[i], _rounds[column])
		if next == -1:
			continue
		var from: float = _at[column - 1][i]
		var to: float = _at[column][next]
		var is_own := LeagueRules.winner(before.matches[i]) == _own
		var colour := _colour(&"HeadingLabel" if is_own else &"SmallLabel")
		var middle := x - GAP / 2.0
		draw_rect(Rect2(x - GAP, from - 2.0, GAP / 2.0 + 2.0, 4.0), colour)
		draw_rect(Rect2(middle - 2.0, minf(from, to) - 2.0, 4.0, absf(to - from) + 4.0), colour)
		draw_rect(Rect2(middle, to - 2.0, GAP / 2.0, 4.0), colour)


## A match, or with null one that hasn't been drawn.
func _draw_match(f: FixtureData, box: Rect2) -> void:
	var is_own := f != null and (_own in [f.home, f.away] or f.home in _friends or f.away in _friends)
	draw_style_box(get_theme_stylebox(&"panel", &"HighlightPanel" if is_own else &"WellPanel"), box)
	if f == null:
		_write("To be drawn", box.position + Vector2(0, BOX / 2.0 + 8.0), box.size.x,
				HORIZONTAL_ALIGNMENT_CENTER, &"SmallLabel")
		return
	var winner := LeagueRules.winner(f)
	for side in 2:
		var club: ClubData = [f.home, f.away][side]
		var at := box.position + Vector2(PAD, 4.0 + LINE * side + 23.0)
		var room := box.size.x - PAD * 2.0
		var look := &"SmallLabel" if winner != null and winner != club else &"Label"
		if club == _own:
			look = &"HeadingLabel"
		elif club in _friends:
			look = &"FriendLabel"
		var score := _score(f, side)
		var score_width := _width_of(score)
		room -= score_width + 6.0
		_write(club.club_name if _width_of(club.club_name) <= room else club.short_name, at, room,
				HORIZONTAL_ALIGNMENT_LEFT, look)
		room += score_width + 6.0
		_write(score, at, room, HORIZONTAL_ALIGNMENT_RIGHT, look)


## "1-12", with the penalties if there were any: "1-12 (4)".
func _score(f: FixtureData, side: int) -> String:
	if not f.played:
		return ""
	var score: Dictionary = f.result[["home_score", "away_score"][side]]
	var text := "%d-%02d" % [score["goals"], score["points"]]
	if f.result.has("penalties"):
		text += " (%d)" % f.result["penalties"][side]
	return text


## Write in the colour of one of the theme's labels, small unless it is a heading that fits.
func _write(text: String, at: Vector2, width: float, alignment: HorizontalAlignment, look: StringName,
		as_heading: bool = false) -> void:
	var font_size := _font_size()
	if as_heading and _width_of(text, LARGE) <= width:
		font_size = LARGE
	draw_string(_font(), at, text, alignment, width, font_size, _colour(look))


func _width_of(text: String, font_size: int = _font_size()) -> float:
	return _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _colour(look: StringName) -> Color:
	return get_theme_color(&"font_color", look)


func _font() -> Font:
	return get_theme_default_font()


func _font_size() -> int:
	return get_theme_font_size(&"font_size", &"SmallLabel")
