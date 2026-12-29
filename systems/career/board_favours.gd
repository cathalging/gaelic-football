class_name BoardFavours
extends RefCounted
## BoardFavours — what a manager can ask the board for. It says yes if it thinks enough of them, and each favour uses
## some of that up, so there is no luck in it: a manager weighs a favour now against being safer later.
## Each can be had once a season. The computer's clubs never ask.

enum Favour { FUNDS, WAGES, HELPER, CAMP, PATIENCE }

## Name, what it does, the confidence it needs, and what it uses up.
const FAVOURS: Array[Array] = [
	["Money for players", "The owners put money in, all of it for transfers.", 60, 10],
	["Room for wages", "10% more a week for wages, for this season.", 55, 8],
	["One more helper", "The board pays for one more level in the backroom, for good.", 70, 12],
	["A weekend away together", "Everyone gets 12 energy and 5 morale.", 50, 6],
	["Go easy on us", "Lower targets for this season.", 45, 10],
]
## As a share of a year's ordinary wages.
const _FUNDS := 0.08
const _WAGES := 1.1
const _REST := 12
const _SPIRITS := 5
const _MOST_HELPERS := 3
## Places in the league the target drops, for a professional club and for a county.
const _EASIER := 2
const _EASIER_COUNTY := 1


static func favours_at(club: ClubData) -> Array:
	return [Favour.HELPER, Favour.CAMP, Favour.PATIENCE] if club.is_county \
			else [Favour.FUNDS, Favour.WAGES, Favour.CAMP, Favour.PATIENCE]


## What it does, with the sums.
static func about(club: ClubData, favour: int) -> String:
	match favour:
		Favour.FUNDS:
			return "The owners put in %s, all of it for transfers." % PlayerMarket.money_text(_funds(club))
		Favour.PATIENCE:
			var easier := _easier(club)
			var league := "Finish %s in the league instead of %s" % [PlayerWords.ordinal(easier.x),
					PlayerWords.ordinal(club.aim_position)]
			if club.is_county and easier.y != club.aim_championship:
				league += ", and %s" % CountyBoard.aim_words(easier.y)
			return league + "."
	return FAVOURS[favour][1]


## Why the board won't, or "" if it will.
static func problem(career: Career, club: ClubData, favour: int) -> String:
	if favour < club.favours.size() and club.favours[favour] == career.season:
		return "Done this season"
	if favour == Favour.HELPER and club.extra_helpers >= _MOST_HELPERS:
		return "No more to be had"
	if favour == Favour.PATIENCE and _easier(club) == Vector2i(club.aim_position, club.aim_championship):
		return "Low enough already"
	return "" if club.board_confidence >= FAVOURS[favour][2] else "Needs a happier board"


## Returns false, having changed nothing, if the board won't.
static func ask(career: Career, club: ClubData, favour: int) -> bool:
	if club.county_id != 0 or favour not in favours_at(club) or problem(career, club, favour) != "":
		return false
	while club.favours.size() < FAVOURS.size():
		club.favours.append(0)
	club.favours[favour] = career.season
	match favour:
		Favour.FUNDS:
			var sum := _funds(club)
			club.balance += sum
			club.transfer_budget += sum
			club.accounts.owners += sum
		Favour.WAGES:
			club.wage_budget = PlayerMarket.rounded(club.wage_budget * _WAGES)
		Favour.HELPER:
			club.extra_helpers += 1
		Favour.CAMP:
			for p in club.squad:
				p.condition = mini(p.condition + _REST, 100)
				p.morale = mini(p.morale + _SPIRITS, 100)
		Favour.PATIENCE:
			var easier := _easier(club)
			club.aim_position = easier.x
			club.aim_championship = easier.y
	club.board_confidence -= FAVOURS[favour][3]
	return true


static func _funds(club: ClubData) -> int:
	return PlayerMarket.rounded(Finance.year_of_wages(club) * _FUNDS)


## The targets a league position and a CountyBoard.Reached lower than now. A league never has fewer than eight in it.
static func _easier(club: ClubData) -> Vector2i:
	var position := club.aim_position + (_EASIER_COUNTY if club.is_county else _EASIER)
	return Vector2i(maxi(mini(position, 7), club.aim_position),
			CountyBoard.easier_aim(club.aim_championship) if club.is_county else club.aim_championship)
