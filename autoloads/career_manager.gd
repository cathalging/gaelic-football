extends Node
## CareerManager — owns the active career save and all career-mode systems.
##
## A "career" is the full persistent state of a save: clubs, players, fixtures and history.
## This manager is mode-agnostic — the same Career data backs both Manager and Player
## careers; GameManager.career_mode decides which slice the UI exposes. The rules live in
## systems/career/; this is the only place that changes the active career.
##
## A round goes like this. In a county career the other matches in the managed club's
## division are simulated in the background whenever the career hub is open. Every other match
## uses the instant simulator, as there are too many of them in a professional career. The managed match is played or simulated.
## When every one has a result, the round closes, the career is saved and round_completed
## fires.

signal career_started
## The managed match has a result, or was not needed, and the rest are being finished.
signal round_closing
signal round_completed
## The managed club's line-up or tactics changed.
signal team_changed

const SAVE_DIR := "user://careers"

## The loaded save. null when at the main menu / no career active.
var active_career: Career = null
## The file the active career is saved to.
var save_path := ""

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

## Start a career in charge of the named club (see CareerFactory.clubs_of), in a save file of
## its own.
func new_career(club_name: String, career_seed: int, world: String = Career.COUNTY) -> void:
	save_path = _free_path()
	_set_career(CareerFactory.create(club_name, career_seed, world))
	save_career()
	career_started.emit()


## Start a Player Career (see PlayerCareerFactory), in a save file of its own. `player` is the
## player as PlayerCareerFactory.new_player() makes them, and `kind` the kind they are.
func new_player_career(club_name: String, career_seed: int, player: PlayerData, kind: int) -> void:
	save_path = _free_path()
	_set_career(PlayerCareerFactory.create(club_name, career_seed, player.display_name.get_slice(" ", 0),
			player.display_name.get_slice(" ", 1), player.nationality, player.position, kind, player.look))
	save_career()
	career_started.emit()


## Every saved career of one kind, the latest first. One that can't be read is in both.
func saves(of_players: bool = false) -> Array[SaveSummary]:
	var out: Array[SaveSummary] = []
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		for file in DirAccess.get_files_at(SAVE_DIR):
			if file.get_extension() != "json":
				continue
			var save := CareerStore.summary(SAVE_DIR.path_join(file))
			if not save.is_readable or (save.player != "") == of_players:
				out.append(save)
	out.sort_custom(func(a: SaveSummary, b: SaveSummary) -> bool:
		return a.saved_at > b.saved_at if a.saved_at != b.saved_at else a.path > b.path)
	return out


## Returns false, leaving the active career alone, if the save can't be read.
func load_career(path: String) -> bool:
	var career := CareerStore.read(path)
	if career == null:
		return false
	save_path = path
	_set_career(career)
	career_started.emit()
	return true


func save_career() -> bool:
	var ok := active_career != null and CareerStore.write(active_career, save_path)
	_unsaved = false
	if not ok:
		push_error("CareerManager: could not save the career to %s" % save_path)
	return ok


func delete_save(path: String) -> void:
	DirAccess.remove_absolute(path)
	if path == save_path:
		pause_background()
		active_career = null
		_simulator = null


## A file name no saved career has.
func _free_path() -> String:
	var number := 1
	while FileAccess.file_exists("%s/career_%d.json" % [SAVE_DIR, number]):
		number += 1
	return "%s/career_%d.json" % [SAVE_DIR, number]


# ── The current round ──────────────────────────────────────────────────────────

## The managed club's match this round, or null if it has none (it missed the final, or
## the season is over).
func managed_fixture() -> FixtureData:
	return LeagueRules.club_fixture(active_career, active_career.managed_club,
			active_career.current_round)


## Play the managed match by hand from `seat`. Its team is filled in here, and in a Player Career
## the one player it controls.
func play_match(seat: MatchPlayerSlot) -> void:
	if not _kick_off():
		return
	seat.team = _managed_side()
	seat.player_id = active_career.controlled_player.id if active_career.is_player_career() else 0
	MatchEngine.play(_playing.home, _playing.away, _playing.match_seed, seat)


## Watch the managed match from the sideline, with the AI playing for both teams.
func watch_match() -> void:
	if _kick_off():
		MatchEngine.watch(_playing.home, _playing.away, _playing.match_seed, _managed_side())


## Get the managed match ready for the match scene. False if there isn't one to play.
func _kick_off() -> bool:
	var fixture := managed_fixture()
	if fixture == null or fixture.played or _closing or _must_choose_club():
		return false
	pause_background()
	_playing = fixture
	return true


## A sacked manager, or a player whose contract is up, needs a club before the season goes on.
func _must_choose_club() -> bool:
	return active_career.is_sacked or PlayerDeals.must_choose(active_career)


func _managed_side() -> int:
	return 0 if _playing.home == active_career.managed_club else 1


