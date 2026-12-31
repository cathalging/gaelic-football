extends Node
## GameManager — top-level application state machine and scene router.
##
## Owns the high-level game state (which mode we are in) and is the single
## entry point for switching between menus, careers, and matches. Keep this
## thin: it routes and holds global state, but delegates all domain logic to
## CareerManager (career data) and MatchEngine (match results).
##
## Registered as an autoload singleton, so reachable anywhere as `GameManager`.

signal state_changed(new_state: State)

enum State {
	BOOT,
	MAIN_MENU,
	MANAGER_CAREER,
	PLAYER_CAREER,
	MATCH,
	MATCH_SETUP,
	SETTINGS,
	TUTORIAL,
	TRAINING,
	CHAMPIONSHIP,
	FINISHES,
}

## Which career the user chose on the main menu. CareerManager uses this to
## decide which slice of the save the UI exposes; the underlying data is shared.
enum CareerMode {
	NONE,
	MANAGER,
	PLAYER,
	CHAMPIONSHIP,   ## the championship on its own, which CareerManager keeps like a career
}

const SCENE_MAIN_MENU   := "res://ui/main_menu/main_menu.tscn"
const SCENE_SETTINGS    := "res://ui/settings/settings.tscn"
const SCENE_TUTORIAL    := "res://ui/tutorial/tutorial.tscn"
const SCENE_TRAINING    := "res://scenes/training/training_ground.tscn"
const SCENE_FIRST_MATCH := "res://scenes/training/first_match.tscn"
const SCENE_FINISHES    := "res://ui/finishes/finishes_menu.tscn"
const SCENE_FINISH      := "res://scenes/finishes/classic_finish.tscn"
const SCENE_MATCH       := "res://scenes/match/MatchScene.tscn"
const SCENE_GUEST_MATCH := "res://scenes/match/guest_match.tscn"
const SCENE_LIVE_SETUP  := "res://ui/live_setup/live_setup.tscn"
const SCENE_MATCH_SETUP := "res://ui/match_setup/match_setup.tscn"
const SCENE_CAREER_START := "res://ui/career_start/career_start.tscn"
const SCENE_CAREER_HUB   := "res://ui/career_hub/career_hub.tscn"
const SCENE_PLAYER_START := "res://ui/player_start/player_start.tscn"
const SCENE_PLAYER_HUB   := "res://ui/player_hub/player_hub.tscn"
const SCENE_CHAMPIONSHIP_START := "res://ui/championship_start/championship_start.tscn"
const SCENE_CHAMPIONSHIP := "res://ui/championship/championship.tscn"

var current_state: State = State.BOOT
var career_mode: CareerMode = CareerMode.NONE

## The setup for the match about to be played (single/multiplayer + the seat of
## every human). Built by the match-setup lobby and read by the match scene on
## load. Defaults to a plain single-player game so the match scene is runnable
## even if opened directly (isolated testing).
var match_config: MatchConfig = MatchConfig.single_player()


## The other computers in the match being played, or null when it is only here. See MatchLine.
var match_line: MatchLine = null

## The friends at other computers for matches outside a career, or null.
var live_session: LiveSession = null

## Why a match between computers came to an end, for the next screen to show once.
var parting_words := ""

## The match the lobby is for, or null for a Quick Play one with sides made up at kick-off.
var lobby_match: MatchConfig = null

## The classic finish played last, for the list to open on.
var last_finish: StringName = &""

## The player being created is to join the open Player Career, not to start one.
var is_joining_career := false

## The player's settings on this computer, loaded at start-up. See GameSettings.
var settings: GameSettings = GameSettings.load_saved()


func _ready() -> void:
	settings.apply_volumes()
	if settings.fullscreen or settings.window_size != GameSettings.DEFAULT_WINDOW:
		settings.apply_display(get_window())   # the default comes from the project settings
	# Autoloads initialise before the main scene. The main scene IS the menu,
	# so we just record state here; routing happens via the methods below.
	current_state = State.MAIN_MENU


func start_manager_career() -> void:
	career_mode = CareerMode.MANAGER
	_set_state(State.MANAGER_CAREER)
	change_scene(SCENE_CAREER_START)


## A player has gone into management: on to the home screen of the Manager Career it has become.
func open_manager_hub() -> void:
	career_mode = CareerMode.MANAGER
	open_career_hub()


