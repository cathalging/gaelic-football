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
## power bar / stamina readout follows.
@export var slots: Array[MatchPlayerSlot] = []

## The two teams contesting this match. The match scene reads each club's squad to
## build the on-pitch players and their PlayerData attributes, looks and kits. If null
## (Quick Play has no career context), GameManager.start_match picks two exhibition sides,
## and the scene has its own defaults so that it stays runnable standalone. team 0 = home
## (attacks +x); team 1 = away (attacks −x).
@export var home_club: ClubData = null
@export var away_club: ClubData = null

## Seed for this match's deterministic simulation rolls (tackle/save outcomes, wind,
## per-player shot spread). The same seed reproduces the same match on every peer —
## see CLAUDE.md "Deterministic simulation". 0 is the default Quick Play seed.
@export var match_seed: int = 0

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


## Human seats on a given team, in seat order.
func slots_for_team(team: int) -> Array[MatchPlayerSlot]:
	var out: Array[MatchPlayerSlot] = []
	for s in slots:
		if s.team == team:
			out.append(s)
	return out
