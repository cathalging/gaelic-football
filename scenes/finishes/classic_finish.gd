class_name ClassicFinish
extends "res://scenes/match/match_scene.gd"
## ClassicFinish — a match picked up near its end, for a medal (see Finish).
##
## It is the match, with nothing in its rules changed: only where it starts, and what is shown once it is over.

const WORDS_TIME := 3.0
const LIGHT_WIND := 0.35     # share of the strongest, at most, when a finish doesn't say
const C_REACHED := Color8(140, 230, 120)

var finish: Finish = null
## What it came to, once it is over.
var medal := Finish.Medal.NONE

var _their_scores := 0


func _ready() -> void:
	finish = Finishes.find(GameManager.match_config.finish)
	super()
	%MatchMenu.can_start_again = true
	_build_panel()
	_pick_up()


## Nobody is lost to bad luck in so short a time.
func _has_injuries() -> bool:
	return false


func _setup_wind() -> void:
	_ball.wind = finish.wind * WIND_MAX if finish.wind != Vector2.ZERO \
			else Vector2.RIGHT.rotated(_rng.randf_range(0.0, TAU)) * _rng.randf() * LIGHT_WIND * WIND_MAX


# None of what a match opens with.

func _throw_in() -> void:
	pass


func _wait_for_parade(_occasion: MatchOccasion) -> void:
	pass


func _say_first_words() -> void:
	pass


# ── Where it starts ───────────────────────────────────────────────────────────

## Set the score and the clock, and restart play.
func _pick_up() -> void:
	_half = MatchEnding.FULL_TIME
	_match_time = MatchEnding.seconds(_half) - finish.minutes * 60.0
	_home_goals = finish.our_score.x
	_home_points = finish.our_score.y
	_away_goals = finish.their_score.x
	_away_points = finish.their_score.y
	_recorder.set_clock(_half, _match_time)
	_commentary.pick_up(_lead(), _recorder.minute)
	_hud.update_score(_home_goals, _home_points, _away_goals, _away_points)
	_update_clock_display()
	if finish.we_lack != -1:
		_squads[0].start_without(finish.we_lack)
	if finish.they_lack != -1:
		_squads[1].start_without(finish.they_lack)
	_make_changes()   # they go off, and the other side sees the score
	_crowd_audio.react_start()
	_tell_crowd_stakes()
	match finish.start:
		Finish.Start.KICKOUT_OURS: _award_kickout(0)
		Finish.Start.KICKOUT_THEIRS: _award_kickout(1)
		Finish.Start.FREE_OURS: _start_from_free(0)
		Finish.Start.FREE_THEIRS: _start_from_free(1)
		Finish.Start.PENALTY_OURS:
			_stand_around(0, _penalty_spot(0))
			_award_set_piece(PENALTY, _penalty_spot(0), _nearest_player(0, _penalty_spot(0)))
	_hud.show_words(finish.situation(), WORDS_TIME)
	_camera.global_position = PitchProjection.ground(_ball.global_position)
	_update_panel()


func _start_from_free(team: int) -> void:
	_stand_around(team, finish.spot)
	_award_free(team, finish.spot)


## Put everybody where they would be with `team` on the ball at `spot`.
func _stand_around(team: int, spot: Vector2) -> void:
	for t in _all_players():
		var ai := t as AIPlayer
		if ai.is_keeper:
			continue
		ai.global_position = _clamp_to_pitch(TeamPlanner.usual_spot(ai.brief, _tactics_a if ai.team == 0 else _tactics_b,
				spot, ai._attack_dir, ai.team == team))


# ── The medals ────────────────────────────────────────────────────────────────

func _score_for_away(is_goal: bool) -> void:
	_their_scores += 1
	super(is_goal)


## What it would be if it ended now.
func _medal_now() -> Finish.Medal:
	return finish.medal_for(_lead(), _home_goals - finish.our_score.x, _their_scores)


func _build_panel() -> void:
	%FinishTitle.text = finish.title
	for kind: Finish.Medal in [Finish.Medal.BRONZE, Finish.Medal.SILVER, Finish.Medal.GOLD]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(MedalIcon.make(kind, 26.0))
		var words := Label.new()
		words.theme_type_variation = &"SmallLabel"
		words.text = finish.target(kind)
		row.add_child(words)
		%Targets.add_child(row)


func _physics_process(delta: float) -> void:
	super(delta)
	_update_panel()


## The medal there would be now is lit.
func _update_panel() -> void:
	%FinishPanel.visible = not _full_time
	var now := _medal_now()
	for i in %Targets.get_child_count():
		(%Targets.get_child(i) as Control).modulate = C_REACHED if i + 1 == now else Color.WHITE


## The medal goes by the score as the whistle blows.
func _finish() -> void:
	medal = _medal_now()
	_is_final = _is_final and _winner() == 0   # nobody wants to watch the others lift it
	_update_panel()
	await super()


func _show_result(_result: Dictionary, _final_report: MatchReport) -> void:
	var level := GameManager.match_config.difficulty
	var is_best := FinishRecords.load_saved().note(finish.id, level, medal)
	%FinishCard.open(finish, medal, is_best, _score_line(), level)


func start_again() -> void:
	get_tree().paused = false
	GameManager.start_finish(finish.id)


func start_next() -> void:
	var all := Finishes.all()
	GameManager.start_finish(all[(all.find(finish) + 1) % all.size()].id)
