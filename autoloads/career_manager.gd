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
##
## In a career shared by several managers (see Managers) they take turns at the same computer.
## Each finishes their week with finish_turn(), having played their match or not, and the round
## closes once everyone has.
##
## They can also be at different computers (see CareerSession). The host's CareerManager is the
## only one that changes the career: a guest's sends each decision to the host, and carries it out
## on its own copy when the host has. Everyone gets the whole career again when a week ends.
## Managers whose computer isn't connected are played at the host's.

signal career_started
## The managed match has a result, or was not needed, and the rest are being finished.
signal round_closing
signal round_completed
## The managed club's line-up or tactics changed.
signal team_changed
## Another manager takes the seat, in a shared career.
signal turn_changed
## A manager at another computer did something, or came or went.
signal others_changed
## There is something new to say about playing a match live with somebody at another computer, or
## nothing any more: see `invite`.
signal invite_changed
## For someone joining: what the host has to offer, why the host said no, and that they are in.
signal lobby_opened(lobby: SessionLobby)
signal joining_failed(why: String)
signal joined
## Saving stopped working, or works again: see `can_save`.
signal saving_changed

const SAVE_DIR := "user://careers"
## The one championship played outside a career (see QuickChampionship). Not among the careers.
const CHAMPIONSHIP_PATH := "user://championship.json"

## The loaded save. null when at the main menu / no career active.
var active_career: Career = null
## A live match being arranged with another computer, or null.
var invite: MatchInvite = null
## False while the last try at saving failed, because the disk is full or the file is locked.
var can_save := true
## The file the active career is saved to.
var save_path := ""

var _simulator: RoundSimulator = null
## The managed fixture while it is being played in the match scene, else null.
var _playing: FixtureData = null
var _closing := false
## A line-up or tactics change is waiting to be saved (see pause_background).
var _unsaved := false
## The other computers playing this career, or null if there are none.
var _session: CareerSession = null
var _next_progress := 0
## Live matches between computers, for the host.
var _meetings: Meetings = null
## What the match being played here is sent over, if it is live with other computers.
var _line: MatchLine = null
## In a Player Career, the seats of those at this computer who said what they play with, if there are several.
var _seats_here: Array[MatchPlayerSlot] = []
## For a guest while the host plays the round.
var _host_progress := 0.0
## Why a shared career ended, for the next screen to show once.
var _parting_words := ""


func _ready() -> void:
	MatchEngine.match_finished.connect(_on_match_finished)
	process_mode = PROCESS_MODE_ALWAYS   # the others don't stop when a match here is paused


func _process(_delta: float) -> void:
	var session := _session   # it may be dropped for what it hears
	if session != null:
		session.poll()
	if not _closing or is_guest() or _playing != null:
		return
	if _simulator.is_done():
		_complete_round()
	elif _session != null and Time.get_ticks_msec() > _next_progress:
		_next_progress = Time.get_ticks_msec() + 400
		_session.tell_progress(_simulator.progress())


## The simulator's thread must have stopped before the engine shuts down.
func _exit_tree() -> void:
	pause_background()
	if _session != null:
		_session.close()


# ── Starting, saving and loading ───────────────────────────────────────────────

## Start a career in charge of the named club (see CareerFactory.clubs_of), in a save file of
## its own. `form` says who the manager is.
func new_career(club_name: String, career_seed: int, world: String = Career.COUNTY,
		form: ManagerForm = null) -> void:
	pause_background()   # the open career goes in its own file
	save_path = _free_path()
	_set_career(CareerFactory.create(club_name, career_seed, world))
	if form != null:
		Bainisteoir.set_profile(active_career, form)
	JobRules.first_day(active_career)
	save_career()
	career_started.emit()


## Start a Player Career (see PlayerCareerFactory), in a save file of its own. `player` is the
## player as PlayerCareerFactory.new_player() makes them, and `kind` the kind they are.
func new_player_career(club_name: String, career_seed: int, form: PlayerForm) -> void:
	pause_background()   # the open career goes in its own file
	save_path = _free_path()
	_set_career(PlayerCareerFactory.create(club_name, career_seed, form.first_name, form.surname,
			form.nationality, PlayerCareerFactory.POSITIONS[form.position], form.kind, form.look(),
			form.province))
	save_career()
	career_started.emit()


## The person's own player has retired, and now manages a club in the same world, in a save file of its own.
## The Player Career is kept as it was.
func go_into_management(club_id: int) -> void:
	save_career()
	var career := CareerStore.from_text(CareerStore.to_text(active_career))
	if not SecondCareer.begin(career, club_id):
		return
	pause_background()
	save_path = _free_path()
	_set_career(career)
	save_career()
	career_started.emit()


## Start a championship on its own with a county, in place of the last one.
func new_championship(county: String, career_seed: int) -> void:
	pause_background()   # the open career goes in its own file
	save_path = CHAMPIONSHIP_PATH
	_set_career(QuickChampionship.create(county, career_seed))
	save_career()
	career_started.emit()


## Gather friends for a championship, to be started with begin_championship().
func gather_championship(county: String, career_seed: int, person: String) -> void:
	pause_background()
	save_path = CHAMPIONSHIP_PATH
	_set_career(QuickChampionship.gather(county, career_seed, person))
	save_career()
	career_started.emit()


## Everybody is here, so the first round can be played.
func begin_championship() -> void:
	if is_guest() or not active_career.is_gathering:
		return
	QuickChampionship.begin(active_career)
	_first_turn()
	_prepare_round()
	_start_week()


## Gather again after a championship with friends. Those at other computers stay connected.
func gather_again(career_seed: int) -> void:
	if is_guest() or not LeagueRules.is_season_over(active_career):
		return
	pause_background()
	var old := active_career
	active_career = QuickChampionship.gather_again(old, career_seed)
	active_career.seat = old.seat
	if _session != null:
		_session.follow(old.managers, active_career.managers)
	_prepare_round()
	_start_week()