## The home screen of the career, whichever mode it is. CareerManager must have an active career.
func open_career_hub() -> void:
	if career_mode == CareerMode.CHAMPIONSHIP:
		_set_state(State.CHAMPIONSHIP)
		change_scene(SCENE_CHAMPIONSHIP)
		return
	var is_player := career_mode == CareerMode.PLAYER
	_set_state(State.PLAYER_CAREER if is_player else State.MANAGER_CAREER)
	change_scene(SCENE_PLAYER_HUB if is_player else SCENE_CAREER_HUB)


## Pick a county and play the All-Ireland championship with it, outside the careers.
func open_championship_start() -> void:
	career_mode = CareerMode.CHAMPIONSHIP
	_set_state(State.CHAMPIONSHIP)
	change_scene(SCENE_CHAMPIONSHIP_START)


## Leave the match scene for wherever it was started from.
func leave_match() -> void:
	match_line = null
	if live_session != null:
		open_live_setup()
	elif career_mode != CareerMode.NONE:
		open_career_hub()
	elif match_config.finish != &"":
		open_finishes()
	else:
		return_to_main_menu()


func start_player_career() -> void:
	career_mode = CareerMode.PLAYER
	is_joining_career = false
	_set_state(State.PLAYER_CAREER)
	change_scene(SCENE_PLAYER_START)


## Create a player to join the Player Career that is open.
func open_player_join() -> void:
	is_joining_career = true
	change_scene(SCENE_PLAYER_START)


## Quick Play now routes through the match-setup lobby (single/multiplayer +
## seat assignment) rather than dropping straight into the match. Development
## shortcut only — no career context.
func start_quick_play() -> void:
	career_mode = CareerMode.NONE
	open_match_setup()


## Open the pre-match setup lobby (choose single/multiplayer and seat the human
## players). The lobby builds a MatchConfig and calls start_match() to launch.
func open_match_setup() -> void:
	lobby_match = null
	_set_state(State.MATCH_SETUP)
	change_scene(SCENE_MATCH_SETUP)


## Open the lobby for a match with friends at other computers.
func open_live_setup() -> void:
	career_mode = CareerMode.NONE
	_set_state(State.MATCH_SETUP)
	change_scene(SCENE_LIVE_SETUP)


## Host matches for friends, or be ready to join one. The old session, if any, is over.
func new_live_session() -> LiveSession:
	close_live_session()
	live_session = LiveSession.new()
	live_session.match_started.connect(join_live_match)
	live_session.ended.connect(func(_why: String) -> void: close_live_session())
	add_child(live_session)
	return live_session


func close_live_session() -> void:
	match_line = null
	if live_session != null:
		live_session.close()
		live_session = null


## Open the lobby for a match between two managers in a career. Everything but who plays is
## already in `config`.
func open_match_lobby(config: MatchConfig) -> void:
	lobby_match = config
	_set_state(State.MATCH_SETUP)
	change_scene(SCENE_MATCH_SETUP)


## Launch the match with the given setup. The match scene reads match_config on
## load and spawns one PlayerInput per seat. Called by the setup lobby. The difficulty comes
## from the settings here, so nothing that starts a match has to think of it.
func start_match(config: MatchConfig) -> void:
	match_line = null
	_open_match(config)


## Start a match with everybody in live_session, which is run here.
func start_live_match() -> void:
	var config := live_session.make_match()
	match_line = live_session.line
	_open_match(config)
	live_session.tell_start(config)


## Start or show a match in a shared career, whichever this computer has to do.
func start_shared_match(config: MatchConfig, line: MatchLine) -> void:
	get_tree().paused = false
	if not line.is_host():
		join_live_match(config, line)
		return
	match_line = line
	_open_match(config)


## Show a match that runs at another computer.
func join_live_match(config: MatchConfig, line: MatchLine) -> void:
	get_tree().paused = false
	match_line = line
	match_config = config
	_set_state(State.MATCH)
	change_scene(SCENE_GUEST_MATCH)


## A match at another computer is over before its time, and why.
func end_live_match(why: String) -> void:
	if career_mode == CareerMode.NONE:
		parting_words = why
		match_line = null
		open_live_setup()
	else:
		CareerManager.match_ended_early(why)
		leave_match()


## Leave a match at another computer while it goes on.
func quit_live_match() -> void:
	close_live_session()
	leave_match()


