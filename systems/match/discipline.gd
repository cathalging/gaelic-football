class_name Discipline
extends RefCounted
## Discipline — which fouls get a card, how long a black card costs, and who gets hurt. Shared by the played
## match and MatchRunner. What a card does to a team is MatchSquad's.
##
## Fouls are rare on purpose, so a card is meant to be an event: a black one every second or third match, and
## a red every eight or so.

const _Card := Referee.Card

## Minutes on the match clock in the sin bin, stoppages or not. They carry on over half time and into extra time.
const BIN_MINUTES := 10
## How often a defender who can only reach from behind somebody clean through pulls them down, for the ones
## the computer runs. A person decides for themselves.
const CYNICAL_FOUL := 0.5
## Of fouls from behind, how many are bad enough for a red card at once.
const STRAIGHT_RED := 0.06
## Of the fouls that aren't from behind, how many get a yellow: anywhere, and where they stop a chance.
const FRONT_YELLOW := 0.25
const FRONT_YELLOW_CHANCE := 0.6
## A carrier is clean through this far past halfway with nobody but the keeper this much nearer the goal, in px.
const THROUGH_FROM := 130.0
const THROUGH_MARGIN := 12.0
## What somebody hurt can still do when nobody is left to come on for them.
const HURT_ABILITY := 0.65
## … and how fast they run, against their usual speed.
const LIMP := 0.75


## The card for a foul, before counting any the player already has. `stopped_chance` is a foul on somebody clean
## through or for a penalty, and `roll` is from 0 to 1.
static func card_for(is_from_behind: bool, stopped_chance: bool, roll: float) -> _Card:
	if is_from_behind:
		return _Card.RED if roll < STRAIGHT_RED else _Card.BLACK if stopped_chance else _Card.YELLOW
	return _Card.YELLOW if roll < (FRONT_YELLOW_CHANCE if stopped_chance else FRONT_YELLOW) else _Card.NONE


## What a card comes to for somebody who already has one: any second one is red.
static func with_earlier(card: _Card, has_card: bool) -> _Card:
	return _Card.RED if has_card and card != _Card.NONE else card


## True if nobody but the keeper is between a carrier and the goal. `defenders` are the outfielders against them.
static func is_through(carrier: Vector2, goal: Vector2, defenders: Array) -> bool:
	if carrier.x * signf(goal.x) < THROUGH_FROM:
		return false
	var nearest := carrier.distance_to(goal) - THROUGH_MARGIN
	for d: Vector2 in defenders:
		if d.distance_to(goal) < nearest:
			return false
	return true


## How often a failed tackle by the computer's players is a foul.
static func foul_chance(is_from_behind: bool, on_through: bool, bite: float) -> float:
	var usual := Referee.AI_FOUL_BEHIND if is_from_behind else Referee.AI_FOUL_FRONT
	return maxf(usual * Referee.foul_rate(bite), CYNICAL_FOUL if is_from_behind and on_through else 0.0)


static func card_name(card: _Card) -> String:
	return ["", "yellow card", "red card", "black card"][card]
