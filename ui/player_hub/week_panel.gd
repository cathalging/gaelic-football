extends VBoxContainer
## How the player spends their week: training, free time, and the people they pay to help.

## Places in PlayerLife.FOCUS_NAMES, EFFORT_NAMES and FREE_TIME_NAMES.
signal week_planned(focus: int, effort: int, free_time: int)
## A PlayerLife.Helper and the level wanted.
signal helper_chosen(helper: int, level: int)

var _helper_rows: Array[ChoiceRow] = []
var _focuses: Array[String] = []


func _ready() -> void:
	_name_focuses("")
	%Effort.set_options(PlayerLife.EFFORT_NAMES, true)
	%FreeTime.set_options(PlayerLife.FREE_TIME_NAMES, true)
	for row: ChoiceRow in [%Focus, %Effort, %FreeTime]:
		row.chosen.connect(func(_i: int) -> void:
			week_planned.emit(%Focus.selected, %Effort.selected, %FreeTime.selected))
	for helper in PlayerLife.HELPER_NAMES.size():
		var about := Label.new()
		about.theme_type_variation = &"SmallLabel"
		about.text = "%s\n%s" % [PlayerLife.HELPER_NAMES[helper], PlayerLife.HELPER_HELP[helper]]
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Helpers.add_child(about)
		var row := ChoiceRow.new()
		row.custom_minimum_size.x = 760
		var names: Array[String] = []
		for level in PlayerLife.HELPER_LEVELS.size():
			var cost := PlayerLife.HELPER_COST[level]
			names.append(PlayerLife.HELPER_LEVELS[level] if cost == 0 else "%s, %s" % [
					PlayerLife.HELPER_LEVELS[level], PlayerMarket.money_text(cost)])
		row.set_options(names, true)
		row.chosen.connect(func(level: int) -> void: helper_chosen.emit(helper, level))
		%Helpers.add_child(row)
		_helper_rows.append(row)


func show_career(career: Career) -> void:
	var life := career.player_life
	if _focuses != PlayerLife.focus_names(career.controlled_player.position):
		_name_focuses(career.controlled_player.position)
	%Focus.selected = life.focus
	%Effort.selected = life.effort
	%FreeTime.selected = life.free_time
	%FocusHelp.text = "Everything improves at the same rate." if life.focus == 0 \
			else "%s improves faster, and the rest slower." % _focuses[life.focus]
	%EffortHelp.text = PlayerLife.EFFORT_HELP[life.effort]
	%FreeTimeHelp.text = PlayerLife.FREE_TIME_HELP[life.free_time]
	%Money.text = "You have %s. Each week you earn %s and pay out %s." % [
			PlayerMarket.money_text(life.savings),
			PlayerMarket.money_text(career.controlled_player.wage + PlayerLife.sponsorship(life)
			+ PlayerBelongings.income(life)),
			PlayerMarket.money_text(PlayerLife.helpers_cost(life))]
	for helper in _helper_rows.size():
		_helper_rows[helper].selected = life.helpers[helper]
		for level in PlayerLife.HELPER_COST.size():
			_helper_rows[helper].set_disabled(level, PlayerLife.HELPER_COST[level] > life.savings
					and level != life.helpers[helper])


func _name_focuses(position: String) -> void:
	_focuses = PlayerLife.focus_names(position)
	%Focus.set_options(_focuses, true)
