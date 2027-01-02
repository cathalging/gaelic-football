class_name HUD
extends CanvasLayer
## Match HUD — score, clock, power bar. Step dots are drawn by player nodes.

## This was shown or heard, so that a computer that only shows the match can do the same (see
## MatchBroadcast.CUES).
signal cued(what: StringName, args: Array)
## A team with somebody here has been asked to play in another way (QuickTactics.Kind).
signal quick_told(kind: int)

@onready var _home_label:  Label       = %HomeLabel
@onready var _away_label:  Label       = %AwayLabel
@onready var _power_bar:   ProgressBar = %PowerBar
@onready var _event_label: Label       = %EventLabel

var _clock_label:  Label = null
var _status_label: Label = null
var _power_words := Label.new()   # what kind of shot it is, over the power bar

# Possession indicator (top-left) — built in code.
var _poss_label: Label = null
## Team colours for text and the minimap, from set_team_colors().
var _team_colors: Array[Color] = [Color(0.40, 0.62, 1.0), Color(1.0, 0.42, 0.42)]
var _team_names: Array[String] = ["HOME", "AWAY"]
var _possession := -2     # cached so we only restyle on change (-1 loose, 0/1 team)
const C_POSS_NONE := Color(0.8, 0.8, 0.8)
## Behind the score and possession, so a green team's name reads over the grass.
const BACKING_PAD := 10.0

# Per-seat player panels (bottom-left, stacked) — a colour-coded label
# per human seat, so players can be told apart. Built by setup_player_hud.
const PHUD_W     := 168.0
const PHUD_BOTTOM := ControlBar.BOTTOM + ControlBar.HEIGHT + 34.0   # clear of the control bar
var _player_panels: Array = []   # [{root: Control, target: Label, quick: Label}]
## What each team has been asked to do (QuickTactics.Kind). Only shown for teams with somebody here.
var _quick: Array[int] = [QuickTactics.Kind.NONE, QuickTactics.Kind.NONE]
var _teams_here: Array[int] = []
var _sides_here: Array[int] = []   # the same, with those who play as one player too
var _quick_words := Label.new()   # says it as it changes, over the power bar
var _quick_fade: Tween = null
const QUICK_BOTTOM := 158.0       # px from the bottom of the screen
const C_QUICK: Array[Color] = [Color.WHITE, Color(1.0, 0.62, 0.25), Color(1.0, 0.45, 0.42), Color(0.5, 0.78, 1.0)]
const C_TARGET_MET := Color(0.45, 0.95, 0.45)

# Minimap (bottom-right).
const MINIMAP_W := 240.0
const MINIMAP_H := 150.0
var _minimap: Minimap = null

# Card flash (yellow/red) shown when a foul is called.
var _card_rect: ColorRect = null
var _card_tween: Tween = null

# Power bar stages (see KickPower), in order.
const POWER_BAR_EDGE := 5.0   # px of the bar's frame left showing
const C_POWER_STAGES: Array[Color] = [
	Color(0.36, 0.80, 0.36), Color(1.0, 0.72, 0.10), Color(0.92, 0.25, 0.20),
]

const ABSENT_FROM := 75.0   # px from the middle of the clock to who is off
const REPLAY_BAR := 76.0   # px of black over and under a replay
var _replay_bars: Control = null
var _goal_banner := GoalBanner.new()

const OCCASION_TIME := 6.0   # seconds the ground and the attendance are shown

var _green_ends := KickPower.RISKY_FROM
var _power_target := -1.0    # the power that reaches the crosshair, at a free or a kickout
var _is_pause_shown := false
var _status_before := ""

## What the person can press now, along the bottom.
var control_bar := ControlBar.new()
## What is said about the match.
var commentary := CommentaryBar.new()

var _event_count := 0   # event messages shown so far


func _ready() -> void:
	_outline_text()
	_power_bar.visible   = false
	_event_label.visible = false
	_power_bar.draw.connect(_draw_power_stages)
	_setup_power_words()
	update_score(0, 0, 0, 0)
	_setup_clock_label()
	_setup_scorebacking()
	_setup_status_label()
	_setup_possession()
	_setup_card()
	$UIRoot.add_child(control_bar)
	$UIRoot.add_child(commentary)
	_setup_quick_words()
	_setup_goal()


