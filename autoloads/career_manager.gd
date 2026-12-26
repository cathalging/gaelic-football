extends Node
## CareerManager — owns the active career save and all career-mode systems.
##
## A "career" is the full persistent state of a save: clubs, players, fixtures and history.
## This manager is mode-agnostic — the same Career data backs both Manager and Player
## careers; GameManager.career_mode decides which slice the UI exposes. The rules live in
## systems/career/; this is the only place that changes the active career.
##
## A round goes like this. The other matches in the managed club's division are simulated in
## the background whenever the career hub is open. The managed match is played or simulated.
## When every one has a result, the round closes, the career is saved and round_completed
## fires.

signal career_started
## The managed match has a result, or was not needed, and the rest are being finished.
signal round_closing
signal round_completed
## The managed club's line-up or tactics changed.
signal team_changed

const SAVE_PATH := "user://careers/manager.json"

## The loaded save. null when at the main menu / no career active.
var active_career: Career = null

var _simulator: RoundSimulator = null
## The managed fixture while it is being played in the match scene, else null.
var _playing: FixtureData = null
var _closing := false
## A line-up or tactics change is waiting to be saved (see pause_background).
var _unsaved := false


func _ready() -> void:
	MatchEngine.match_finished.connect(_on_match_finished)


func _process(_delta: float) -> void:
	if _closing and _playing == null and _simulator.is_done():
		_complete_round()


## The simulator's thread must have stopped before the engine shuts down.
func _exit_tree() -> void:
	pause_background()


# ── Starting, saving and loading ───────────────────────────────────────────────

## Start a career in charge of the named county (see CareerFactory.COUNTIES), and save it
## over any earlier one.
func new_career(club_name: String, career_seed: int) -> void:
	_set_career(CareerFactory.create(club_name, career_seed))
	save_career()
	career_started.emit()


func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


## Returns false, leaving the active career alone, if there is no readable save.
func load_career(path: String = SAVE_PATH) -> bool:
	var career := CareerStore.read(path)
	if career == null:
		return false
	_set_career(career)
	career_started.emit()
	return true


func save_career(path: String = SAVE_PATH) -> bool:
	var ok := active_career != null and CareerStore.write(active_career, path)
	_unsaved = false
	if not ok:
		push_error("CareerManager: could not save the career to %s" % path)
	return ok


# ── The current round ──────────────────────────────────────────────────────────

## The managed club's match this round, or null if it has none (it missed the final, or
## the season is over).
func managed_fixture() -> FixtureData:
	for f in _division_fixtures():
		if f.home == active_career.managed_club or f.away == active_career.managed_club:
			return f
	return null


## Play the managed match by hand from `seat`. Its team is filled in here.
func play_match(seat: MatchPlayerSlot) -> void:
	if not _kick_off():
		return
	seat.team = _managed_side()
	MatchEngine.play(_playing.home, _playing.away, _playing.match_seed, seat)


## Watch the managed match from the sideline, with the AI playing for both teams.
func watch_match() -> void:
	if _kick_off():
		MatchEngine.watch(_playing.home, _playing.away, _playing.match_seed, _managed_side())


## Get the managed match ready for the match scene. False if there isn't one to play.
func _kick_off() -> bool:
	var fixture := managed_fixture()
	if fixture == null or fixture.played or _closing:
		return false
	pause_background()
	_playing = fixture
	return true


func _managed_side() -> int:
	return 0 if _playing.home == active_career.managed_club else 1


## Finish the round without playing: simulate the managed match, if there is one.
func simulate_round() -> void:
	if _closing or LeagueRules.is_season_over(active_career):
		return
	var fixture := managed_fixture()
	if fixture != null and not fixture.played:
		_simulator.add(fixture)
	_close_round()


## True while the round's last results are being worked out.
func is_closing_round() -> bool:
	return _closing


## How much of the round is simulated so far (0..1).
func round_progress() -> float:
	return _simulator.progress()


## Let the background simulation run. Call from menus only: it slows down a played match.
func resume_background() -> void:
	_playing = null   # back in the menus, so a match that was left early does not count
	if _simulator != null:
		_simulator.resume()


## Stop the background simulation, and save any team changes. Call when leaving the menus.
func pause_background() -> void:
	if _simulator != null:
		_simulator.pause()
	if _unsaved:
		save_career()


# ── The managed team ───────────────────────────────────────────────────────────

## Swap two players in the managed squad, by their place in ClubData.squad.
func swap_players(a: int, b: int) -> void:
	var squad := active_career.managed_club.squad
	var moved := squad[a]
	squad[a] = squad[b]
	squad[b] = moved
	_team_changed()


func pick_best_team() -> void:
	SquadRules.pick_best(active_career.managed_club)
	_team_changed()


## Pick an option from TacticsChoices for the managed club.
func set_tactic(choice: int, option: int) -> void:
	TacticsChoices.apply(active_career.managed_club.tactics, choice, option)
	_team_changed()


func _team_changed() -> void:
	_unsaved = true
	team_changed.emit()


## Move on from a finished season to the next.
func start_next_season() -> void:
	if not LeagueRules.is_season_over(active_career):
		return
	CareerFactory.start_next_season(active_career)
	_prepare_round()
	resume_background()
	save_career()


# ── Internals ──────────────────────────────────────────────────────────────────

func _set_career(career: Career) -> void:
	pause_background()
	active_career = career
	_playing = null
	_prepare_round()


## Queue the round's other matches. The work starts at resume_background().
func _prepare_round() -> void:
	_closing = false
	_simulator = RoundSimulator.new()
	var managed := managed_fixture()
	for f in _division_fixtures():
		if f != managed and not f.played:
			_simulator.add(f)
	if managed != null and managed.played:   # saved after full time, before the round closed
		_close_round()


func _close_round() -> void:
	_closing = true
	if _playing == null:
		_simulator.resume()
	round_closing.emit()


func _on_match_finished(result: Dictionary) -> void:
	if _playing == null:
		return   # Quick Play
	_playing.result = result
	_playing.played = true
	_file_report(_playing)
	save_career()
	_close_round()


func _complete_round() -> void:
	_simulator.apply()
	_closing = false
	var career := active_career
	for f in career.fixtures:
		if f.round_number == career.current_round and not f.played:
			# Other divisions only need a scoreline, so they use the instant simulator.
			f.result = MatchSimulator.simulate(f.home, f.away, f.match_seed)
			f.played = true
		_file_report(f)
	if career.current_round == LeagueRules.LEAGUE_ROUNDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([career.career_seed, career.season, "finals"])
		LeagueRules.add_finals(career, rng)
	career.current_round += 1
	career.current_day += LeagueRules.DAYS_PER_ROUND
	_prepare_round()
	resume_background()
	save_career()
	round_completed.emit()


## Add a finished match to the players' seasons. Only the managed club's matches keep the
## whole report, because it is most of the size of a save.
func _file_report(f: FixtureData) -> void:
	var report: MatchReport = f.result.get("report")
	f.result.erase("report")
	if report != null:
		SeasonStats.add_match(active_career.season, f.home, f.away, report)
		if f.home == active_career.managed_club or f.away == active_career.managed_club:
			f.report = report


func _division_fixtures() -> Array[FixtureData]:
	return LeagueRules.round_fixtures(active_career, active_career.current_round,
			active_career.managed_club.division)