## The championship that can be carried on with, or null.
func saved_championship() -> SaveSummary:
	return CareerStore.summary(CHAMPIONSHIP_PATH) if FileAccess.file_exists(CHAMPIONSHIP_PATH) else null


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
	pause_background()   # the open career goes in its own file
	save_path = path
	_set_career(career)
	career_started.emit()
	return true


func save_career() -> bool:
	if is_guest():   # the host keeps it
		return true
	var ok := active_career != null and CareerStore.write(active_career, save_path)
	_unsaved = not ok
	if ok != can_save:
		can_save = ok
		saving_changed.emit()
	if not ok:
		push_error("CareerManager: could not save the career to %s" % save_path)
	return ok


func delete_save(path: String) -> void:
	if path == save_path:
		_unsaved = false   # or pausing would write it again
		pause_background()
		active_career = null
		_simulator = null
		_playing = null
		_closing = false   # its round may have been under way
	DirAccess.remove_absolute(path)


## A file name no saved career has.
func _free_path() -> String:
	var number := 1
	while FileAccess.file_exists("%s/career_%d.json" % [SAVE_DIR, number]):
		number += 1
	return "%s/career_%d.json" % [SAVE_DIR, number]


# ── The current round ──────────────────────────────────────────────────────────

## The managed club's match this round, or in a Player Career the match of whichever team their
## player is with. null if it has none (it missed the final, or
## the season is over).
func managed_fixture() -> FixtureData:
	return LeagueRules.club_fixture(active_career, SeriesRules.team_of(active_career),
			active_career.current_round)


## The team somebody is with this week.
func _team_of(person: ManagerData) -> ClubData:
	var turn := active_career.seat
	active_career.seat = active_career.managers.find(person)
	var team := SeriesRules.team_of(active_career)
	active_career.seat = turn
	return team


## The same for somebody else.
func _fixture_of(person: ManagerData) -> FixtureData:
	var turn := active_career.seat
	active_career.seat = active_career.managers.find(person)
	var fixture := managed_fixture()
	active_career.seat = turn
	return fixture


## Whether the managed match can be played or watched now. Two managers who meet can choose to
## once both have finished everything else, so it is the second of them who gets the choice. If they
## are at different computers, the other is asked first. In a championship on its own there is nothing
## else to finish, so either can.
func can_kick_off() -> bool:
	var fixture := managed_fixture()
	if fixture == null or fixture.played or _closing or _must_choose_club() or active_career.is_gathering:
		return false
	if active_career.is_player_career():   # the last of the people in it to finish starts it
		return Managers.playing_in(active_career, fixture).all(func(seat: int) -> bool:
			return seat == active_career.seat or active_career.managers[seat].is_ready)
	var opponent := Managers.opponent_in(active_career, fixture, active_career.managed_club)
	return opponent == null or opponent.is_ready or active_career.is_championship_only


## Play the managed match by hand from `seat`. Its team is filled in here, and in a Player Career
## the one player it controls. Two managers who meet go to the lobby instead, to say who plays
## with what.
func play_match(seat: MatchPlayerSlot) -> void:
	_seats_here.clear()
	if _propose(Meetings.PLAY) or not _kick_off():
		return
	if _is_between_managers(_playing):
		MatchEngine.play_together(_playing.home, _playing.away, _playing.match_seed,
				ChampionshipRules.ending_of(_playing), _occasion())
		return
	if active_career.is_championship_only and managers_here().size() > 1:   # the others can join in
		MatchEngine.play_together(_playing.home, _playing.away, _playing.match_seed,
				ChampionshipRules.ending_of(_playing), _occasion(), _managed_side())
		return
	seat.team = _managed_side()
	seat.player_id = active_career.controlled_player.id if active_career.is_player_career() else 0
	if seat.player_id != 0:
		MatchTargets.fill_in(active_career, seat)
	MatchEngine.play(_playing.home, _playing.away, _playing.match_seed, seat,
			ChampionshipRules.ending_of(_playing), _occasion())


## In a championship with friends, ask those at other computers who have no match now to join in this one,
## on the same team.
func play_with_help() -> void:
	_propose(Meetings.TOGETHER)


## Whether there is anybody to ask. A guest doesn't know who is at their computer.
func can_ask_for_help() -> bool:
	return _session != null and active_career.is_championship_only and can_kick_off() \
			and not _is_between_managers(managed_fixture()) \
			and not _free_to_join(managed_fixture(), active_career.managers[active_career.seat]).is_empty()


## Those without a match of their own now who could come along to somebody else's in a championship, and
## are at another computer than they are. Only one from each computer.
func _free_to_join(fixture: FixtureData, person: ManagerData) -> Array[ManagerData]:
	var out: Array[ManagerData] = []
	if not active_career.is_championship_only:
		return out
	for m in active_career.managers:
		var own := LeagueRules.club_fixture(active_career, m.club, active_career.current_round)
		if m == person or (own != null and (own == fixture or not own.played)):
			continue
		if is_guest() or (_session.peer_of(m) != _session.peer_of(person) and _meetings.of(m) == null \
				and not (is_here(m) and (_playing != null or out.any(is_here)))):
			out.append(m)
	return out


## Play the match with several people's own players in it. Each slot has its player_id, and its team
## is filled in here.
func play_match_together(slots: Array[MatchPlayerSlot]) -> void:
	if slots.is_empty():
		return
	_seats_here = slots
	if _propose(Meetings.PLAY) or not _kick_off():
		return
	for slot in slots:
		slot.team = int(_playing.away.squad.any(func(p: PlayerData) -> bool: return p.id == slot.player_id))
		MatchTargets.fill_in(active_career, slot)
	MatchEngine.play_as_players(_playing.home, _playing.away, _playing.match_seed, slots, _occasion())


## Watch the managed match from the sideline, with the AI playing for both teams.
func watch_match() -> void:
	if not _propose(Meetings.WATCH) and _kick_off():
		MatchEngine.watch(_playing.home, _playing.away, _playing.match_seed, _managed_side(),
				_is_between_managers(_playing), ChampionshipRules.ending_of(_playing), _occasion())


