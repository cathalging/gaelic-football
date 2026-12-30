class_name PlayerTable
extends Tree
## PlayerTable — a list of players with the columns asked for. Press a column's title to sort
## by it, and again to turn the order round. Used wherever players are listed.

## Another player was pointed at, or the list was filled and this one is chosen.
signal player_selected(player_id: int)

## What each column can show: title, width, and whether it is text on the left.
const COLUMNS := {
	"name": ["Name", 0, true],
	"position": ["Pos", 64, true],
	"age": ["Age", 68, false],
	"rating": ["Rating", 104, false],
	"change": ["+/-", 66, false],
	"condition": ["Energy", 112, false],
	"form": ["   Form", 146, true],
	"morale": ["Morale", 126, true],
	"value": ["Value", 116, false],
	"wage": ["Wage", 98, false],
	"contract": ["Until", 86, false],
	"status": ["", 184, true],
	"club": ["   Club", 290, true],
	"price": ["Price", 116, false],
	"nature": ["   Character", 260, true],
	"standing": ["Standing", 210, true],
	"learning": ["Learns from", 220, true],
}
const GOOD := Color8(122, 214, 110)
const BAD := Color8(255, 120, 100)
const _POSITIONS: Array[String] = ["GK", "DEF", "MID", "FWD"]

## Which of COLUMNS to show, in order.
@export var shown: PackedStringArray = ["name", "position", "age", "rating"]

var selected_id := 0

var _players: Array[PlayerData] = []
var _career: Career = null
## Club of each player by id, where the list has more than one club's players.
var _clubs: Dictionary[int, ClubData] = {}
var _sort := ""
var _reversed := false


func _ready() -> void:
	show_columns(shown)
	column_title_clicked.connect(_on_title_clicked)
	item_selected.connect(_on_item_selected)


## Change which of COLUMNS are shown. Fill the list again afterwards.
func show_columns(names: PackedStringArray) -> void:
	shown = names
	columns = shown.size()
	column_titles_visible = true
	for i in shown.size():
		var data: Array = COLUMNS[shown[i]]
		set_column_title(i, data[0])
		set_column_title_alignment(i, _alignment(i))
		set_column_expand(i, data[1] == 0)
		set_column_custom_minimum_width(i, data[1])
		set_column_clip_content(i, true)


## Fill the list. The player chosen before stays chosen if they are still in it.
func show_players(players: Array[PlayerData], career: Career,
		clubs: Dictionary[int, ClubData] = {}) -> void:
	_players = players
	_career = career
	_clubs = clubs
	_refill()


func _refill() -> void:
	clear()
	var root := create_item()
	var ordered := _players.duplicate()
	if _sort != "":
		ordered.sort_custom(_comes_before)
	var chosen: TreeItem = null
	for p: PlayerData in ordered:
		var item := create_item(root)
		item.set_metadata(0, p.id)
		for i in shown.size():
			_fill_cell(item, i, p)
		if p.id == selected_id or chosen == null:
			chosen = item
	if chosen == null:
		selected_id = 0
		player_selected.emit(0)
		return
	chosen.select(0)
	scroll_to_item(chosen)


