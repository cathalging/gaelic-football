extends Node
## MatchEngine — produces match results, either by simulation or by live play.
##
## Strictly separates *simulation* (deterministic, headless, fast) from
## *presentation* (the playable 2D match scene). Simulated and played matches
## must return the same result shape, so leagues, stats and multiplayer treat
## them identically.
##
## IMPORTANT: never put rendering or input code here. The interactive match
## lives in its own scene (scenes/match/) which reports its result back through
## the match_finished signal.

signal match_finished(result: Dictionary)


## Quickly resolve a fixture without playing it. Deterministic given a seed so
## multiplayer peers can independently compute the same outcome. Delegates to the
## headless MatchRunner (pure logic in systems/match/), which drives the SAME brain the
## played match uses — AIBrain decisions + Referee rules + BallPhysics flight — through a
## fixed-dt tick-loop, so a simulated and a played fixture reason identically. Returns a
## result Dictionary in the canonical shape (see _empty_result), identical to a played match.
##
## The older statistical MatchSimulator (systems/match/match_simulator.gd) is kept as a
## fallback while the shared-brain scorelines are validated; it can be retired once parity
## is confirmed.
func simulate(home: ClubData, away: ClubData, seed: int = 0,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW) -> Dictionary:
	return MatchRunner.simulate(home, away, seed, ending)


## Hand off to the interactive match scene to be played by hand. Builds a single-
## player MatchConfig for the two teams, with the human in `seat` (default: the keyboard,
## playing for the home team), and routes to the match scene via
## GameManager (the one place scene changes live). The result is delivered later via
## the match_finished signal — the match scene calls report_play_result() at full
## time. `seed` makes the match's deterministic rolls reproducible across peers.
func play(home: ClubData, away: ClubData, seed: int = 0, seat: MatchPlayerSlot = null,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW, occasion: MatchOccasion = null) -> void:
	var cfg := MatchConfig.single_player()
	if seat != null:
		cfg.slots = [seat]
	cfg.home_club  = home
	cfg.away_club  = away
	cfg.match_seed = seed
	cfg.occasion = occasion
	cfg.ending = ending
	# A player has no say in the team.
	cfg.managed_team = cfg.slots[0].team if cfg.slots[0].player_id == 0 else -1
	GameManager.start_match(cfg)


## Hand off to the match scene with several people who each play as one player.
func play_as_players(home: ClubData, away: ClubData, seed: int, slots: Array[MatchPlayerSlot],
		occasion: MatchOccasion = null) -> void:
	var cfg := MatchConfig.new()
	cfg.mode = MatchConfig.Mode.MULTI
	cfg.slots = slots
	cfg.home_club  = home
	cfg.away_club  = away
	cfg.match_seed = seed
	cfg.occasion = occasion
	GameManager.start_match(cfg)


## Hand off to the match scene with the AI playing for both teams, for the manager of
## `managed_team` to watch, or the managers of both. The result arrives as it does for play().
func watch(home: ClubData, away: ClubData, seed: int, managed_team: int,
		both_managed: bool = false, ending: MatchEnding.Rule = MatchEnding.Rule.DRAW,
		occasion: MatchOccasion = null) -> void:
	var cfg := MatchConfig.new()
	cfg.home_club  = home
	cfg.away_club  = away
	cfg.match_seed = seed
	cfg.occasion = occasion
	cfg.managed_team = managed_team
	cfg.both_managed = both_managed
	cfg.ending = ending
	GameManager.start_match(cfg)


## Hand off to the lobby for two managers' own match, where whoever is playing joins a side. A
## side nobody joins is played by the AI. The result arrives as it does for play(). For one manager's match,
## which friends at the same computer can play in, `managed_team` is their side.
func play_together(home: ClubData, away: ClubData, seed: int,
		ending: MatchEnding.Rule = MatchEnding.Rule.DRAW, occasion: MatchOccasion = null,
		managed_team: int = -1) -> void:
	var cfg := MatchConfig.new()
	cfg.home_club  = home
	cfg.away_club  = away
	cfg.match_seed = seed
	cfg.occasion = occasion
	cfg.managed_team = maxi(managed_team, 0)
	cfg.both_managed = managed_team == -1
	cfg.ending = ending
	GameManager.open_match_lobby(cfg)


## Called by the interactive match scene when play ends, to deliver the played
## result in the same shape simulate() returns. Career systems connect to
## match_finished and treat a played and a simulated fixture identically.
func report_play_result(result: Dictionary) -> void:
	match_finished.emit(result)


## The canonical result shape. Gaelic football scoring is goals (worth 3) and
## points (worth 1), reported separately so the UI can show "1-12" style lines.
func _empty_result() -> Dictionary:
	return {
		"home_score": {"goals": 0, "points": 0},
		"away_score": {"goals": 0, "points": 0},
		"report": MatchReport.new(),   # who scored and what every player did
		# and, for a match that had them (see MatchEnding), "extra_time" and "penalties"
	}