## Get the managed match ready for the match scene. False if there isn't one to play.
func _kick_off() -> bool:
	if not can_kick_off():
		return false
	pause_background()
	_playing = managed_fixture()
	return true


## What sort of day it is for the match about to be played.
func _occasion() -> MatchOccasion:
	return Occasions.for_fixture(active_career, _playing)


func _is_between_managers(f: FixtureData) -> bool:
	return Managers.is_run_by_a_person(active_career, f.home) \
			and Managers.is_run_by_a_person(active_career, f.away)


## A sacked manager, or a player whose contract is up, needs a club before the season goes on.
func _must_choose_club() -> bool:
	return active_career.is_sacked or PlayerDeals.must_choose(active_career)


func _managed_side() -> int:
	return 0 if _playing.home == SeriesRules.team_of(active_career) else 1


## Go to the training ground for this week's session in a Player Career. While they are there they haven't
## finished their week, so in a shared career it can't end, and no match can start with them in it.
func start_session() -> void:
	if PlayerSession.can_train(active_career) and not active_career.managers[active_career.seat].is_ready:
		pause_background()
		GameManager.open_session(PlayerSession.drill(active_career), active_career.controlled_player,
				active_career.managed_club)


## Back from the training ground, with this many good tries, or -1 if they never started.
func finish_session(score: int) -> void:
	if score >= 0:
		decide_as_player(PlayerDecisions.TRAIN, [score])
	GameManager.open_career_hub()


## In a Player Career with one person, go through weeks without a match for them, until there is
## one, they are asked something, or the season is over.
func skip_to_match() -> void:
	if _closing or is_shared() or not active_career.is_player_career():
		return
	while managed_fixture() == null and not LeagueRules.is_season_over(active_career) \
			and not _must_choose_club():
		var asked := active_career.inbox.filter(Inbox.can_answer).size()
		WeekRules.finish_week(active_career)
		if active_career.inbox.filter(Inbox.can_answer).size() > asked:
			break
	_prepare_round()
	_start_week()


## Another county for whoever's turn it is, before a championship with friends starts.
func change_county(club_id: int) -> void:
	decide(ManagerDecision.make(DecisionRules.CHANGE_COUNTY, active_career.managed_club, [club_id]))


## In a championship with friends where nobody has a match this round, everybody at this computer has seen
## where they stand. It goes on when all have.
func go_on() -> void:
	if is_guest():
		finish_turn()
		return
	var waiting := managers_here().filter(func(m: ManagerData) -> bool: return not m.is_ready)
	for m: ManagerData in waiting:
		_carry_out(active_career.managers.find(m), ManagerDecision.make(DecisionRules.READY, m.club, [1]))


## Show the championship of somebody else at this computer, who can then play their match.
func show_person(seat: int) -> void:
	if not is_guest() and not _closing and seat != active_career.seat and is_here(active_career.managers[seat]):
		active_career.seat = seat
		turn_changed.emit()


## In a championship on its own, go through the rounds without a match for the county, until it has one
## or the championship is over.
func go_to_next_match() -> void:
	if _closing or not active_career.is_championship_only:
		return
	pause_background()
	while managed_fixture() == null and not LeagueRules.is_season_over(active_career):
		WeekRules.finish_week(active_career)
	_prepare_round()
	_start_week()


## Finish the round without playing: simulate the managed match, if there is one.
func simulate_round() -> void:
	if _closing or _must_choose_club() or LeagueRules.is_season_over(active_career):
		return
	var fixtures: Array[FixtureData] = []
	Managers.each_in_turn(active_career, func() -> void: fixtures.append(managed_fixture()))
	for fixture in fixtures:
		if fixture != null and not fixture.played:
			_simulator.add(fixture, [not Managers.is_run_by_a_person(active_career, fixture.home),
					not Managers.is_run_by_a_person(active_career, fixture.away)] as Array[bool])
	_close_round()


## Finish the rounds of the club championship that have no match for the manager, all at once. Not for
## shared careers, where the others may have matches.
func skip_autumn() -> void:
	if _closing or is_shared() or not ClubChampionship.can_skip(active_career):
		return
	pause_background()
	while ClubChampionship.can_skip(active_career):
		WeekRules.finish_week(active_career)
	_prepare_round()
	_start_week()


## True while the round's last results are being worked out.
func is_closing_round() -> bool:
	return _closing


## How much of the round is simulated so far (0..1).
func round_progress() -> float:
	if is_guest():
		return _host_progress
	return _simulator.progress()


## Let the background simulation run. Call from menus only: it slows down a played match.
func resume_background() -> void:
	_playing = null   # back in the menus, so a match that was left early does not count
	_leave_meeting()
	if _simulator != null:
		_simulator.resume()


# ── Taking turns ───────────────────────────────────────────────────────────────

func is_shared() -> bool:
	return Managers.is_shared(active_career)


## The manager in the seat has finished with this week, or is ready for the next season. The
## next one takes the seat, or time moves on if that was the last.
func finish_turn() -> void:
	decide(ManagerDecision.make(DecisionRules.READY, active_career.managed_club, [1]))


## Go back to a week that isn't over yet, while others are still busy with theirs.
func reopen_turn() -> void:
	decide(ManagerDecision.make(DecisionRules.READY, active_career.managed_club, [0]))


func _after_turn() -> void:
	if (_meetings != null and _meetings.is_any_on()) \
			or (active_career.is_championship_only and LeagueRules.is_season_over(active_career)):
		save_career()   # the week waits for the match, or there is none to come
	elif not Managers.everyone_is_ready(active_career):
		_pass_turn()
	elif LeagueRules.is_season_over(active_career):
		start_next_season()
	else:
		simulate_round()


## Seat the next manager at this computer who hasn't finished. If they all have, the last one waits
## for the others.
func _pass_turn() -> void:
	var managers := active_career.managers
	for i in range(1, managers.size() + 1):
		var seat := (active_career.seat + i) % managers.size()
		if not managers[seat].is_ready and is_here(managers[seat]):
			active_career.seat = seat
			break
	save_career()
	turn_changed.emit()


