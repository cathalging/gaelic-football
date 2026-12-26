class_name CareerUpgrade
extends RefCounted
## CareerUpgrade — brings a career saved by an older version of the game up to date, one
## version at a time.
##
## A new field with a sensible default needs nothing here. When old saves do need changing,
## raise CareerStore.VERSION and add a step. Never change an old step.
## tests/saves/ holds a save from each version, and career_test_cli.gd loads them.


static func upgrade(career: Career, from_version: int) -> void:
	if from_version < 2:
		_to_2(career)
	if from_version < 3 and career.world == Career.PRO:
		Finance.set_up(career)   # version 3: professional clubs have money


## Version 2: leagues became data, and clubs got ids. Every older career is a county one.
static func _to_2(career: Career) -> void:
	career.leagues.assign(CountyWorld.leagues())
	career.next_club_id = 1
	for club in career.clubs:
		club.id = career.next_club_id
		career.next_club_id += 1
		for p in club.squad:
			p.nationality = "Ireland"
			p.potential = PlayerGrowth.likely_potential(p)
