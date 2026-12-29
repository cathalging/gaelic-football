extends SceneTree
## Checks the managers of a Player Career (what they are like, and how they come and go) and being captain,
## with the talk at half time in a match.
## Run: godot --headless --fixed-fps 60 --path . -s tests/captaincy_test_cli.gd
## Exits with code 1 if any check fails.

const SAVE := "user://captaincy_test.json"
const PARTS := 4

var _failures := 0
var _finished := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_managers()
	_check_change()
	_check_captain()
	await _check_talk()
	_check("every part ran to the end", _finished == PARTS)
	DirAccess.remove_absolute(SAVE)
	print("Captaincy checks: %s" % ("all passed" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _new_career() -> Career:
	return PlayerCareerFactory.create("Tobernash", 5, "Test", "Person", "Ireland", "FWD", 0, LookData.new())


## Have a manager of this kind at the player's club.
func _hire(career: Career, kind: ClubManagers.Kind) -> void:
	while ClubManagers.kind_of(career, career.managed_club) != kind:
		career.managed_club.manager_terms += 1


func _check_managers() -> void:
	var career := _new_career()
	var kinds := {}
	for club in career.clubs:
		kinds[ClubManagers.kind_of(career, club)] = kinds.get(ClubManagers.kind_of(career, club), 0) + 1
	_check("every kind is about (%s)" % kinds, kinds.size() == ClubManagers.KINDS.size())
	var life := career.player_life
	var me := career.controlled_player
	_hire(career, ClubManagers.Kind.TASKMASTER)
	life.effort = PlayerLife.Effort.EXTRA
	_check("a taskmaster likes work", ClubManagers.extra_for_week(career) > 0.0)
	life.effort = PlayerLife.Effort.NORMAL
	_check("and takes normal as normal", ClubManagers.extra_for_week(career) == 0.0)
	_hire(career, ClubManagers.Kind.YOUTH)
	me.age = 20
	var young := ClubManagers.settles_at(career)
	me.age = 31
	_check("one who believes in youth", young > 50 and ClubManagers.settles_at(career) < 50)
	_hire(career, ClubManagers.Kind.OLD_SCHOOL)
	_check("and one who doesn't", ClubManagers.settles_at(career) > 50)
	_hire(career, ClubManagers.Kind.GAMBLER)
	_check("a gambler forgives a bold miss", ClubManagers.for_target(career, MatchTargets.Level.BOLD, -3.0) == 0.0
			and ClubManagers.for_target(career, MatchTargets.Level.BOLD, 7.0) > 7.0
			and ClubManagers.for_target(career, MatchTargets.Level.ASKED, -1.5) == -1.5
			and ClubManagers.aim_help(career, MatchTargets.Level.ASKED) == "")
	_hire(career, ClubManagers.Kind.PERFECTIONIST)
	_check("a perfectionist doesn't", ClubManagers.for_target(career, MatchTargets.Level.BOLD, -3.0) == -6.0)
	_hire(career, ClubManagers.Kind.PEOPLE_PERSON)
	_check("a bad day is forgiven", ClubManagers.for_match(career, -4.0) == -2.0)
	_hire(career, ClubManagers.Kind.ANALYST)
	life.free_time = PlayerLife.FreeTime.VIDEO
	_check("videos are noticed", ClubManagers.extra_for_week(career) > 0.0)
	_finished += 1


func _check_change() -> void:
	var career := _new_career()
	var club := career.managed_club
	var me := career.controlled_player
	var old := ClubManagers.name_at(career, club)
	var kind := ClubManagers.kind_of(career, club)
	var other := ClubManagers.name_at(career, career.clubs[7])
	me.trust = 90
	ClubManagers.change(career, club, "It was time. {old} is gone.")
	var m := career.inbox[0]
	_check("somebody new, with another character", ClubManagers.name_at(career, club) != old
			and ClubManagers.kind_of(career, club) != kind and ClubManagers.name_at(career, career.clubs[7]) == other)
	_check("who writes to the player", m.sender == ClubManagers.name_at(career, club) and old in m.text and "{" not in m.text)
	_check("and starts with little opinion of them", me.trust == 62)
	_check("it is saved", ClubManagers.name_at(CareerStore.from_text(CareerStore.to_text(career)),
			CareerStore.from_text(CareerStore.to_text(career)).managed_club) == ClubManagers.name_at(career, club))
	_finished += 1


## Make the player somebody the club could ask.
func _grow_up(career: Career) -> void:
	var me := career.controlled_player
	me.age = 28
	me.trust = 85
	me.joined_season = career.season - 6
	for attribute in PlayerFactory.ATTRIBUTES:
		me.set(attribute, 75)
	var record := PlayerCareerRecord.new()
	record.season = career.season - 1
	record.club_name = career.managed_club.club_name
	record.appearances = 60
	career.player_life.records.append(record)


func _check_captain() -> void:
	var career := _new_career()
	var club := career.managed_club
	var me := career.controlled_player
	me.trust = 90
	_check("nobody asks a newcomer", not Captaincy.can_be_asked(career))
	_grow_up(career)
	_check("they ask one of the leaders", Captaincy.can_be_asked(career))
	Captaincy.after_week(career)
	var m := career.inbox[0]
	_check("in a message", m.kind == Inbox.CAPTAIN and Inbox.can_answer(m))
	_check("it can be turned down", Inbox.answer(career, m.id, 1) and not Captaincy.is_captain(career)
			and not Captaincy.can_be_asked(career))
	career.season += 1
	me.joined_season += 1
	var settled := SquadLife.morale_settles(career, club)
	Captaincy.after_week(career)
	_check("and is asked again next season", Inbox.answer(career, career.inbox[0].id, 0) and Captaincy.is_captain(career)
			and PlayerStory.has(career, "Captain of %s" % club.club_name))
	SquadRules.pick_best(club)
	_check("it lifts the squad", SquadLife.morale_settles(career, club) > settled)
	var captains := PlayerEvents.EVENTS.filter(func(row: Array) -> bool: return row[1] == "captain")
	_check("things happen to captains", captains.size() >= 3 and PlayerEvents._can_happen(career, "captain", null))
	var spirit := club.squad.reduce(func(sum: int, p: PlayerData) -> int: return sum + p.morale, 0) as int
	PlayerEvents._change(career, PlayerEvents.Change.SQUAD, 5)
	_check("that reach everybody", club.squad.reduce(func(sum: int, p: PlayerData) -> int: return sum + p.morale, 0) > spirit)
	me.trust = 30
	Captaincy.after_week(career)
	_check("it can be lost", not Captaincy.is_captain(career) and not Captaincy.can_be_asked(career))
	club.captain = me.id
	PlayerDeals._arrive(career, career.clubs.filter(func(c: ClubData) -> bool: return c != club)[0])
	_check("and stays behind when they move", club.captain == 0)
	_finished += 1


## A captain on the pitch talks to the team at half time, from the menu.
func _check_talk() -> void:
	var careers := root.get_node("CareerManager")
	var game := root.get_node("GameManager")
	for is_captain: bool in [false, true]:
		var career := _new_career()
		var club := career.managed_club
		var me := career.controlled_player
		club.squad.erase(me)
		club.squad.insert(13, me)
		club.captain = me.id if is_captain else 0
		careers.save_path = SAVE
		careers._set_career(career)
		game.career_mode = game.CareerMode.PLAYER
		var seat := MatchPlayerSlot.new()
		seat.is_keyboard = true
		careers.play_match(seat)
		for i in 4:
			await process_frame
		var scene := current_scene
		var side := int(scene._away_club == club)
		var squad: MatchSquad = scene._squads[side]
		squad.reach_half_time(-4, scene._squads[1 - side])
		scene.get_node("%BreakBoard").visible = true
		scene._open_menu()
		var menu: Node = scene.get_node("%MatchMenu")
		_check("only a captain has something to say", menu.get_node("%TalkButton").visible == is_captain
				and menu.get_node("%Talk").visible == is_captain and not menu.get_node("%TacticsButton").visible)
		if is_captain:
			(menu.get_node("%Talk/%Talks").get_child(2) as Button).pressed.emit()
			await process_frame
			_check("and it counts", squad.talk == 1 and menu.get_node("%Talk/%Said").visible)
			var tactics := squad.tactics.duplicate()
			scene._on_order_given(TacticsEdits.KINDS[0], [0, 0] as Array[int])
			_check("but the tactics are the manager's", CareerStore.pack(tactics) == CareerStore.pack(squad.tactics))
		menu.close()
		scene._leave()
		for i in 4:
			await process_frame
	_finished += 1


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok   " if passed else "FAIL ", what])
	if not passed:
		_failures += 1