## Give all HUD text a dark outline, so it reads over white lines and the crowd.
func _outline_text() -> void:
	var outlined := Theme.new()
	outlined.set_constant("outline_size", "Label", 8)
	outlined.set_color("font_outline_color", "Label", Color(0.06, 0.06, 0.1, 0.9))
	$UIRoot.theme = outlined


func _setup_clock_label() -> void:
	_clock_label = Label.new()
	_clock_label.layout_mode             = 1   # LAYOUT_MODE_ANCHORS
	_clock_label.anchor_left             = 0.5
	_clock_label.anchor_right            = 0.5
	_clock_label.anchor_top              = 0.0
	_clock_label.anchor_bottom           = 0.0
	_clock_label.offset_left             = -110.0
	_clock_label.offset_right            =  110.0
	_clock_label.offset_top             =   54.0
	_clock_label.offset_bottom           =   80.0
	_clock_label.horizontal_alignment    = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label.vertical_alignment      = VERTICAL_ALIGNMENT_CENTER
	_clock_label.add_theme_font_size_override("font_size", 20)
	_clock_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	_clock_label.text = "H1  00:00"
	$UIRoot.add_child(_clock_label)


## A dark panel behind both teams, the score and the clock, as wide as the names need.
func _setup_scorebacking() -> void:
	var box := $UIRoot/ScoreBox as Container
	box.sort_children.connect(box.queue_redraw)
	box.draw.connect(func() -> void:
		var home := box.get_node("HomeName") as Label
		var away := box.get_node("AwayName") as Label
		# The names stretch to keep the score in the middle, so go by the text of the longer one.
		var wide := maxf(home.get_minimum_size().x, away.get_minimum_size().x)
		var area := Rect2(home.get_rect().end.x - wide, 0.0, 0.0, 0.0)
		area.end = Vector2(away.position.x + wide,
				_clock_label.position.y + _clock_label.size.y - box.position.y)
		box.draw_style_box(backing(), area.grow_individual(BACKING_PAD, 0.0, BACKING_PAD, 4.0)))


## What goes behind text over the pitch.
static func backing() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Minimap.C_PANEL
	style.content_margin_left = BACKING_PAD
	style.content_margin_right = BACKING_PAD
	return style


func _setup_status_label() -> void:
	_status_label = Label.new()
	_status_label.layout_mode          = 1   # LAYOUT_MODE_ANCHORS
	_status_label.anchor_left          = 0.5
	_status_label.anchor_right         = 0.5
	_status_label.anchor_top           = 0.0
	_status_label.anchor_bottom        = 0.0
	_status_label.offset_left          = -220.0
	_status_label.offset_right         =  220.0
	_status_label.offset_top           =  92.0
	_status_label.offset_bottom        =  128.0
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 26)
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3))
	_status_label.visible = false
	$UIRoot.add_child(_status_label)


## Persistent banner for set pieces (free, 45, penalty, kickout, sideline).
## Unlike show_event it does not auto-hide — call clear_status() to remove it.
func set_status(text: String) -> void:
	if _status_label:
		if not _status_label.visible or _status_label.text != text:
			cued.emit(&"set_status", [text])
		_status_label.text    = text
		_status_label.visible = true


func clear_status() -> void:
	if _status_label and _status_label.visible:
		_status_label.visible = false
		cued.emit(&"clear_status", [])


## Say why the match is stopped, in place of the banner, until hide_pause().
func show_pause(text: String) -> void:
	if not _is_pause_shown:
		_is_pause_shown = true
		_status_before = _status_label.text if _status_label.visible else ""
	_status_label.text    = text
	_status_label.visible = true


func hide_pause() -> void:
	if _is_pause_shown:
		_is_pause_shown = false
		_status_label.text    = _status_before
		_status_label.visible = _status_before != ""


