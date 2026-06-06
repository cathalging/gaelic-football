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
## headless MatchSimulator (pure logic in systems/match/); returns a result
## Dictionary in the canonical shape (see _empty_result), identical to a played match.
func simulate(home: ClubData, away: ClubData, seed: int = 0) -> Dictionary:
	return MatchSimulator.simulate(home, away, seed)


## Hand off to the interactive match scene to be played by hand. Builds a single-
## player MatchConfig for the two teams and routes to the match scene via
## GameManager (the one place scene changes live). The result is delivered later via
## the match_finished signal — the match scene calls report_play_result() at full
## time. `seed` makes the match's deterministic rolls reproducible across peers.
func play(home: ClubData, away: ClubData, seed: int = 0) -> void:
	var cfg := MatchConfig.single_player()
	cfg.home_club  = home
	cfg.away_club  = away
	cfg.match_seed = seed
	GameManager.start_match(cfg)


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
		"events": [],  # timeline of scores, cards, substitutions, etc.
	}
