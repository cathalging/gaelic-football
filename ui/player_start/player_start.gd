extends Control
## Player start — carry on with a saved Player Career, or create a player, pick a club and
## start a new one. With GameManager.is_joining_career, the
## player joins the open career instead. The three views follow each other, and Back goes to the one before.

const POSITION_NAMES: Array[String] = ["Back", "Midfielder", "Forward"]   # as PlayerCareerFactory.POSITIONS
const BUILD_NAMES: Array[String] = ["Lean", "Average", "Stocky"]
const HAIR_NAMES: Array[String] = ["None", "Cropped", "Short", "Curly", "Long", "Quiff", "Bun"]
const BEARD_NAMES: Array[String] = ["No", "Yes"]

var _nationalities: Array[String] = []
var _skins := Appearance.skin_colors()
var _hair_colors := Appearance.hair_colors()
var _rng := RandomNumberGenerator.new()   # only for what a new player starts as
var _name_is_theirs := false              # typed, so don't make up another


func _ready() -> void:
	_rng.randomize()
	_nationalities.assign(PlayerFactory.NAMES.keys())
	%Nationality.options = _nationalities
	%Province.options = SeriesRules.PROVINCES
	%Position.options = POSITION_NAMES
	%Build.options = BUILD_NAMES
	%Skin.options = _numbers(_skins.size())
	%Hair.options = HAIR_NAMES
	%HairColor.options = _numbers(_hair_colors.size())
	%Beard.options = BEARD_NAMES
	if GameManager.is_joining_career:
		_on_new_player_pressed()
	else:
		_show_saves()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _show_only(view: Control) -> void:
	for other: Control in [%SavesView, %CreateView, %ClubsView]:
		other.visible = other == view


func _show_saves() -> void:
	_show_only(%SavesView)
	if not %SaveList.show_saves(true):
		%NewPlayer.grab_focus()


func _on_save_opened() -> void:
	GameManager.open_career_hub()


# ── Creating a player ──────────────────────────────────────────────────────────

func _on_new_player_pressed() -> void:
	var look := Appearance.make_look(_rng)
	%Nationality.selected = 0
	%Province.selected = _rng.randi() % SeriesRules.PROVINCES.size()
	_show_provinces()
	%Position.selected = POSITION_NAMES.size() - 1
	%Build.selected = look.build
	%Skin.selected = maxi(_skins.find(look.skin), 0)
	%Hair.selected = look.hair
	%HairColor.selected = maxi(_hair_colors.find(look.hair_color), 0)
	%Beard.selected = int(look.has_beard)
	_make_name()
	_on_position_changed(%Position.selected)
	_show_create()


func _show_create() -> void:
	_show_only(%CreateView)
	%Position.grab_focus()


func _make_name() -> void:
	var made := PlayerFactory.make_name(_nationalities[%Nationality.selected], _rng)
	%FirstName.text = made.get_slice(" ", 0)
	%Surname.text = made.get_slice(" ", 1)
	_name_is_theirs = false


func _on_name_edited(_text: String) -> void:
	_name_is_theirs = true


func _on_nationality_changed(_index: int) -> void:
	if not _name_is_theirs:
		_make_name()
	_show_provinces()


## Only Ireland has more than one team in the World Series.
func _show_provinces() -> void:
	%Province.visible = _nationalities[%Nationality.selected] == "Ireland"


func _on_position_changed(index: int) -> void:
	var names: PackedStringArray = []
	for kind: Array in PlayerCareerFactory.KINDS[PlayerCareerFactory.POSITIONS[index]]:
		names.append(kind[0])
	%Kind.options = names
	%Kind.selected = 0
	_show_player()


func _on_choice_changed(_index: int) -> void:
	_show_player()


## The player as the form has them now.
func _player() -> PlayerData:
	var look := LookData.new()
	look.build = %Build.selected
	look.skin = _skins[%Skin.selected]
	look.hair = %Hair.selected
	look.hair_color = _hair_colors[%HairColor.selected]
	look.has_beard = %Beard.selected == 1
	return PlayerCareerFactory.new_player(%FirstName.text, %Surname.text,
			_nationalities[%Nationality.selected], PlayerCareerFactory.POSITIONS[%Position.selected],
			%Kind.selected, look)


func _show_player() -> void:
	var p := _player()
	%Look.show_look(p.look, Appearance.make_kit(KitData.Pattern.PLAIN, Appearance.ROYAL,
			Appearance.WHITE, Appearance.WHITE, Appearance.ROYAL))
	var kind: Array = PlayerCareerFactory.KINDS[p.position][%Kind.selected]
	%KindName.text = kind[0]
	%KindHelp.text = kind[1]
	%Attributes.text = "Pace %d   Passing %d   Shooting %d\nTackling %d   Stamina %d" % [
			p.pace, p.passing, p.shooting, p.tackling, p.stamina]


func _numbers(count: int) -> PackedStringArray:
	return range(1, count + 1).map(func(n: int) -> String: return "%d of %d" % [n, count])


# ── Choosing a club ────────────────────────────────────────────────────────────

func _show_clubs() -> void:
	if PlayerCareerFactory.tidy_name(%FirstName.text) == "" \
			or PlayerCareerFactory.tidy_name(%Surname.text) == "":
		_make_name()   # everybody needs one
		return
	_show_only(%ClubsView)
	%Start.disabled = true
	%Start.text = "Start career"
	%ClubPicker.player_rating = SquadRules.natural_rating(_player())
	if GameManager.is_joining_career:
		%ClubPicker.show_career(CareerManager.active_career)
	else:
		%ClubPicker.show_world(Career.PRO)


func _on_club_picked(club_name: String) -> void:
	%Start.disabled = false
	%Start.text = "Sign for %s" % club_name
	%Start.grab_focus()


func _on_start_pressed() -> void:
	var province := SeriesRules.PROVINCES[%Province.selected] if %Province.visible else ""
	if GameManager.is_joining_career:
		CareerManager.add_player(%ClubPicker.picked, _player(), province)
	else:
		CareerManager.new_player_career(%ClubPicker.picked, randi(), _player(), %Kind.selected, province)
	GameManager.open_career_hub()


func _on_back_pressed() -> void:
	if %ClubsView.visible:
		_show_create()
	elif GameManager.is_joining_career:
		GameManager.open_career_hub()
	elif %CreateView.visible:
		_show_saves()
	else:
		GameManager.return_to_main_menu()