## Hide what only a match needs: the score, the clock, who has the ball and whose seat is whose.
func hide_match_info() -> void:
	$UIRoot/ScoreBox.visible = false
	_clock_label.visible = false
	_poss_label.visible = false
	setup_player_hud([])


## Clear everything but the speed controls and the banner off the screen during a break, or bring it back.
func set_break(is_break: bool) -> void:
	for child in $UIRoot.get_children():
		if child != %WatchBar and child != _status_label:
			(child as CanvasItem).modulate.a = 0.0 if is_break else 1.0


## Name the teams wherever the HUD mentions them. Call it before setup_player_hud().
func set_team_names(home: String, away: String) -> void:
	_team_names = [home, away]
	($UIRoot/ScoreBox/HomeName as Label).text = home
	($UIRoot/ScoreBox/AwayName as Label).text = away


## Match the HUD to the kits: the team names, possession, minimap and scorers. Call it
## before setup_minimap().
func set_team_colors(home: Color, away: Color) -> void:
	_team_colors = [home, away]
	($UIRoot/ScoreBox/HomeName as Label).add_theme_color_override("font_color", home)
	($UIRoot/ScoreBox/AwayName as Label).add_theme_color_override("font_color", away)


## Display score in GAA notation: goals-points (e.g. "1-08").
func update_score(home_g: int, home_p: int, away_g: int, away_p: int) -> void:
	_home_label.text = "%d-%02d" % [home_g, home_p]
	_away_label.text = "%d-%02d" % [away_g, away_p]
	cued.emit(&"update_score", [home_g, home_p, away_g, away_p])


## What a computer that comes in late has to do to show the same, as [method, arguments].
func as_it_is() -> Array[Array]:
	var home := _home_label.text.split("-")
	var away := _away_label.text.split("-")
	var out: Array[Array] = [[&"update_score", [int(home[0]), int(home[1]), int(away[0]), int(away[1])]]]
	if _status_label.visible:
		out.append([&"set_status", [_status_label.text]])
	if not _absent.is_empty():
		out.append([&"show_absences", [_absent]])
	for team in 2:
		if _quick[team] != QuickTactics.Kind.NONE:
			out.append([&"show_quick", [team, _quick[team]]])
	return out


## Update the match clock label.  text format: "H1  28:47"
func set_clock(text: String) -> void:
	if _clock_label:
		_clock_label.text = text


## Paint the KickPower stages over the power bar: dim where the kick hasn't got to, bright
## where it has. Drawn from the same numbers the kick uses, so the bar can't disagree with it.
func _draw_power_stages() -> void:
	var inner := Rect2(Vector2.ZERO, _power_bar.size).grow(-POWER_BAR_EDGE)
	var power := _power_bar.value / _power_bar.max_value
	var from := 0.0
	var ends: Array[float] = [_green_ends, KickPower.WILD_FROM, 1.0]
	for i in ends.size():
		var to := ends[i]
		_draw_power_span(inner, from, to, C_POWER_STAGES[i].darkened(0.65))
		_draw_power_span(inner, from, minf(to, power), C_POWER_STAGES[i])
		if to < 1.0:
			_power_bar.draw_rect(Rect2(inner.position.x + inner.size.x * to - 1.5, inner.position.y,
					3.0, inner.size.y), MatchSprites.OUTLINE)
		from = to
	if _power_target >= 0.0:
		var at := inner.position.x + inner.size.x * _power_target
		_power_bar.draw_rect(Rect2(at - 5.0, 0.0, 10.0, _power_bar.size.y), MatchSprites.OUTLINE)
		_power_bar.draw_rect(Rect2(at - 2.0, 0.0, 4.0, _power_bar.size.y), Color.WHITE)


func _draw_power_span(inner: Rect2, from: float, to: float, colour: Color) -> void:
	if to > from:
		_power_bar.draw_rect(Rect2(inner.position + Vector2(inner.size.x * from, 0.0),
				Vector2(inner.size.x * (to - from), inner.size.y)), colour)


