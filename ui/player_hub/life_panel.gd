extends HBoxContainer
## Life around the game: the manager, the friend and the rival at the club, and what money can buy.

## Buy a PlayerBelongings.Thing.
signal wanted(thing: int)

var _buttons: Array[Button] = []


func _ready() -> void:
	for thing in PlayerBelongings.NAMES.size():
		var about := Label.new()
		about.theme_type_variation = &"SmallLabel"
		about.text = "%s\n%s" % [PlayerBelongings.NAMES[thing], PlayerBelongings.HELP[thing]]
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Things.add_child(about)
		var button := Button.new()
		button.theme_type_variation = &"SmallButton"
		button.custom_minimum_size.x = 180
		button.pressed.connect(func() -> void: wanted.emit(thing))
		%Things.add_child(button)
		_buttons.append(button)


func show_career(career: Career) -> void:
	var life := career.player_life
	var is_playing := not life.has_retired
	_show_manager(career)
	_show_person(career, PlayerCircle.friend(career) if is_playing else null, %FriendLook, %FriendName,
			%FriendAbout, "Your friends are wherever you find them now.",
			"%s. Spend free time with the team to be closer: a good friend lifts your spirits."
			% PlayerCircle.friendship_text(life.friendship))
	_show_person(career, PlayerCircle.rival(career) if is_playing else null, %RivalLook, %RivalName,
			%RivalAbout, "Nobody at the club is after your place.",
			"Wants the same place as you. %s" % PlayerCircle.rivalry_text(career))
	%Money.text = "You have %s." % PlayerMarket.money_text(life.savings)
	for thing in _buttons.size():
		var is_owned := thing in life.owned
		_buttons[thing].text = "Yours" if is_owned else PlayerMarket.money_text(PlayerBelongings.PRICES[thing])
		_buttons[thing].disabled = is_owned or not is_playing or not PlayerBelongings.can_buy(life, thing)


## Who picks the team, and what they want to see.
func _show_manager(career: Career) -> void:
	var club := career.managed_club
	var full_name := ClubManagers.name_at(career, club)
	%ManagerName.text = full_name
	%ManagerLook.show_look(People.look_of(full_name), People.clothes_of(full_name, club))
	%ManagerAbout.text = "%s. %s\n%s" % [ClubManagers.character(career, club), ClubManagers.about(career, club),
			"You are the captain." if Captaincy.is_captain(career) else "What they think of you: %s." % \
			PlayerLife.trust_text(career.controlled_player.trust).to_lower()]


func _show_person(career: Career, them: PlayerData, look: PlayerLook, title: Label, about: Label,
		if_nobody: String, story: String) -> void:
	look.visible = them != null
	title.text = "Nobody" if them == null else them.display_name
	about.text = if_nobody
	if them == null:
		return
	look.show_look(Appearance.look_of(them), Appearance.home_kit_of(career.managed_club))
	about.text = "%s, age %d, rated %d. %s.\n%s" % [PlayerWords.ROLE_NAMES[them.position], them.age,
			SquadRules.natural_rating(them), Nature.name_of(them), story]