## Put another person in charge of a club the computer runs. Returns false if they can't have it.
func add_manager(manager_name: String, club_id: int) -> bool:
	if _closing or is_guest() or Managers.join(active_career, manager_name,
			DecisionRules.club_by_id(active_career, club_id)) == -1:
		return false
	if active_career.managers[0].manager_name == "":
		Managers.rename(active_career, 0, "Manager 1")   # there is somebody to tell them from now
	_changed_managers()
	return true


## Another person joins a Player Career with a new player. Returns false if there is no room.
func add_player(club_id: int, form: PlayerForm) -> bool:
	var club := DecisionRules.club_by_id(active_career, club_id)
	if _closing or is_guest() or club == null \
			or PlayerCareerFactory.join(active_career, club, form.make(), form.province) == -1:
		return false
	_changed_managers()
	return true


## A manager goes, and the computer takes over their club.
func remove_manager(seat: int) -> void:
	var now := active_career.seat
	if _closing or is_guest() or managers_here() == [active_career.managers[seat]] \
			or not Managers.leave(active_career, seat):
		return
	if not is_shared():
		Managers.new_week(active_career)
	_changed_managers()
	if active_career.is_championship_only and not is_shared() and managed_fixture() != null \
			and managed_fixture().played:
		simulate_round()   # it was only waiting for them
	if is_shared() and Managers.everyone_is_ready(active_career):
		_after_turn()
	elif is_shared() and seat == now:
		_pass_turn_if_ready()
		turn_changed.emit()


func rename_manager(seat: int, to: String) -> void:
	if is_guest():
		return
	Managers.rename(active_career, seat, to)
	_changed_managers()


func _changed_managers() -> void:
	if _session != null:
		_session.send_career(active_career, false)
		_open_lobbies()
	if not is_here(active_career.managers[active_career.seat]):
		_pass_turn()   # the one whose turn it was has gone, and this is a guest's place
	save_career()
	team_changed.emit()


func _pass_turn_if_ready() -> void:
	if active_career.managers[active_career.seat].is_ready:
		_pass_turn()


## Stop the background simulation, and save any team changes. Call when leaving the menus.
func pause_background() -> void:
	if _simulator != null:
		_simulator.pause()
	if _unsaved:
		save_career()


# ── Decisions ──────────────────────────────────────────────────────────────────

## Carry out something the manager decided (see DecisionRules). Every change a manager makes
## comes through here. Returns false if it isn't allowed. A guest's is only sent to the host.
func decide(decision: ManagerDecision) -> bool:
	if _closing:
		return false
	if is_guest():
		_session.send_decision(decision)
		return true
	return _carry_out(active_career.seat, decision)


## Carry out the decision of the manager in a seat, tell the other computers, and move on if it was
## the last thing the week was waiting for.
func _carry_out(seat: int, decision: ManagerDecision) -> bool:
	decision.season = active_career.season
	decision.week = active_career.current_round
	if not _apply(seat, decision):
		return false
	if _session != null:
		_session.tell_decision(seat, decision)
	if decision.kind == DecisionRules.READY and active_career.managers[seat].is_ready:
		if seat == active_career.seat or Managers.everyone_is_ready(active_career):
			_after_turn()
		else:
			save_career()
	return true


func _apply(seat: int, decision: ManagerDecision) -> bool:
	var manager := active_career.managers[seat]
	var club := manager.club
	var is_answer := decision.kind == DecisionRules.ANSWER   # which may be to take another job
	is_answer = is_answer and _simulator != null and _playing == null
	if is_answer:
		_simulator.pause()   # a new club's players may be in a match it is working on
	var turn := active_career.seat   # a guest's decision doesn't make it their turn here
	active_career.seat = seat
	var is_done := DecisionRules.apply(active_career, decision)
	active_career.seat = turn
	if manager.club != club and not is_guest():
		_prepare_round()
	if is_answer:
		resume_background()
	if not is_done:
		return false
	if decision.kind != DecisionRules.READY:
		active_career.decisions.append(decision)
	_unsaved = true
	if seat == active_career.seat:
		team_changed.emit()
	else:
		others_changed.emit()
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


## Call a club player up to the managed county's panel, or let one go back to their club.
func call_up(player_id: int) -> void:
	_deal(DecisionRules.CALL_UP, [player_id])


func drop_player(player_id: int) -> void:
	_deal(DecisionRules.DROP_PLAYER, [player_id])


func _deal(kind: String, numbers: Array[int]) -> void:
	decide(ManagerDecision.make(kind, active_career.managed_club, numbers))


## Something the person decided in a Player Career: one of the kinds in PlayerDecisions.
func decide_as_player(kind: String, numbers: Array[int] = []) -> void:
	decide(ManagerDecision.make(kind, active_career.managed_club, numbers))


## Say who the manager is, or change it.
func set_profile(form: ManagerForm) -> void:
	decide(ManagerDecision.make(DecisionRules.SET_PROFILE, active_career.managed_club, form.numbers(),
			form.words()))


## Spend a point on one of Bainisteoir.SKILLS.
func learn_skill(skill: int) -> void:
	decide(ManagerDecision.make(DecisionRules.LEARN, active_career.managed_club, [skill]))


## Answer the question a reporter is asking.
func answer_press(choice: int) -> void:
	decide(ManagerDecision.make(DecisionRules.PRESS_ANSWER, active_career.managed_club, [choice]))


## Send the assistant to the interview.
func skip_press() -> void:
	decide(ManagerDecision.make(DecisionRules.SKIP_PRESS, active_career.managed_club))


## Have a word with a player: a ManManagement.Talk.
func talk_to_player(player_id: int, talk: int) -> void:
	decide(ManagerDecision.make(DecisionRules.TALK, active_career.managed_club, [player_id, talk]))


## Talk to the team before the match: a place in ManManagement.TEAM_TALKS.
func talk_to_team(talk: int) -> void:
	decide(ManagerDecision.make(DecisionRules.TEAM_TALK, active_career.managed_club, [talk]))