func _setup_power_words() -> void:
	_power_words.visible = false
	_power_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power_words.theme_type_variation = &"SmallLabel"
	_power_words.add_theme_color_override("font_outline_color", MatchSprites.OUTLINE)
	_power_words.add_theme_constant_override("outline_size", 8)
	_power_bar.add_child(_power_words)
	_power_words.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_power_words.position.y = -40.0


## Show the power bar filled 0..1, with `words` over it. The green goes as far as `green_ends`, which is
## further for a better kicker, and `target` is the power that reaches the crosshair, or -1 for none. Called every frame while a button is held.
func set_power(value: float, words := "", green_ends := KickPower.RISKY_FROM, target := -1.0) -> void:
	_green_ends = green_ends
	_power_target = target
	_power_bar.queue_redraw()
	_power_words.text = words
	_power_words.visible = words != ""
	_power_bar.visible = true
	_power_bar.value   = clampf(value, 0.0, 1.0) * 100.0


func hide_power() -> void:
	_power_words.visible = false
	_power_bar.visible = false


## Flash a short event message (score, foul, wide, etc.) then auto-hide.
func show_event(text: String, duration: float = 2.0) -> void:
	cued.emit(&"show_event", [text, duration])
	show_words(text, duration)


## The same, with `text` only where somebody of `team` plays, and `others` everywhere else.
func show_event_to(team: int, text: String, others: String, duration: float) -> void:
	cued.emit(&"show_event_to", [team, text, others, duration])
	show_words(text if team in _sides_here else others, duration)


## The same, for this computer only.
func show_words(text: String, duration: float) -> void:
	_event_label.text    = text
	_event_label.visible = true
	_event_count += 1
	var shown := _event_count
	await get_tree().create_timer(duration, false).timeout
	if shown == _event_count:   # a later message keeps its own time
		_event_label.visible = false


## A line of commentary, with `team`'s colour beside it, or white for -1.
func say(text: String, team: int, weight: Commentary.Weight) -> void:
	cued.emit(&"say", [text, team, weight])
	commentary.say(text, _team_colors[team] if team in [0, 1] else Color.WHITE, weight)


## A goal: a banner across the screen in the team's colour, with who scored it, until hide_goal().
func show_goal(team: int, who: String, score: String) -> void:
	cued.emit(&"show_goal", [team, who, score])
	_goal_banner.open(_team_colors[clampi(team, 0, 1)], who, score)


func hide_goal() -> void:
	if _goal_banner.is_open:
		cued.emit(&"hide_goal", [])
		_goal_banner.close()


## Black bars for a replay, and only the picture between them. `prompt` says how to skip it, or is "".
func set_replay(on: bool, prompt := "") -> void:
	set_break(on)
	_replay_bars.modulate.a = 1.0
	_replay_bars.visible = on
	(_replay_bars.get_node("Prompt") as Label).text = prompt


func _setup_goal() -> void:
	_replay_bars = Control.new()
	_replay_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_replay_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_bars.visible = false
	_replay_bars.draw.connect(func() -> void:
		_replay_bars.draw_rect(Rect2(0.0, 0.0, _replay_bars.size.x, REPLAY_BAR), Color.BLACK)
		_replay_bars.draw_rect(Rect2(0.0, _replay_bars.size.y - REPLAY_BAR, _replay_bars.size.x, REPLAY_BAR), Color.BLACK))
	$UIRoot.add_child(_replay_bars)
	for label_name: String in ["Title", "Prompt"]:
		var label := Label.new()
		label.name = label_name
		var is_title := label_name == "Title"
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if is_title else Control.PRESET_BOTTOM_WIDE)
		label.offset_top = 0.0 if is_title else -REPLAY_BAR
		label.offset_bottom = REPLAY_BAR if is_title else 0.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text = "REPLAY" if is_title else ""
		label.add_theme_font_size_override("font_size", 40 if is_title else 26)
		_replay_bars.add_child(label)
	$UIRoot.add_child(_goal_banner)