func _open_match(config: MatchConfig) -> void:
	match_config = config if config != null else MatchConfig.single_player()
	# Difficulty is for people on the pitch. A watched match plays like a simulated one.
	match_config.difficulty = Difficulty.Level.NORMAL if match_config.is_watched() \
			else settings.difficulty
	if match_config.home_club == null and match_config.away_club == null:
		_pick_exhibition_sides()
		for team in 2:   # a person's own team plays the usual way, for them to use as they like
			if match_config.is_run_by_computer(team):
				ClubStyles.give([match_config.home_club, match_config.away_club][team])
		if match_config.occasion == null:
			match_config.occasion = Occasions.exhibition(match_config.home_club, randi())
	_set_state(State.MATCH)
	change_scene(SCENE_MATCH)


## No clubs were chosen, so two different made-up sides play. Neither is better, but the players in
## each are good at different things.
func _pick_exhibition_sides() -> void:
	var sides := range(Appearance.EXHIBITION_SIDES.size())
	sides.shuffle()
	match_config.home_club = Appearance.exhibition_club(sides[0])
	match_config.away_club = Appearance.exhibition_club(sides[1])
	PlayerFactory.give_side(match_config.home_club, sides[0])
	PlayerFactory.give_side(match_config.away_club, sides[1])


func open_settings() -> void:
	_set_state(State.SETTINGS)
	change_scene(SCENE_SETTINGS)


func open_tutorial() -> void:
	_set_state(State.TUTORIAL)
	change_scene(SCENE_TUTORIAL)


## A match against the computer that teaches the controls as they come up. Always on Easy.
func open_first_match() -> void:
	career_mode = CareerMode.NONE
	match_line = null
	match_config = MatchConfig.single_player()
	match_config.slots[0].any_device = true
	match_config.difficulty = Difficulty.Level.EASY
	_pick_exhibition_sides()
	match_config.occasion = Occasions.exhibition(match_config.home_club, randi())
	match_config.occasion.title = ""   # the lessons go where that would be shown
	_set_state(State.MATCH)
	change_scene(SCENE_FIRST_MATCH)


## The list of classic finishes (see Finish).
func open_finishes() -> void:
	career_mode = CareerMode.NONE
	_set_state(State.FINISHES)
	change_scene(SCENE_FINISHES)


## Play the end of a match again, for a medal, at the difficulty in the settings.
func start_finish(id: StringName) -> void:
	var finish := Finishes.find(id)
	career_mode = CareerMode.NONE
	match_line = null
	last_finish = id
	match_config = MatchConfig.single_player()
	match_config.slots[0].any_device = true
	match_config.difficulty = settings.difficulty
	match_config.finish = id
	match_config.match_seed = randi()   # so that no two goes are the same
	match_config.home_club = Finishes.side(finish.us)
	match_config.away_club = Finishes.side(finish.them)
	ClubStyles.give(match_config.away_club)
	match_config.occasion = Finishes.occasion(finish)
	_set_state(State.MATCH)
	change_scene(SCENE_FINISH)


## The training ground is a match with drills in place of the game, so it is set up like one:
## one person, at the difficulty in the settings.
func open_training() -> void:
	career_mode = CareerMode.NONE
	_open_training_ground()


## One drill for the player of a Player Career, in their club's colours. The career hub comes next.
func open_session(drill: StringName, trainee: PlayerData, club: ClubData) -> void:
	_open_training_ground(drill, trainee, club)


func _open_training_ground(drill: StringName = &"", trainee: PlayerData = null, club: ClubData = null) -> void:
	match_config = MatchConfig.single_player()
	match_config.difficulty = settings.difficulty
	_pick_exhibition_sides()
	match_config.occasion = MatchOccasion.new()
	match_config.occasion.ground = MatchOccasion.Ground.PARISH
	match_config.drill = drill
	match_config.trainee = trainee
	if club != null:
		match_config.home_club.home_kit = Appearance.home_kit_of(club)
	_set_state(State.TRAINING)
	change_scene(SCENE_TRAINING)


func return_to_main_menu() -> void:
	career_mode = CareerMode.NONE
	_set_state(State.MAIN_MENU)
	change_scene(SCENE_MAIN_MENU)


## Centralised scene swap so transitions, loading screens and (later)
## multiplayer sync all flow through one place rather than scattered
## change_scene_to_file() calls.
func change_scene(scene_path: String) -> void:
	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("GameManager: failed to change scene to %s (error %d)" % [scene_path, err])


func _set_state(new_state: State) -> void:
	if new_state == current_state:
		return
	current_state = new_state
	state_changed.emit(new_state)