## Have a player work on one thing by themselves, or 0 to train with everyone else.
func set_own_training(player_id: int, attribute: int) -> void:
	decide(ManagerDecision.make(DecisionRules.OWN_TRAINING, active_career.managed_club, [player_id, attribute]))


## Make a player captain.
func set_captain(player_id: int) -> void:
	decide(ManagerDecision.make(DecisionRules.SET_CAPTAIN, active_career.managed_club, [player_id]))


## Have a young player learn from an older one, or from nobody with 0.
func set_teacher(pupil_id: int, teacher_id: int) -> void:
	decide(ManagerDecision.make(DecisionRules.SET_TEACHER, active_career.managed_club, [pupil_id, teacher_id]))


## Change the level of a job in the backroom team.
func hire(job: int, level: int) -> void:
	decide(ManagerDecision.make(DecisionRules.HIRE, active_career.managed_club, [job, level]))


## Hand a Delegation.Task to the assistant, or take it back.
func leave_to_assistant(task: int, on: bool) -> void:
	decide(ManagerDecision.make(DecisionRules.LEAVE_TO_ASSISTANT, active_career.managed_club, [task, int(on)]))


## Start building something, a Facilities.Work.
func build(work: int) -> void:
	decide(ManagerDecision.make(DecisionRules.BUILD, active_career.managed_club, [work]))


## Ask for a BoardFavours.Favour.
func ask_board(favour: int) -> void:
	decide(ManagerDecision.make(DecisionRules.ASK_BOARD, active_career.managed_club, [favour]))


## Not a decision, as it changes nothing about the game.
func mark_read(message_id: int) -> void:
	var m := Inbox.by_id(active_career, message_id)
	if m != null and not m.is_read:
		m.is_read = true
		_unsaved = true
		if is_guest():
			_session.send_read(message_id)


## Move on from a finished season to the next.
func start_next_season() -> void:
	if not LeagueRules.is_season_over(active_career) \
			or (active_career.is_player_career() and PlayerLife.is_everyone_over(active_career)):
		return
	CareerFactory.start_next_season(active_career)
	_prepare_round()
	_first_turn()
	_start_week()


# ── Internals ──────────────────────────────────────────────────────────────────

func _set_career(career: Career) -> void:
	stop_sharing()
	pause_background()
	active_career = career
	_playing = null
	_prepare_round()


## Get ready for the round to be simulated. Only the managed match goes to the simulator, as
## WeekRules gives every other match an instant result.
func _prepare_round() -> void:
	_closing = false
	_simulator = RoundSimulator.new()
	if is_shared():
		if Managers.everyone_is_ready(active_career):   # saved before the round closed
			_after_turn()
		return
	var managed := managed_fixture()
	if managed != null and managed.played:   # saved after full time, before the round closed
		_close_round()


func _close_round() -> void:
	_closing = true
	if _session != null:
		_session.tell_closing()
	if _playing == null:
		_simulator.resume()
	round_closing.emit()


func _start_week() -> void:
	resume_background()
	save_career()
	if _session != null:
		_session.send_career(active_career, true)
		_open_lobbies()
	round_completed.emit()


## Seat the first manager at this computer who has something to do in a new week, or leave it as it is.
func _first_turn() -> void:
	var here := managers_here().filter(func(m: ManagerData) -> bool: return not m.is_ready)
	if here.is_empty() and not is_here(active_career.managers[active_career.seat]):
		here = managers_here()
	if not here.is_empty():
		active_career.seat = active_career.managers.find(here[0])


func _on_match_finished(result: Dictionary) -> void:
	if _playing == null:
		return   # Quick Play
	if is_guest():
		_session.send_result(_playing.home.id, _playing.away.id, result)
		return
	var played_by := active_career.managers[active_career.seat]
	for m in _meetings_on(_playing):
		played_by = m.by
		_meetings.end(m)
	_file_result(_playing, result, played_by)
	if is_shared():
		_after_turn()
		return
	save_career()
	_close_round()


## Put down a match that was played. It is the last thing in its managers' week, or in a Player
## Career in the week of whoever started it.
func _file_result(f: FixtureData, result: Dictionary, played_by: ManagerData) -> void:
	if is_sharing():
		_session.tell_result(active_career.managers.find(played_by), f.home.id, f.away.id, result)
	f.result = result
	f.played = true
	WeekRules.file_report(active_career, f)
	if active_career.is_player_career():
		played_by.is_ready = is_shared()
	elif is_shared():
		for club: ClubData in [f.home, f.away]:
			if Managers.is_run_by_a_person(active_career, club):
				Managers.of(active_career, club).is_ready = true


func _complete_round() -> void:
	_simulator.apply()
	_closing = false
	var career := active_career
	# With nobody in it, a championship goes straight to the next match any of them have.
	var is_skipping := career.is_championship_only and not QuickChampionship.has_match(career)
	WeekRules.finish_week(career)
	while is_skipping and not QuickChampionship.has_match(career) and not LeagueRules.is_season_over(career):
		WeekRules.finish_week(career)
	_first_turn()
	_prepare_round()
	_start_week()


# ── Other computers ────────────────────────────────────────────────────────────

func is_guest() -> bool:
	return _session != null and not _session.is_host


## Whether other computers can join, or have.
func is_sharing() -> bool:
	return _session != null and _session.is_host


## Whether a manager is played at this computer.
func is_here(manager: ManagerData) -> bool:
	if is_guest():
		return manager == active_career.managers[active_career.seat]
	return _session == null or not _session.is_away(manager)


func managers_here() -> Array[ManagerData]:
	return active_career.managers.filter(is_here)


## Whether managers take turns here, so that each has to be asked for.
func takes_turns() -> bool:
	return managers_here().filter(func(m: ManagerData) -> bool:
		return m.life == null or not m.life.has_retired).size() > 1 and not active_career.managers[active_career.seat].is_ready