## Say where the match is, what it is and how many came, for a few seconds.
func show_occasion(occasion: MatchOccasion) -> void:
	if occasion.title.is_empty():
		return
	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 62.0)
	panel.add_theme_stylebox_override("panel", backing())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	panel.add_child(lines)
	for text: String in [occasion.title, occasion.place, WeatherRules.name_of(occasion),
			"Attendance %s" % Occasions.with_commas(occasion.attendance)]:
		var label := Label.new()
		label.text = text
		label.add_theme_font_size_override("font_size", 26 if text == occasion.title else 20)
		lines.add_child(label)
	$UIRoot.add_child(panel)
	var fade := panel.create_tween()
	fade.tween_interval(OCCASION_TIME)
	fade.tween_property(panel, "modulate:a", 0.0, 0.6)
	fade.tween_callback(panel.queue_free)


# ── Possession indicator ─────────────────────────────────────────────────────--

func _setup_possession() -> void:
	_poss_label = Label.new()
	_poss_label.layout_mode    = 1   # LAYOUT_MODE_ANCHORS
	_poss_label.offset_left    = 18.0
	_poss_label.offset_top     = 16.0
	_poss_label.offset_right   = 18.0   # grows to fit the name
	_poss_label.offset_bottom  = 44.0
	_poss_label.add_theme_font_size_override("font_size", 18)
	_poss_label.add_theme_stylebox_override("normal", backing())
	_poss_label.text = "POSS  —"
	$UIRoot.add_child(_poss_label)
	set_possession(-1)


## Show which team has the ball: 0 = home, 1 = away, -1 = loose.
func set_possession(team: int) -> void:
	if team == _possession or _poss_label == null:
		return
	_possession = team
	match team:
		0:
			_poss_label.text = "POSS  " + _team_names[0]
			_poss_label.add_theme_color_override("font_color", _team_colors[0])
		1:
			_poss_label.text = "POSS  " + _team_names[1]
			_poss_label.add_theme_color_override("font_color", _team_colors[1])
		_:
			_poss_label.text = "POSS  —"
			_poss_label.add_theme_color_override("font_color", C_POSS_NONE)


# ── Per-seat player panels (colour) ─────────────────────────────────--

## Build one bottom-left panel per human seat: a colour-coded label (matching the
## player's on-pitch selection marker). `slots` is the match
## scene's Array[PlayerInput]; each must expose label, team and marker_color.
func setup_player_hud(slots: Array) -> void:
	for p in _player_panels:
		if is_instance_valid(p["root"]):
			p["root"].queue_free()
	_player_panels.clear()
	_teams_here.clear()
	_sides_here.clear()
	for i in slots.size():
		var slot = slots[i]
		var root := Control.new()
		root.layout_mode   = 1
		root.anchor_top    = 1.0
		root.anchor_bottom = 1.0
		root.offset_left   = 18.0
		root.offset_right  = 18.0 + PHUD_W
		var y := -PHUD_BOTTOM - i * 28.0
		root.offset_top    = y
		root.offset_bottom = y + 24.0
		root.mouse_filter  = Control.MOUSE_FILTER_IGNORE

		var label := Label.new()
		label.text = "%s  %s" % [slot.label, _team_names[slot.team]]
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", slot.marker_color)
		root.add_child(label)
		label.name = "Seat"

		var style := Label.new()
		style.add_theme_font_size_override("font_size", 20)
		root.add_child(style)

		var target := Label.new()
		target.add_theme_font_size_override("font_size", 20)
		target.position.x = label.get_combined_minimum_size().x + 18.0
		root.add_child(target)

		var quick := Label.new()
		quick.name = "Quick"
		quick.add_theme_font_size_override("font_size", 20)
		root.add_child(quick)

		$UIRoot.add_child(root)
		_player_panels.append({"root": root, "style": style, "target": target, "quick": quick, "team": slot.team})
		if not slot.is_away:
			_sides_here.append(slot.team)
		if not slot.is_away and slot.player_id == 0:
			_teams_here.append(slot.team)
		_line_up_panel(_player_panels[-1])


