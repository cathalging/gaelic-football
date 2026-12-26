class_name SimSmokeTest
extends RefCounted
## SimSmokeTest — a tiny dev hook for the headless sim. There is no CLI Godot in this
## environment (see the project notes), so this runs MatchEngine.simulate() across a few
## seeds and returns a printable report: a handful of sample scorelines, a determinism
## check (same seed twice ⇒ identical result) and an average over many seeds as a sanity
## read on whether the scorelines look GAA-shaped.
##
## Wired to a dev keypress in the main menu (see ui/main_menu/main_menu.gd). Pure and
## node-free; safe to call from anywhere. Not part of shipping flow.

## Number of fixtures averaged for the aggregate sanity line. Kept small: each fixture is
## a full headless match and the smoke test runs synchronously (see main_menu), so this
## is a few seconds of work — keep it short enough that the F9 freeze stays brief.
const SAMPLE_COUNT := 5


## Run the smoke test against MatchEngine.simulate() and return a multi-line report.
static func run() -> String:
	var lines: Array[String] = ["── MatchRunner smoke test (even placeholder squads) ──"]
	for seed in [1, 2, 3]:
		lines.append(_scoreline(seed, MatchEngine.simulate(null, null, seed)))

	var a := MatchEngine.simulate(null, null, 7)
	var b := MatchEngine.simulate(null, null, 7)
	lines.append("determinism (seed 7 twice): %s" % ("OK — identical" if _equal(a, b) else "MISMATCH!"))

	lines.append(_aggregate())
	return "\n".join(lines)


## One "Seed N: Home 1-12  Away 0-14  (26 scores)" line.
static func _scoreline(seed: int, r: Dictionary) -> String:
	var n: int = r["events"].size()
	return "seed %3d:  Home %s   Away %s   (%d score events)" % [
		seed, _score_str(r["home_score"]), _score_str(r["away_score"]), n,
	]


## GAA "G-PP" scoreline string from a {goals, points} score.
static func _score_str(score: Dictionary) -> String:
	return "%d-%02d" % [score["goals"], score["points"]]


## Average totals across SAMPLE_COUNT seeds — a quick sanity read on the scoring rate.
static func _aggregate() -> String:
	var home_total := 0.0
	var away_total := 0.0
	var home_goals := 0.0
	var away_goals := 0.0
	for seed in SAMPLE_COUNT:
		var r := MatchEngine.simulate(null, null, seed + 1000)
		home_total += _points_equiv(r["home_score"])
		away_total += _points_equiv(r["away_score"])
		home_goals += float(r["home_score"]["goals"])
		away_goals += float(r["away_score"]["goals"])
	var n := float(SAMPLE_COUNT)
	return "avg over %d fixtures:  Home %.1f pts (%.2f goals)  Away %.1f pts (%.2f goals)" % [
		SAMPLE_COUNT, home_total / n, home_goals / n, away_total / n, away_goals / n,
	]


## A score's total in points (a goal is worth 3).
static func _points_equiv(score: Dictionary) -> float:
	return float(score["goals"]) * 3.0 + float(score["points"])


## True if two results have identical scores and event counts.
static func _equal(a: Dictionary, b: Dictionary) -> bool:
	return a["home_score"] == b["home_score"] and a["away_score"] == b["away_score"] \
			and a["events"].size() == b["events"].size()
