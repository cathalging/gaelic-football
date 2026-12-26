extends Resource
class_name LeagueData
## One league and the shape of its season. Pure data, no behaviour: LeagueRules plays it.
##
## A league is known by its number: its place in Career.leagues, counting from 1. That number
## is ClubData.division for the clubs in it. Tables and fixtures are never stored here.

@export var league_name: String = ""
## Where it is played. Leagues of one country are shown together.
@export var country: String = ""
## 1 for the top league of a country.
@export var tier: int = 1
## How many times each pair of clubs meets in a season.
@export var meetings: int = 1
## The top two meet in a final after the last round, and its winner is champion. Without
## one, the top of the table is.
@export var has_final: bool = false
## How many clubs swap places with each neighbouring league at the end of a season.
@export var movers: int = 0
## Numbers of the leagues above and below. 0 = none.
@export var above: int = 0
@export var below: int = 0