## Finish the round without playing: simulate the managed match, if there is one.
func simulate_round() -> void:
	if _closing or _must_choose_club() or LeagueRules.is_season_over(active_career):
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


# ── Decisions ──────────────────────────────────────────────────────────────────

## Carry out something the manager decided (see DecisionRules). Every change a manager makes
## comes through here. Returns false if it isn't allowed.
func decide(decision: ManagerDecision) -> bool:
	decision.season = active_career.season
	decision.week = active_career.current_round
	var club := active_career.managed_club
	var is_answer := decision.kind == DecisionRules.ANSWER   # which may be to take another job
	if is_answer and _simulator != null:
		_simulator.pause()   # a new club's players may be in a match it is working on
	var is_done := DecisionRules.apply(active_career, decision)
	if active_career.managed_club != club:
		_prepare_round()
	if is_answer:
		resume_background()
	if not is_done:
		return false
	active_career.decisions.append(decision)
	_unsaved = true
	team_changed.emit()
	return true


## Swap two players in the managed squad, by their place in ClubData.squad.
func swap_players(a: int, b: int) -> void:
	var club := active_career.managed_club
	decide(ManagerDecision.make(DecisionRules.SWAP_PLAYERS, club,
			[club.squad[a].id, club.squad[b].id]))


func pick_best_team() -> void:
	decide(ManagerDecision.make(DecisionRules.PICK_BEST, active_career.managed_club))


## Something the tactics editor reports: one of TacticsEdits.KINDS, or a kind from DecisionRules
## that saves or uses named tactics.
func change_tactics(kind: String, numbers: Array[int], words: Array[String]) -> void:
	decide(ManagerDecision.make(kind, active_career.managed_club, numbers, words))


## Set the managed club's training: a SquadLife.Intensity and a place in FOCUS_NAMES.
func set_training(intensity: int, focus: int) -> void:
	decide(ManagerDecision.make(DecisionRules.SET_TRAINING, active_career.managed_club,
			[intensity, focus]))


## Answer a message in the inbox with one of its choices.
func answer_message(message_id: int, choice: int) -> void:
	decide(ManagerDecision.make(DecisionRules.ANSWER, active_career.managed_club,
			[message_id, choice]))


## Bid for a player at another club (see TransferRules.bid).
func make_bid(player_id: int, fee: int) -> void:
	_deal(DecisionRules.BID, [player_id, fee])


## Offer a player a contract at the managed club (see ContractRules.offer).
func offer_contract(player_id: int, wage: int, until: int) -> void:
	_deal(DecisionRules.OFFER_CONTRACT, [player_id, wage, until])


## Put one of the managed club's players up for sale, or take them off the market.
func list_player(player_id: int, for_sale: bool) -> void:
	_deal(DecisionRules.LIST_PLAYER, [player_id, int(for_sale)])


func release_player(player_id: int) -> void:
	_deal(DecisionRules.RELEASE, [player_id])


## Borrow a player from another club until the end of the season.
func borrow_player(player_id: int) -> void:
	_deal(DecisionRules.LOAN_IN, [player_id])


## Send one of the managed club's young players out to play.
func lend_player(player_id: int) -> void:
	_deal(DecisionRules.LOAN_OUT, [player_id])


## Have a player elsewhere watched by a scout, or call the scout back.
func scout_player(player_id: int, watch: bool) -> void:
	_deal(DecisionRules.SCOUT, [player_id, int(watch)])


## Whether the managed club's board may sack the manager.
func allow_sacking(allowed: bool) -> void:
	_deal(DecisionRules.SET_SACKING, [int(allowed)])


func build_academy() -> void:
	_deal(DecisionRules.BUILD_ACADEMY, [])


func _deal(kind: String, numbers: Array[int]) -> void:
	decide(ManagerDecision.make(kind, active_career.managed_club, numbers))


## Something the person decided in a Player Career: one of the kinds in PlayerDecisions.
func decide_as_player(kind: String, numbers: Array[int] = []) -> void:
	decide(ManagerDecision.make(kind, active_career.managed_club, numbers))


## Not a decision, as it changes nothing about the game.
func mark_read(message_id: int) -> void:
	var m := Inbox.by_id(active_career, message_id)
	if m != null and not m.is_read:
		m.is_read = true
		_unsaved = true


## Move on from a finished season to the next.
func start_next_season() -> void:
	if not LeagueRules.is_season_over(active_career) \
			or (active_career.is_player_career() and PlayerLife.is_over(active_career)):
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
	if active_career.world == Career.COUNTY:
		for f in LeagueRules.round_fixtures(active_career, active_career.current_round,
				active_career.managed_club.division):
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
	WeekRules.file_report(active_career, _playing)
	save_career()
	_close_round()


func _complete_round() -> void:
	_simulator.apply()
	_closing = false
	var career := active_career
	WeekRules.finish_week(career)
	_prepare_round()
	resume_background()
	save_career()
	round_completed.emit()
