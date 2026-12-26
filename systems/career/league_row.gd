class_name LeagueRow
extends RefCounted
## One team's line in a league table. Worked out from the fixtures by LeagueRules.table(),
## never saved.

var club: ClubData
var played := 0
var won := 0
var drawn := 0
var lost := 0
## Totals in points, a goal counting as three.
var scored := 0
var conceded := 0


func difference() -> int:
	return scored - conceded


func league_points() -> int:
	return won * 2 + drawn