## How many managers are at other computers now.
func guest_count() -> int:
	return _session.guest_count() if is_sharing() else 0


## What a guest needs to type, besides the address.
func sharing_code() -> String:
	return _session.code if is_sharing() else ""


## Let others join from their own computers. Returns false if the network won't have it.
func start_sharing(port: int = CareerLink.PORT) -> bool:
	if _session != null or active_career == null:
		return false
	var session := CareerSession.new()
	if session.host(port) != OK:
		session.close()
		return false
	_session = session
	_session.guests_changed.connect(_on_guests_changed)
	_session.seat_wanted.connect(_on_seat_wanted)
	_session.club_wanted.connect(_on_club_wanted)
	_session.player_wanted.connect(_on_player_wanted)
	_session.decision_sent.connect(_on_decision_sent)
	_session.result_sent.connect(_on_result_sent)
	_session.message_read.connect(_on_message_read)
	_session.career_wanted.connect(func(peer: int) -> void:
		_session.send_career(active_career, false, peer))
	_session.guest_left.connect(_on_guest_left)
	_session.meeting_said.connect(_on_meeting_said)
	_session.match_left.connect(_on_match_left)
	_session.match_quit.connect(_ask_back)
	_meetings = Meetings.new()
	_meetings.asked.connect(_on_asked)
	_meetings.called_off.connect(_on_called_off)
	_meetings.agreed.connect(_start_meeting)
	others_changed.emit()
	return true


## Cut the others off, or for a guest, leave.
func stop_sharing() -> void:
	if _session == null:
		return
	var was_guest := is_guest()
	_session.close()
	_session = null
	_meetings = null
	_invite(null)
	if was_guest:
		active_career = null
		_closing = false
		_unsaved = false
	else:
		others_changed.emit()


## Join a career at another computer. lobby_opened or joining_failed says how it went.
func join_career(address: String, code: String) -> void:
	pause_background()
	stop_sharing()
	_session = CareerSession.new()
	_session.lobby_opened.connect(lobby_opened.emit)
	_session.refused.connect(joining_failed.emit)
	_session.career_arrived.connect(_on_career_arrived)
	_session.decided.connect(_on_decided)
	_session.match_played.connect(_on_match_played)
	_session.round_closing.connect(_on_host_closing)
	_session.progress_made.connect(func(progress: float) -> void: _host_progress = progress)
	_session.asked_to_meet.connect(func(by: String, how: String) -> void:
		_invite(MatchInvite.question(active_career.managers[active_career.seat], by, how)))
	_session.meeting_off.connect(func(why: String) -> void:
		_tell_off(active_career.managers[active_career.seat], why))
	_session.match_still_on.connect(func() -> void:
		_invite(MatchInvite.still_on(active_career.managers[active_career.seat])))
	_session.match_started.connect(_on_match_started)
	_session.ended.connect(_on_session_ended)
	if _session.join(address, code) != OK:
		_on_session_ended("That address doesn't look right.")


## Take over a manager from the lobby, by their place in it.
func take_seat(seat: int) -> void:
	_session.take_seat(seat)


func take_club(club_id: int, manager_name: String) -> void:
	_session.take_club(club_id, manager_name)


## Join a Player Career from the lobby with a new player.
func take_player(club_id: int, form: PlayerForm) -> void:
	_session.take_player(club_id, form)


## Why a shared career ended, once.
func parting_words() -> String:
	var words := _parting_words
	_parting_words = ""
	return words


# ── Live matches with somebody at another computer ─────────────────────────────

## Ask everybody else in the managed match to play it live, with this person playing or watching.
## Returns false if they are all at this computer.
func _propose(how: String) -> bool:
	var fixture := managed_fixture()
	if _session == null or fixture == null or not can_kick_off() \
			or (how != Meetings.TOGETHER and _others_in(fixture, active_career.seat).all(is_here)):
		return false
	_invite(MatchInvite.waiting(active_career.managers[active_career.seat], how))
	if is_guest():
		_session.say_to_meet(how)
	else:
		_on_meeting_said(active_career.managers[active_career.seat], how)
	return true


## Say how the person who was asked will take part: one of the things in Meetings. NO also
## takes back a proposal. When several here were asked at once, `slots` has a seat for each who plays.
func answer_invite(how: String, slots: Array[MatchPlayerSlot] = []) -> void:
	if invite == null:
		return   # it was called off as they pressed
	var whom := invite.whom
	var and_whom := invite.and_whom
	var was_open := invite.kind != MatchInvite.Kind.OFF
	if invite.kind == MatchInvite.Kind.ASKED:
		_seats_here = slots
	_invite(null)
	if not was_open:
		return
	if is_guest():
		_session.say_to_meet(how)
	elif _meetings != null:
		for person: ManagerData in [whom] + and_whom:
			_meetings.answer(person, how if and_whom.is_empty() or how != Meetings.PLAY else _how_here(person))


## Whether somebody at this computer has a seat, when several share it.
func _how_here(person: ManagerData) -> String:
	return Meetings.PLAY if _seat_here(person) != null else Meetings.NO


func _seat_here(person: ManagerData) -> MatchPlayerSlot:
	for slot in _seats_here:
		if person.player != null and slot.player_id == person.player.id:
			return slot
	return null


## A match at another computer is over before its time, and why.
func match_ended_early(why: String) -> void:
	_tell_off(active_career.managers[active_career.seat], why)


func _invite(to: MatchInvite) -> void:
	if invite != to:
		invite = to
		invite_changed.emit()


## The other people in a match, whichever computer they are at.
func _others_in(fixture: FixtureData, seat: int) -> Array[ManagerData]:
	var out: Array[ManagerData] = []
	if active_career.is_player_career():
		for other in Managers.playing_in(active_career, fixture):
			if other != seat:
				out.append(active_career.managers[other])
		return out
	for person in active_career.managers:
		if person != active_career.managers[seat] and not person.is_sacked \
				and person.club in [fixture.home, fixture.away]:
			out.append(person)
	return out


