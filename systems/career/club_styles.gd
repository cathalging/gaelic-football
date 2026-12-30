class_name ClubStyles
extends RefCounted
## ClubStyles — which TeamStyle each team plays in when the computer runs it. A county or a professional club
## has the same one in every career, so that people get to know them. A new manager brings another
## (ClubData.manager_terms).

const _K := TeamStyle.Kind
## The counties, in the order of their strength in each division, so that no division is all the same.
const COUNTIES: Dictionary[String, TeamStyle.Kind] = {
	"Kerry": _K.LONG_BALL, "Donegal": _K.COUNTER, "Mayo": _K.RUNNING, "Galway": _K.PATIENT,
	"Armagh": _K.PRESSING, "Roscommon": _K.SHOOTERS, "Cork": _K.RUNNING, "Meath": _K.LONG_BALL,
	"Dublin": _K.PATIENT, "Tyrone": _K.COUNTER, "Derry": _K.PRESSING, "Monaghan": _K.SHOOTERS,
	"Louth": _K.RUNNING, "Down": _K.LONG_BALL, "Cavan": _K.PRESSING, "Wexford": _K.RUNNING,
	"Kildare": _K.PATIENT, "Westmeath": _K.RUNNING, "Offaly": _K.LONG_BALL, "Laois": _K.SHOOTERS,
	"Clare": _K.PRESSING, "Sligo": _K.COUNTER, "Longford": _K.PATIENT, "Carlow": _K.COUNTER,
	"Fermanagh": _K.COUNTER, "Limerick": _K.LONG_BALL, "Antrim": _K.RUNNING, "Wicklow": _K.PRESSING,
	"Tipperary": _K.SHOOTERS, "Leitrim": _K.LONG_BALL, "London": _K.PRESSING, "Waterford": _K.PATIENT,
}
const _COUNT := 6
## Places in TacticsChoices of what a team can do its own way without looking like one of another style.
const _SMALL_THINGS: Array[int] = [1, 2, 3, 6, 8]


static func of(club: ClubData) -> TeamStyle.Kind:
	var kind: int = COUNTIES.get(club.club_name, _K.NONE) if club.is_county else _K.NONE
	if kind == _K.NONE:
		var place := _place_of(club.club_name)
		# Clubs next to each other are about as good, and in the same league.
		kind = posmod(place if place != -1 else club.id, _COUNT) + 1
	return ((kind - 1 + club.manager_terms) % _COUNT + 1) as TeamStyle.Kind


## Have a club that the computer runs play in its style, with one thing of its own as well, so that two teams of
## the same style aren't quite alike. Its formation stays.
static func give(club: ClubData) -> void:
	if club.tactics == null:
		club.tactics = TacticsData.new()
	var style := of(club)
	TeamStyle.give(club.tactics, style)
	var usual: Array[int] = []
	for choice in _SMALL_THINGS:
		if not TeamStyle.STYLES[style]["choices"].has(choice):
			usual.append(choice)
	var own := hash([club.club_name, club.manager_terms, "own touch"])
	TacticsChoices.apply(club.tactics, usual[posmod(own, usual.size())], 0 if posmod(own / 97, 2) == 0 else 2)


## Where a professional club is in the list of them, or -1.
static func _place_of(club_name: String) -> int:
	for i in ProWorld.CLUBS.size():
		if ProWorld.CLUBS[i][0] == club_name:
			return i
	return -1