## Beside a seat's name: what the player they have is known for.
func set_style(seat: int, kind: PlayerStyle.Kind) -> void:
	if seat >= _player_panels.size():
		return
	var label: Label = _player_panels[seat]["style"]
	if label.text == PlayerStyle.NAMES[kind]:
		return
	label.text = PlayerStyle.NAMES[kind]
	label.add_theme_color_override("font_color", StyleBadge.COLORS[kind])
	_line_up_panel(_player_panels[seat])


## Beside a seat's name: what they are to do in the match, and how much of it is done.
func set_target(seat: int, text: String, is_met: bool) -> void:
	var label: Label = _player_panels[seat]["target"]
	if label.text == text:
		return
	label.text = text
	label.add_theme_color_override("font_color", C_TARGET_MET if is_met else Color.WHITE)
	_line_up_panel(_player_panels[seat])


## `team` has been asked to do something new, or NONE for its own tactics again (see QuickTactics).
func show_quick(team: int, kind: int) -> void:
	if team not in [0, 1] or kind < 0 or kind >= QuickTactics.NAMES.size():
		return
	cued.emit(&"show_quick", [team, kind])
	_quick[team] = kind
	for panel: Dictionary in _player_panels:
		_line_up_panel(panel)
	if team not in _teams_here:
		return   # it is for that team to know
	quick_told.emit(kind)
	_quick_words.text = "Team: %s" % (QuickTactics.NAMES[kind] if kind != QuickTactics.Kind.NONE else "Usual tactics")
	_quick_words.add_theme_color_override("font_color", C_QUICK[kind])
	_quick_words.self_modulate.a = 1.0
	if _quick_fade != null:
		_quick_fade.kill()
	_quick_fade = create_tween()
	_quick_fade.tween_interval(1.1)
	_quick_fade.tween_property(_quick_words, "self_modulate:a", 0.0, 0.4)   # as set_break() has the other


func _setup_quick_words() -> void:
	_quick_words.name = "QuickWords"
	_quick_words.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_quick_words.offset_top = -QUICK_BOTTOM - 40.0
	_quick_words.offset_bottom = -QUICK_BOTTOM
	_quick_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quick_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_words.add_theme_font_size_override("font_size", 30)
	_quick_words.self_modulate.a = 0.0
	$UIRoot.add_child(_quick_words)


## Put what is said in a seat's line one after another, leaving out what is empty.
func _line_up_panel(panel: Dictionary) -> void:
	var quick: Label = panel["quick"]
	var kind := _quick[panel["team"]] if panel["team"] in _teams_here else QuickTactics.Kind.NONE
	quick.text = QuickTactics.NAMES[kind]
	quick.add_theme_color_override("font_color", C_QUICK[kind])
	var x := 0.0
	for label: Label in [panel["root"].get_node("Seat"), panel["style"], panel["target"], quick]:
		label.position.x = x
		if label.text != "":
			x += label.get_combined_minimum_size().x + 18.0


# ── Minimap ──────────────────────────────────────────────────────────────────--

## Create the corner minimap and wire it to the live match sources.
func setup_minimap(team_a: Array, team_b: Array, ball: Node2D, half_length: float, half_width: float) -> void:
	_minimap = Minimap.new()
	_minimap.layout_mode   = 1
	_minimap.anchor_left   = 1.0
	_minimap.anchor_right  = 1.0
	_minimap.anchor_top    = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left   = -MINIMAP_W - 18.0
	_minimap.offset_right  = -18.0
	_minimap.offset_top    = -MINIMAP_H - 18.0
	_minimap.offset_bottom = -18.0
	_minimap.mouse_filter  = Control.MOUSE_FILTER_IGNORE
	_minimap.team_colors = _team_colors
	_minimap.configure(team_a, team_b, ball, half_length, half_width)
	$UIRoot.add_child(_minimap)


# ── Who is off ───────────────────────────────────────────────────────────────

## [team, shirt, minutes left in the sin bin or -1 for good], for each player who is off the pitch.
var _absent: Array = []
var _absent_rows: Array[HBoxContainer] = []