func _fill_cell(item: TreeItem, i: int, p: PlayerData) -> void:
	item.set_text_alignment(i, _alignment(i))
	var color := Color.TRANSPARENT
	match shown[i]:
		"name":
			item.set_text(i, p.display_name)
		"status":
			item.set_text(i, "   " + ("Watched" if Scouting.is_watched(_career.managed_club, p.id) \
					else PlayerWords.status(p)))
			color = BAD if not SquadLife.is_available(p) else Color.TRANSPARENT
		"change":
			var change := _number(p, "change")
			item.set_text(i, "%+d" % change if change != 0 else "")
			color = GOOD if change > 0 else BAD
		"form":
			item.set_text(i, "   " + PlayerWords.form(p))
			color = _mood_color(p.form)
		"morale":
			item.set_text(i, PlayerWords.morale(p))
			color = _mood_color(p.morale)
		"condition":
			item.set_text(i, "%d%%" % p.condition)
			color = BAD if p.condition < 80 else Color.TRANSPARENT
		"nature":
			item.set_text(i, "   " + Nature.name_of(p))
		"standing":
			item.set_text(i, "Captain" if p.id == _career.managed_club.captain \
					else DressingRoom.standing_text(_number(p, "standing")))
			color = GOOD if p.id == _career.managed_club.captain else Color.TRANSPARENT
		"learning":
			var teacher := DressingRoom.teacher_of(_career.managed_club, p)
			item.set_text(i, teacher.display_name.get_slice(" ", 1) if teacher != null else "")
		"position":
			item.set_text(i, p.position)
		"rating":
			item.set_text(i, Scouting.range_text(Scouting.rating(_career, p, _clubs.get(p.id))))
		"club":
			item.set_text(i, "   " + (_clubs[p.id].club_name if _clubs.has(p.id) else "Free agent"))
		"price" when _number(p, "price") == 0:
			item.set_text(i, "Free")
		"value", "wage", "price":
			item.set_text(i, PlayerMarket.money_text(_number(p, shown[i])))
		_:
			item.set_text(i, str(_number(p, shown[i])))
	if color != Color.TRANSPARENT:
		item.set_custom_color(i, color)


func _mood_color(level: int) -> Color:
	return GOOD if level >= 65 else (BAD if level < 35 else Color.TRANSPARENT)


## What a column sorts by, where that is a number.
func _number(p: PlayerData, column: String) -> int:
	match column:
		"position":
			return _POSITIONS.find(p.position)
		"age":
			return p.age
		"rating":
			var between := Scouting.rating(_career, p, _clubs.get(p.id))
			return between.x + between.y
		"change":
			return SquadRules.natural_rating(p) - p.season_start_rating \
					if p.season_start_rating > 0 else 0
		"condition":
			return p.condition
		"form":
			return p.form
		"morale":
			return p.morale
		"price":
			var home: ClubData = _clubs.get(p.id)
			return 0 if EarlyDeals.can_approach(_career, p, _career.managed_club, home) \
					else TransferRules.asking_price(_career, p, home)
		"value":
			return PlayerMarket.value(p, _career.season)
		"wage":
			return p.wage
		"contract":
			return p.contract_until
		"status":
			return maxi(p.injury_weeks, p.ban)
		"nature":
			return -Nature.of(p)
		"standing":
			return DressingRoom.standing(_career, _career.managed_club, p)
		"learning":
			return int(DressingRoom.teacher_of(_career.managed_club, p) != null)
	return 0


func _comes_before(a: PlayerData, b: PlayerData) -> bool:
	if _reversed:
		var swapped := a
		a = b
		b = swapped
	if _sort == "name":
		return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	if _sort == "club" and _clubs.get(a.id) != _clubs.get(b.id):
		return (_clubs[a.id].club_name if _clubs.has(a.id) else "") \
				< (_clubs[b.id].club_name if _clubs.has(b.id) else "")
	var x := _number(a, _sort)
	var y := _number(b, _sort)
	if x == y:
		return a.id < b.id
	return x < y if _sort in ["position", "age", "contract"] else x > y   # best first


func _alignment(i: int) -> HorizontalAlignment:
	return HORIZONTAL_ALIGNMENT_LEFT if COLUMNS[shown[i]][2] else HORIZONTAL_ALIGNMENT_RIGHT


func _on_title_clicked(i: int, _button: int) -> void:
	_reversed = _sort == shown[i] and not _reversed
	_sort = shown[i]
	_refill()


func _on_item_selected() -> void:
	if get_selected() == null or get_selected() == get_root():
		return   # the arrow keys can get to the hidden root of an empty list
	selected_id = get_selected().get_metadata(0)
	player_selected.emit(selected_id)
