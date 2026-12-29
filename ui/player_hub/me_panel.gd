extends VBoxContainer
## The player themselves: how good they are, how things stand, what they can ask for, and what they are
## known for.

signal games_requested
signal loan_requested
## Whether they want to leave, or have changed their mind.
signal leave_requested(wants_to: bool)
signal retire_requested
## A Trademarks.Kind to have from now on, or to give up.
signal mark_picked(kind: int)
signal mark_dropped(kind: int)

const RETIRE_TEXT := "Retire"
const CONFIRM_TEXT := "Really retire?"

var _career: Career = null


func _ready() -> void:
	%Tabs.set_options(["How you stand", "Trademarks"] as Array[String], true)
	%Tabs.chosen.connect(_open)
	_open(0)


func _open(tab: int) -> void:
	%You.visible = tab == 0
	%Marks.visible = tab == 1


func show_career(career: Career) -> void:
	_career = career
	var p := career.controlled_player
	var club := career.managed_club
	var place := club.squad.find(p)
	%Look.show_look(Appearance.look_of(p), Appearance.home_kit_of(club), place + 1)
	%PlayerName.text = p.display_name
	%Who.text = "%s, age %d, %s" % [PlayerWords.ROLE_NAMES[p.position], p.age, p.nationality]
	var known := Persona.of(career.player_life)
	%KnownAs.visible = known != Persona.Kind.NONE
	%KnownAs.text = "%s. %s" % [Persona.KINDS[known][0], Persona.KINDS[known][2]]
	_show_abilities(p)
	_show_standing(career)
	_show_requests(career)
	_show_marks(p, not PlayerLife.is_over(career))


func _show_abilities(p: PlayerData) -> void:
	var rating := SquadRules.natural_rating(p)
	%AbilityHeading.text = "Rated %d" % rating
	_empty(%Bars)
	for attribute in PlayerFactory.ATTRIBUTES:
		%Bars.add_child(_label(PlayerWords.attribute_name(attribute, p.position)))
		var bar := ProgressBar.new()
		bar.value = p.get(attribute)
		bar.show_percentage = false
		bar.custom_minimum_size.y = 22
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		%Bars.add_child(bar)
		%Bars.add_child(_label(str(p.get(attribute))))
	var change := rating - p.season_start_rating if p.season_start_rating > 0 else 0
	var advice := "Good matches raise how far you can go." if p.age < PlayerLife.LAST_LEARNS \
			else "Age takes a little every season now."
	%Ability.text = "%s. %s" % [PlayerWords.promise(p), advice if change == 0 else "%+d this season." % change]


func _show_standing(career: Career) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var contract := "%s a week until %d" % [PlayerMarket.money_text(p.wage), p.contract_until]
	if p.loan_from != 0:
		contract += ", on loan"
	var sponsors := PlayerLife.sponsorship(life)
	_empty(%Standing)
	for line: Array in [
		["Manager", PlayerLife.trust_text(p.trust) + (", you are captain" if Captaincy.is_captain(career) else "")],
		["Form", "%s, spirits %s" % [PlayerWords.form(p), PlayerWords.morale(p).to_lower()]],
		["Energy", "%d%%" % p.condition],
		["Fame", PlayerLife.fame_text(life.fame)],
		["Contract", contract],
		["Sponsors", "None yet" if sponsors == 0 else "%s a week" % PlayerMarket.money_text(sponsors)],
		["Savings", PlayerMarket.money_text(life.savings)],
	]:
		var title := _label(line[0])
		title.theme_type_variation = &"SmallLabel"
		%Standing.add_child(title)
		%Standing.add_child(_label(line[1]))


func _show_requests(career: Career) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var is_over := PlayerLife.is_over(career)
	%Games.disabled = is_over or not PlayerDecisions.can_ask_for_games(career)
	%GamesHelp.text = "The manager has heard you. Give it %s." % SquadLife.weeks_text(life.talk_wait) \
			if life.talk_wait > 0 else "It can go against you if they don't think you are ready."
	%Loan.disabled = is_over or not PlayerDecisions.can_ask_for_loan(career)
	%LoanHelp.text = "You are on loan until the end of the season." if p.loan_from != 0 \
			else ("A smaller club where you would play, until the end of the season." if not %Loan.disabled \
			else "Only for players outside the team, while the transfer window is open.")
	%Leave.disabled = is_over or p.loan_from != 0
	%Leave.text = "Stay after all" if life.wants_move else "Ask to leave"
	%LeaveHelp.text = "Clubs know that you want a move, and the manager isn't pleased." \
			if life.wants_move else "More clubs will bid for you, but the manager won't like it."
	%Retire.visible = PlayerDecisions.can_retire(career)
	%Retire.text = RETIRE_TEXT
	%RetireHelp.visible = %Retire.visible
	%RetireHelp.text = "This ends your playing days for good. What comes after is on the front page."


## What they are known for, and what they could be.
func _show_marks(p: PlayerData, is_playing: bool) -> void:
	var slots := Trademarks.slots(p)
	var free := slots - p.trademarks.size()
	var next := "" if slots >= Trademarks.SLOTS_AT.size() \
			else " You can have %s when you are rated %d." % ["one" if slots == 0 else "another", Trademarks.SLOTS_AT[slots]]
	%MarksText.text = "What the crowd comes to see. A trademark counts in every match, and you can change it whenever you like. %s%s" % [
			"Pick one now." if free == 1 else "Pick %d now." % free if free > 1 \
			else "Give one up to pick something else." if slots > 0 else "", next]
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var place := %MarkList.get_children().find(held)   # so that a controller stays where it is
	_empty(%MarkList)
	for kind in Trademarks.for_position(p.position):
		var is_theirs := kind in p.trademarks
		var title := _label(Trademarks.NAMES[kind])
		if is_theirs:
			title.add_theme_color_override(&"font_color", AwardsView.OURS)
		%MarkList.add_child(title)
		var help := _label(Trademarks.HELP[kind])
		help.theme_type_variation = &"SmallLabel"
		help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%MarkList.add_child(help)
		var button := Button.new()
		button.theme_type_variation = &"SmallButton"
		button.custom_minimum_size.x = 150
		button.text = "Give up" if is_theirs else "Pick"
		button.disabled = not is_playing or not (is_theirs or Trademarks.can_pick(p, kind))
		button.pressed.connect(func() -> void: (mark_dropped if is_theirs else mark_picked).emit(kind))
		%MarkList.add_child(button)
	if place != -1:
		(%MarkList.get_child(place) as Control).grab_focus()


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _empty(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _on_games_pressed() -> void:
	games_requested.emit()


func _on_loan_pressed() -> void:
	loan_requested.emit()


func _on_leave_pressed() -> void:
	leave_requested.emit(not _career.player_life.wants_move)


## Takes a second press.
func _on_retire_pressed() -> void:
	if %Retire.text == RETIRE_TEXT:
		%Retire.text = CONFIRM_TEXT
	else:
		retire_requested.emit()


func _on_retire_focus_exited() -> void:
	%Retire.text = RETIRE_TEXT