## Show who is off, beside the clock on their team's side: a card, their number and the minutes left.
func show_absences(absent: Array) -> void:
	if absent == _absent:
		return
	_absent = absent
	cued.emit(&"show_absences", [absent])
	if _absent_rows.is_empty():
		for team in 2:
			var row := HBoxContainer.new()
			row.layout_mode  = 1
			row.anchor_left  = 0.5
			row.anchor_right = 0.5
			row.offset_top    = 54.0
			row.offset_bottom = 80.0
			row.grow_horizontal = Control.GROW_DIRECTION_BEGIN if team == 0 else Control.GROW_DIRECTION_END
			row.offset_left  = -ABSENT_FROM if team == 0 else ABSENT_FROM
			row.offset_right = row.offset_left
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.draw.connect(func() -> void:
				if row.get_child_count() > 0:
					row.draw_style_box(backing(), Rect2(Vector2.ZERO, row.size).grow_individual(8.0, 0.0, 8.0, 4.0)))
			$UIRoot.add_child(row)
			_absent_rows.append(row)
	for row in _absent_rows:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
		row.queue_redraw()
	for entry: Variant in absent:
		if not entry is Array or entry.size() != 3:
			continue
		var left := int(entry[2])
		var card := ColorRect.new()
		card.color = MatchOfficial.CARD_COLORS[Referee.Card.RED if left < 0 else Referee.Card.BLACK]
		card.custom_minimum_size = Vector2(13.0, 18.0)
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.draw.connect(func() -> void:   # or a black one is lost on the panel
			card.draw_rect(Rect2(Vector2.ZERO, card.size), Color.WHITE, false, 2.0))
		var label := Label.new()
		label.text = "No. %d" % int(entry[1]) + ("" if left < 0 else "  %d min" % left)
		label.add_theme_font_size_override("font_size", 20)
		var row := _absent_rows[clampi(int(entry[0]), 0, 1)]
		row.add_child(card)
		row.add_child(label)


# ── Cards ────────────────────────────────────────────────────────────────────--

func _setup_card() -> void:
	_card_rect = ColorRect.new()
	_card_rect.layout_mode   = 1
	_card_rect.anchor_left   = 0.5
	_card_rect.anchor_right  = 0.5
	_card_rect.anchor_top    = 0.0    # clear of the player lining up the free
	_card_rect.anchor_bottom = 0.0
	_card_rect.offset_left   = -28.0
	_card_rect.offset_right  =  28.0
	_card_rect.offset_top    = 146.0
	_card_rect.offset_bottom = 226.0
	_card_rect.pivot_offset  = Vector2(28.0, 40.0)
	_card_rect.mouse_filter  = Control.MOUSE_FILTER_IGNORE
	_card_rect.visible       = false
	_card_rect.draw.connect(func() -> void:   # or a black one is lost on the grass
		_card_rect.draw_rect(Rect2(Vector2.ZERO, _card_rect.size), Color.WHITE, false, 6.0))
	$UIRoot.add_child(_card_rect)


## Flash a card (Referee.Card) with a quick pop-and-settle tween.
func show_card(card: int) -> void:
	if _card_rect == null or not MatchOfficial.CARD_COLORS.has(card):
		return
	cued.emit(&"show_card", [card])
	_card_rect.color   = MatchOfficial.CARD_COLORS[card]
	_card_rect.visible = true
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	# Pop in (overshoot scale + spin), hold, then drop away.
	_card_rect.scale    = Vector2(0.1, 0.1)
	_card_rect.rotation = -0.6
	_card_tween = create_tween()
	_card_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_card_tween.tween_property(_card_rect, "scale", Vector2(1.0, 1.0), 0.25)
	_card_tween.parallel().tween_property(_card_rect, "rotation", 0.0, 0.25)
	_card_tween.tween_interval(1.1)
	_card_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_card_tween.tween_property(_card_rect, "scale", Vector2(0.1, 0.1), 0.2)
	_card_tween.tween_callback(func() -> void: _card_rect.visible = false)
