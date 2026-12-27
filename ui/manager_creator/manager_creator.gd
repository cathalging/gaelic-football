extends HBoxContainer
## Creating a bainisteoir, or changing one: their name, where they are from, what they did before and
## how they look. What they did before can only be chosen once. Shared by the start of a Manager Career
## and the Bainisteoir screen in the hub.

## The button at the bottom was pressed, and there is a name.
signal finished

const _AGE_STEP := 5

@export var button_text := "Choose a team"

## Whose colours to dress them in, or null.
var _club: ClubData = null
var _homes := Bainisteoir.homes()
var _backgrounds: Array[String] = []
var _rng := RandomNumberGenerator.new()   # only for what a new manager starts as
var _name_is_theirs := false              # typed, so don't make up another


func _ready() -> void:
	_rng.randomize()
	_backgrounds.assign(Bainisteoir.BACKGROUNDS.keys())
	%Name.max_length = Managers.LONGEST_NAME
	%Home.options = _homes
	%Age.options = range(ManagerForm.AGES.x, ManagerForm.AGES.y + 1, _AGE_STEP).map(
			func(n: int) -> String: return str(n))
	%Background.options = _backgrounds.map(func(key: String) -> String:
		return Bainisteoir.BACKGROUNDS[key][0])
	%Outfit.options = Bainisteoir.OUTFITS.map(func(row: Array) -> String: return row[0])
	%Build.options = ["Lean", "Average", "Stocky"]
	%Skin.options = _numbers(Appearance.skin_colors().size())
	%Hair.options = ["None", "Cropped", "Short", "Curly", "Long", "Quiff", "Bun"]
	%HairColor.options = _numbers(Appearance.hair_colors().size())
	%Beard.options = ["No", "Yes"]
	%Finish.text = button_text


## Start with somebody made up, under the name used last time if there is one. `home` is one of
## Bainisteoir.homes(), or "" for anywhere.
func start_new(last_name: String = "", home: String = "") -> void:
	_club = null
	var look := Appearance.make_look(_rng)
	%Home.selected = maxi(_homes.find(home), 0) if home != "" else _rng.randi() % (_homes.size() - 4)
	%Age.selected = 3
	%Background.selected = 0
	%Background.locked = false
	%Outfit.selected = 0
	%Build.selected = look.build
	%Skin.selected = maxi(Appearance.skin_colors().find(look.skin), 0)
	%Hair.selected = look.hair
	%HairColor.selected = maxi(Appearance.hair_colors().find(look.hair_color), 0)
	%Beard.selected = int(look.has_beard)
	if last_name != "":
		%Name.text = last_name
		_name_is_theirs = true
	else:
		_make_name()
	_show_manager()


## Change somebody who is in a career already.
func edit(manager: ManagerData) -> void:
	if manager.profile == null:
		start_new(manager.manager_name)
	else:
		var form := ManagerForm.of(manager)
		%Name.text = form.manager_name
		_name_is_theirs = true
		%Home.selected = _homes.find(form.home)
		%Age.selected = roundi(float(form.age - ManagerForm.AGES.x) / _AGE_STEP)
		%Background.selected = _backgrounds.find(form.background)
		%Background.locked = true
		%Outfit.selected = form.outfit
		%Build.selected = form.build
		%Skin.selected = form.skin
		%Hair.selected = form.hair
		%HairColor.selected = form.hair_color
		%Beard.selected = int(form.has_beard)
	_club = manager.club
	_show_manager()


func focus_first() -> void:
	%Home.grab_focus()


## What the page says now.
func form() -> ManagerForm:
	var out := ManagerForm.new()
	out.manager_name = %Name.text.strip_edges()
	out.home = _homes[%Home.selected]
	out.background = _backgrounds[%Background.selected]
	out.age = ManagerForm.AGES.x + %Age.selected * _AGE_STEP
	out.outfit = %Outfit.selected
	out.build = %Build.selected
	out.skin = %Skin.selected
	out.hair = %Hair.selected
	out.hair_color = %HairColor.selected
	out.has_beard = %Beard.selected == 1
	return out


func _numbers(count: int) -> PackedStringArray:
	return range(1, count + 1).map(func(n: int) -> String: return "%d of %d" % [n, count])


func _make_name() -> void:
	%Name.text = PlayerFactory.make_name(Bainisteoir.country_of(_homes[%Home.selected]), _rng)
	_name_is_theirs = false


func _on_name_edited(_text: String) -> void:
	_name_is_theirs = true


func _on_home_changed(_index: int) -> void:
	if not _name_is_theirs:
		_make_name()


func _on_choice_changed(_index: int) -> void:
	_show_manager()


func _show_manager() -> void:
	var now := form()
	%Look.show_look(now.look(), Bainisteoir.outfit_kit(now.outfit, _club))
	var background: Array = Bainisteoir.BACKGROUNDS[now.background]
	%BackgroundName.text = background[0]
	%BackgroundHelp.text = background[1]
	var lines: Array[String] = []
	for skill in Bainisteoir.SKILLS.size():
		var level: int = background[2][skill]
		if level > 0:
			lines.append("%s %d: %s" % [Bainisteoir.SKILLS[skill][0], level, Bainisteoir.effect_text(skill, level)])
	%Skills.text = "\n".join(lines)
	%Skills.visible = not %Background.locked   # they may have learned more since


func _on_finish_pressed() -> void:
	if %Name.text.strip_edges() == "":
		_make_name()   # everybody needs one
		%Name.grab_focus()
		return
	finished.emit()
