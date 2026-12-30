class_name MatchRatings
extends RefCounted
## MatchRatings — how well each player did in a match, out of ten. An ordinary game is about
## 6.7, 8 is very good and 9 is rare.

## What everyone starts on.
const START := 6.5
const LOWEST := 3.0
const HIGHEST := 10.0

## Taken off over a whole match, by role: what is expected of them anyway. Forwards score and
## set up more than the rest.
const EXPECTED := {"GK": 1.23, "DEF": 0.3, "MID": 0.5, "FWD": 0.5}
const FULL_MATCH := 60.0   # minutes

const GOAL := 0.8
const POINT := 0.24
const MISSED_SHOT := -0.16
const ASSIST := 0.14
const TACKLE := 0.16
const INTERCEPTION := 0.11
const CATCH := 0.12
const SAVE := 0.45
const FOUL := -0.15
const TIMES_TACKLED := -0.10
## By Referee.Card. Leaving a team short costs it more than the foul did.
const CARDS: Array[float] = [0.0, -0.2, -1.5, -0.8]
const PASS_COMPLETED := 0.015
const PASS_LOST := -0.07

## For each point their team lets in above or below USUAL_AGAINST, by role.
const USUAL_AGAINST := 17.0
const AGAINST := {"GK": -0.045, "DEF": -0.03, "MID": -0.015, "FWD": 0.0}
const WIN := 0.25


## Fill in every player's rating. The scores are in points.
static func rate(report: MatchReport, home_score: int, away_score: int) -> void:
	for s in report.players:
		var lead := home_score - away_score if s.team == 0 else away_score - home_score
		s.rating = _rating(s, away_score if s.team == 0 else home_score, signi(lead))


static func _rating(s: PlayerMatchStats, against: int, result: int) -> float:
	var played := s.minutes / FULL_MATCH
	var earned := s.goals * GOAL + s.points * POINT + s.assists * ASSIST \
			+ (s.shots - s.scores()) * MISSED_SHOT \
			+ s.tackles * TACKLE + s.interceptions * INTERCEPTION + s.catches * CATCH \
			+ s.saves * SAVE + s.fouls * FOUL + s.times_tackled * TIMES_TACKLED \
			+ s.passes_completed * PASS_COMPLETED + (s.passes - s.passes_completed) * PASS_LOST \
			+ (against - USUAL_AGAINST * played) * float(AGAINST.get(s.role, 0.0)) \
			+ result * WIN * played
	for card in s.cards:
		earned += CARDS[card]
	return tidy(START - EXPECTED[s.role] * played + earned)


## A rating kept in range, to one decimal place. Dividing gives the closest number to the one
## shown, which comes back the same from a save; snappedf() does not.
static func tidy(rating: float) -> float:
	return roundf(clampf(rating, LOWEST, HIGHEST) * 10.0) / 10.0
