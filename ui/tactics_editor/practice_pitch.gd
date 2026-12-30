class_name PracticePitch
extends PitchBoard
## PracticePitch — a practice match, played by MatchRunner with the tactics being edited, so that
## a change can be seen at once. The other team is balanced in everything, or plays like the next
## opponent. Every player on both
## teams is average: what differs is the tactics. Nothing here touches the career.

const SPEED := 2             # ticks of the match each 1/60 s; two is about 4x the played match
const TICK_TIME := 1.0 / 60.0
const MOST_TICKS := 6        # in one frame, so that a slow computer isn't made slower
const DOT := 9.0
const THEIRS := Color("e8e8f0")
const OUTLINE := Color(0.05, 0.07, 0.1)
const TRAIL_LENGTH := 14
const NEWS_TIME := 1.6

var _runner: MatchRunner = null
var _tactics: TacticsData = null
var _opponent := TacticsData.new()
var _opponent_name := "Balanced team"
var _seed := 0
var _owed := 0.0
var _color := Color.WHITE
var _trail: PackedVector2Array = []
var _news := ""
var _news_for := 0.0
var _seen_events := 0


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Play on with these tactics. `color` is the team's own.
func show_tactics(tactics: TacticsData, color: Color) -> void:
	_tactics = TacticsEdits.copy(tactics)
	_color = color
	if _runner != null:
		_runner.change_tactics(0, _tactics)


## Start again, against a team that plays like this.
func play_against(opponent_name: String, tactics: TacticsData) -> void:
	_opponent_name = opponent_name
	_opponent = TacticsEdits.copy(tactics)
	_runner = null


## The numbers of the practice match so far, or null before it starts.
func report() -> MatchReport:
	return _runner.report_so_far() if _runner != null else null


func score_text() -> String:
	if _runner == null:
		return ""
	var st := _runner.state()
	return "You %d-%02d   %s %d-%02d" % [st.home_goals, st.home_points, _opponent_name, st.away_goals,
			st.away_points]


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _tactics == null:
		return
	if _runner == null or _runner.is_finished():
		_begin()
	_owed = minf(_owed + delta / TICK_TIME * SPEED, MOST_TICKS)
	var ticks := int(_owed)
	_owed -= ticks
	_runner.step(ticks)
	_trail.append(_runner.state().ball.pos)
	if _trail.size() > TRAIL_LENGTH:
		_trail.remove_at(0)
	_news_for = maxf(_news_for - delta, 0.0)
	_look_for_news()
	queue_redraw()


func _begin() -> void:
	var us := ClubData.new()
	us.tactics = _tactics
	var them := ClubData.new()
	them.tactics = _opponent
	_seed += 1
	_seen_events = 0
	_trail.clear()
	_runner = MatchRunner.new()
	_runner.begin(us, them, _seed, MatchEnding.Rule.DRAW, [false, _opponent.style != TeamStyle.Kind.NONE], false)
	_runner.change_tactics(0, _tactics)


func _look_for_news() -> void:
	var events := _runner.events()
	while _seen_events < events.size():
		var event := events[_seen_events]
		_seen_events += 1
		if not event.is_score():
			continue
		_news = "%s, %s" % ["Goal" if event.kind == MatchEvent.Kind.GOAL \
				else "Two points" if event.kind == MatchEvent.Kind.TWO_POINTS else "Point",
				"you" if event.team == 0 else "them"]
		_news_for = NEWS_TIME


func _draw() -> void:
	_draw_pitch()
	if _runner == null:
		return
	var st := _runner.state()
	for p in st.players:
		if p.team == 0 and _runner.run_of(p) != -1 and p.has_target and p.target.distance_to(p.pos) > 40.0:
			_draw_run(p.pos, p.target, true, false)
	var font := get_theme_default_font()
	for p in st.players:
		var at := _to_board(p.pos)
		var color := _color if p.team == 0 else THEIRS
		draw_circle(at, DOT + 3.0, ARROW if p.is_carrying else OUTLINE)
		draw_circle(at, DOT, color)
		var ink := Color.BLACK if color.get_luminance() > 0.45 else Color.WHITE
		draw_string(font, at + Vector2(-DOT, 5.0), str(p.jersey), HORIZONTAL_ALIGNMENT_CENTER, DOT * 2.0, 15, ink)
	for i in range(1, _trail.size()):
		draw_line(_to_board(_trail[i - 1]), _to_board(_trail[i]), Color(1.0, 1.0, 1.0, 0.6 * i / _trail.size()), 3.0)
	var ball_at := _to_board(st.ball.pos) - Vector2(0.0, st.ball.height * _scale_factor() * 0.5)
	draw_circle(ball_at, 6.0, OUTLINE)
	draw_circle(ball_at, 4.5, Color.WHITE)
	if _news_for > 0.0:
		var font_size := get_theme_font_size(&"font_size", &"HeadingLabel")
		var width := font.get_string_size(_news, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var text_at := Vector2((size.x - width) * 0.5, font_size + 6.0)
		draw_rect(Rect2(text_at - Vector2(12.0, font_size * 0.85), Vector2(width + 24.0, font_size * 1.1)), SHADE)
		draw_string(font, text_at, _news, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ARROW)