func _meetings_on(fixture: FixtureData) -> Array[Meetings.Meeting]:
	var out: Array[Meetings.Meeting] = []
	if _meetings != null:
		for person in active_career.managers:
			var m := _meetings.of(person)
			if m != null and m.is_on and m.fixture == fixture and m not in out:
				out.append(m)
	return out


func _on_match_started(config: MatchConfig, line: MatchLine) -> void:
	_invite(null)
	_line = line
	if line.is_host():
		_playing = managed_fixture()
	GameManager.start_shared_match(config, line)


# Arranging them, as the host.

func _on_meeting_said(person: ManagerData, how: String) -> void:
	if _meetings.of(person) != null:
		if _meetings.of(person).is_on and how != Meetings.NO:
			if not _session.bring_back(person):
				_on_called_off(person, Meetings.WAIT_FOR_THEM)
		else:
			_meetings.answer(person, how)
		return
	if how == Meetings.NO:
		return
	var fixture := _fixture_of(person)
	var others := _others_in(fixture, active_career.managers.find(person)) if fixture != null else []
	var guests := _free_to_join(fixture, person) if fixture != null else ([] as Array[ManagerData])
	if how == Meetings.TOGETHER and others.is_empty() and guests.is_empty() and active_career.is_championship_only:
		_on_called_off(person, "Nobody is free to join in.")
	elif fixture == null or fixture.played or _closing or (others.is_empty() and how != Meetings.TOGETHER) \
			or active_career.is_gathering or (how == Meetings.TOGETHER and not active_career.is_championship_only) \
			or not (active_career.is_championship_only
				or others.all(func(m: ManagerData) -> bool: return m.is_ready)):
		_on_called_off(person, "That match can't be played live now.")
	elif _meetings.about(fixture) != null:
		_on_called_off(person, Meetings.WAIT_FOR_THEM)
	elif _playing != null and others.any(is_here):
		_on_called_off(person, "%s is in another match. Try again when it is over." % Managers.called(others[0]))
	else:
		var known: Dictionary[ManagerData, String] = {}
		if is_here(person):   # those who share this computer have said already
			for other: ManagerData in others.filter(is_here):
				known[other] = _how_here(other)
			if not _seats_here.is_empty() and _seat_here(person) == null:
				how = Meetings.WATCH
		_meetings.propose(person, how, fixture, others, active_career.is_player_career(), known, guests)


func _on_asked(whom: ManagerData, by: ManagerData, how: String) -> void:
	if not is_here(whom):
		_session.ask_to_meet(whom, Managers.called(by), how)
	elif invite != null and invite.kind == MatchInvite.Kind.ASKED:
		if _meetings.of(invite.whom) == _meetings.of(whom):
			invite.and_whom.append(whom)
			invite_changed.emit()
		else:
			_meetings.answer(whom, Meetings.NO)   # this computer can only be in one match
	else:
		_invite(MatchInvite.question(whom, Managers.called(by), how))


func _on_called_off(whom: ManagerData, why: String) -> void:
	if is_here(whom):
		_tell_off(whom, why)
	else:
		_session.tell_off(whom, why)


func _tell_off(whom: ManagerData, why: String) -> void:
	var news := MatchInvite.off(whom, why)
	if active_career.is_championship_only:
		var own := LeagueRules.club_fixture(active_career, whom.club, active_career.current_round)
		news.is_needed = own != null and not own.played
	_invite(news)


## Everybody has agreed. The match runs at this computer if anybody in it is here, or else at that of
## whoever proposed it.
func _start_meeting(m: Meetings.Meeting) -> void:
	var peers: Array[int] = []
	var names: Array[String] = []
	var people: Array[ManagerData] = m.hows.keys().filter(is_here)
	people.append_array(m.hows.keys().filter(func(p: ManagerData) -> bool: return not is_here(p)))
	for person in people:
		var at := peers.find(_session.peer_of(person))
		if at == -1:
			peers.append(_session.peer_of(person))
			names.append(Managers.called(person))
		else:
			names[at] += " and " + Managers.called(person)
	var config := MatchConfig.new()
	config.mode = MatchConfig.Mode.MULTI
	config.home_club = m.fixture.home
	config.away_club = m.fixture.away
	config.match_seed = m.fixture.match_seed
	config.ending = ChampionshipRules.ending_of(m.fixture)
	config.occasion = Occasions.for_fixture(active_career, m.fixture)
	if not active_career.is_player_career():
		config.managed_team = 0
		config.manager_peers = [-1, -1]
	for person in people:
		var number := peers.find(_session.peer_of(person))
		var is_guest_of := person in m.guests   # who has no say in the team they play for
		var team := int(_team_of(m.by if is_guest_of else person) == m.fixture.away)
		if not is_guest_of and not active_career.is_player_career():
			config.manager_peers[team] = number
		# Anybody there is no seat for watches.
		if m.hows[person] == Meetings.PLAY and config.slots.size() < MatchConfig.MAX_SEATS:
			var seat := _seat_here(person) if is_here(person) else null
			if seat == null:
				seat = MatchPlayerSlot.new()
				seat.is_keyboard = true
				seat.any_device = true
			seat.peer = number
			seat.person = Managers.called(person)
			seat.team = team
			if person.player != null:
				seat.player_id = person.player.id
				MatchTargets.fill_in(active_career, seat)
			config.slots.append(seat)
	_invite(null)
	var line := _session.start_match(config, peers, names)
	if line != null:
		pause_background()
		_playing = m.fixture
		_line = line
		GameManager.start_shared_match(config, line)
	_session.tell_start(config, peers, names)


## Back in the menus after a live match, at any computer that was in it.
func _leave_meeting() -> void:
	if _line == null:
		return
	if is_guest():
		_session.leave_match()
	elif _session != null:
		_session.close_match(_line)
	_line = null
	for person in active_career.managers:
		var m := _meetings.of(person) if _meetings != null else null
		if m != null and m.is_on and m.hows.keys().any(is_here):
			_meetings.end(m)
			_after_meeting()
			return


