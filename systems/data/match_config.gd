extends Resource
class_name MatchConfig
## How a single match is set up: single- or multiplayer, and the seat of every
## human player (see MatchPlayerSlot). Built by the match-setup lobby, owned by
## GameManager, and passed into the match scene, which spawns one PlayerInput
## per slot. Pure, JSON-serialisable data so the same object can later be sent
## to peers for a networked match (see CLAUDE.md multiplayer rules).

## Single = one local human (keyboard, home). Multi = whatever the lobby built.
enum Mode { SINGLE, MULTI }

## Most human seats one match supports (the keyboard counts as one).
const MAX_SEATS := 4

@export var mode: Mode = Mode.SINGLE

## Human seats for this match (0 = an all-AI exhibition; 1 = the classic solo
## game). Order is the seat order — slot 0 is the "primary" seat the shared HUD
## power bar follows.
@export var slots: Array[MatchPlayerSlot] = []

## The two teams contesting this match. The match scene reads each club's squad to
## build the on-pitch players and their PlayerData attributes, looks and kits. If null
## (Quick Play has no career context), GameManager.start_match picks two exhibition sides,
## and the scene has its own defaults so that it stays runnable standalone. team 0 = home
## (attacks +x); team 1 = away (attacks −x).
@export var home_club: ClubData = null
@export var away_club: ClubData = null

## The team a manager is in charge of (0 home, 1 away), or -1 for none. In a match with no
## human seats they are watching from the sideline.
@export_range(-1, 1) var managed_team: int = -1

## Both teams have a manager here, as when two in the same career meet. `managed_team` is then the
## one shown first.
@export var both_managed: bool = false

## In a match between computers where teams have managers, which computer the manager of each team is
## at (home, away): MatchPlayerSlot.peer, or -1 for a team without one. Each changes their own team there.
@export var manager_peers: Array[int] = []

## Seed for this match's deterministic simulation rolls (tackle/save outcomes, wind,
## per-player shot spread). The same seed reproduces the same match on every peer —
## see CLAUDE.md "Deterministic simulation". 0 is the default Quick Play seed.
@export var match_seed: int = 0

## Where it is played and who came to see it, for show only. null = an ordinary county ground.
@export var occasion: MatchOccasion = null

## For the training ground in a Player Career: the one drill to do, by Drill.id, and who does it. "" and
## null for a match, or for the training ground on its own.
@export var drill: StringName = &""
@export var trainee: PlayerData = null

## The classic finish this is, by Finish.id, or "" for any other match.
@export var finish: StringName = &""

## What happens if it is level at full time.
@export var ending: MatchEnding.Rule = MatchEnding.Rule.DRAW

## How sharply the AI on both teams plays (see Difficulty). Part of the config so that every
## peer in a networked match would use the same one.
@export var difficulty: Difficulty.Level = Difficulty.Level.NORMAL


## A plain single-player setup: one keyboard human on the home team. Used by the
## Quick Play "Single Player" shortcut and as a safe default if the match scene
## is ever opened without a config wired (isolated testing).
static func single_player() -> MatchConfig:
	var cfg := MatchConfig.new()
	cfg.mode = Mode.SINGLE
	var slot := MatchPlayerSlot.new()
	slot.is_keyboard = true
	slot.team = 0
	cfg.slots = [slot]
	return cfg


## True if a manager is watching while the AI plays for both teams.
func is_watched() -> bool:
	return slots.is_empty() and managed_team != -1


## True if no person decides how a team plays. That goes for a Player Career's own club too, as they are
## one of its players.
func is_run_by_computer(team: int) -> bool:
	if not manager_peers.is_empty():
		return manager_peers[team] == -1
	return not both_managed and managed_team != team \
			and not slots.any(func(s: MatchPlayerSlot) -> bool: return s.team == team and s.player_id == 0)


## The level a team's AI players play at. The chosen one is for the other side: with people on one team only,
## their own team-mates play at Normal, or they would be the best players on the hardest level.
func level_of(team: int) -> Difficulty.Level:
	var is_theirs := not slots_for_team(team).is_empty() and slots_for_team(1 - team).is_empty()
	return Difficulty.Level.NORMAL if is_theirs else difficulty


## Human seats on a given team, in seat order.
func slots_for_team(team: int) -> Array[MatchPlayerSlot]:
	var out: Array[MatchPlayerSlot] = []
	for s in slots:
		if s.team == team:
			out.append(s)
	return out