## A guest who ran a match has left it.
func _on_match_left(runner: ManagerData) -> void:
	var m := _meetings.of(runner) if runner != null else null
	if m != null:
		_meetings.end(m)
		_after_meeting()


## A match ended without a result. The week may have been waiting only for it.
func _after_meeting() -> void:
	if not _closing and Managers.everyone_is_ready(active_career):
		_after_turn()


# As the host.

func _open_lobbies() -> void:
	for peer in _session.choosing():
		_session.open_lobby(peer, SessionLobby.of(active_career, _is_taken))


## The last manager at this computer can't be taken from it: the host has to be somebody.
func _is_taken(manager: ManagerData) -> bool:
	return _session.is_away(manager) or managers_here() == [manager] \
			or (manager.life != null and manager.life.has_retired)


func _on_guests_changed() -> void:
	_open_lobbies()
	others_changed.emit()


func _on_seat_wanted(peer: int, seat: int) -> void:
	if _closing:
		_session.refuse(peer, "The week is being played. Try again in a moment.")
	elif seat >= active_career.managers.size() or _is_taken(active_career.managers[seat]):
		_session.refuse(peer, "Somebody is already playing them.")
		_open_lobbies()
	else:
		_seat_guest(peer, seat)


func _on_club_wanted(peer: int, club_id: int, manager_name: String) -> void:
	if active_career.is_player_career():
		return   # they have to bring a player
	if _closing:
		_session.refuse(peer, "The week is being played. Try again in a moment.")
	elif add_manager(manager_name, club_id):
		_seat_guest(peer, active_career.managers.size() - 1)
	else:
		_session.refuse(peer, Managers.problem(active_career,
				DecisionRules.club_by_id(active_career, club_id)))


func _on_player_wanted(peer: int, club_id: int, form: PlayerForm) -> void:
	var club := DecisionRules.club_by_id(active_career, club_id)
	if club == null:
		return
	if _closing:
		_session.refuse(peer, "The week is being played. Try again in a moment.")
	elif add_player(club_id, form):
		_seat_guest(peer, active_career.managers.size() - 1)
	else:
		_session.refuse(peer, PlayerCareerFactory.problem(active_career, club))


func _seat_guest(peer: int, seat: int) -> void:
	_session.give_seat(peer, active_career.managers[seat])
	_session.send_career(active_career, false, peer)
	_ask_back(active_career.managers[seat])
	if seat == active_career.seat:   # it was their turn here
		_pass_turn()


## If somebody was in a match that goes on without them, say that they can go back to it.
func _ask_back(person: ManagerData) -> void:
	var m := _meetings.of(person)
	if m != null and m.is_on and _session.can_return(person):   # once it has a result it is off
		_session.tell_still_on(person)


func _on_decision_sent(manager: ManagerData, decision: ManagerDecision) -> void:
	if not _closing:
		decision.club_id = manager.club.id
		_carry_out(active_career.managers.find(manager), decision)


func _on_result_sent(manager: ManagerData, home_id: int, away_id: int, result: Dictionary) -> void:
	var f := _fixture_of(manager)
	if _closing or f == null or f.played or f.home.id != home_id or f.away.id != away_id:
		return
	var m := _meetings.about(f)
	if m != null and m.is_on and m.by == manager:
		_meetings.end(m)
	elif m != null or _is_between_managers(f):
		return
	_file_result(f, result, manager)
	if Managers.everyone_is_ready(active_career):
		_after_turn()
	else:
		save_career()
		others_changed.emit()


func _on_message_read(manager: ManagerData, message_id: int) -> void:
	for m in manager.inbox:
		if m.id == message_id:
			m.is_read = true


## Their manager is played at this computer until they are back.
func _on_guest_left(manager: ManagerData) -> void:
	_meetings.lose(manager)
	if not _closing and active_career.managers[active_career.seat].is_ready and not manager.is_ready \
			and _playing == null:
		_pass_turn()


# As a guest.

func _on_career_arrived(text: String, seat: int, is_new_week: bool) -> void:
	var career := CareerStore.from_text(text)
	if career == null or seat < 0 or seat >= career.managers.size():
		_on_session_ended("The host's career could not be read.")
		return
	var is_first := not _session.is_playing
	_session.is_playing = true
	career.seat = seat
	active_career = career
	_simulator = null
	_closing = false
	if is_new_week and invite != null and invite.kind == MatchInvite.Kind.STILL_ON:
		_invite(null)
	if is_first:
		save_path = ""
		_playing = null
	elif _playing != null:
		_playing = managed_fixture()
	if is_first:
		joined.emit()
	elif is_new_week:
		round_completed.emit()
	else:
		team_changed.emit()


func _on_decided(seat: int, decision: ManagerDecision) -> void:
	if seat < 0 or seat >= active_career.managers.size():
		return
	decision.club_id = active_career.managers[seat].club.id
	if not _apply(seat, decision):
		_session.ask_for_career()   # this copy has drifted from the host's


func _on_match_played(seat: int, home_id: int, away_id: int, result: Dictionary) -> void:
	if seat < 0 or seat >= active_career.managers.size():
		return
	for f in active_career.fixtures:
		if f.round_number == active_career.current_round and f.home.id == home_id and f.away.id == away_id:
			_file_result(f, result, active_career.managers[seat])
			others_changed.emit()
			return


func _on_host_closing() -> void:
	_closing = true
	_host_progress = 0.0
	round_closing.emit()


## The connection is gone. Someone who was playing goes back to where they can join again.
func _on_session_ended(why: String) -> void:
	var was_playing := _session.is_playing
	stop_sharing()
	_playing = null
	if was_playing:
		_parting_words = why
		get_tree().paused = false
		if GameManager.career_mode == GameManager.CareerMode.PLAYER:
			GameManager.start_player_career()
		elif GameManager.career_mode == GameManager.CareerMode.CHAMPIONSHIP:
			GameManager.open_championship_start()
		else:
			GameManager.start_manager_career()
	else:
		joining_failed.emit(why)
