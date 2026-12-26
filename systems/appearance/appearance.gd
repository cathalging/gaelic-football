class_name Appearance
extends RefCounted
## Appearance — makes up what players and clubs look like. Every design is invented; counties
## keep their traditional colours, but not their crests, sponsors or real jerseys.
##
## Career code calls assign() once a club has its squad, and the result is saved with the
## club. Anyone never given a look still gets the same one every time, from their name.

const SQUAD_SIZE := 15

const WHITE  := Color8(240, 240, 244)
const BLACK  := Color8(34, 34, 42)
const NAVY   := Color8(32, 44, 98)
const ROYAL  := Color8(44, 88, 204)
const SKY    := Color8(112, 184, 238)
const TEAL   := Color8(18, 140, 150)
const RED    := Color8(208, 40, 44)
const MAROON := Color8(118, 24, 48)
const ORANGE := Color8(240, 122, 28)
const GOLD   := Color8(250, 192, 36)
const GREEN  := Color8(12, 92, 52)
const PURPLE := Color8(104, 56, 160)
const SILVER := Color8(176, 180, 192)
const KIT_COLORS: Array[Color] = [
	WHITE, BLACK, NAVY, ROYAL, SKY, TEAL, RED, MAROON, ORANGE, GOLD, GREEN, PURPLE]

## The sides Quick Play picks from: made-up name, pattern, main colour, second colour, shorts, socks.
## The first two are the match scene's own default.
const EXHIBITION_SIDES: Array[Array] = [
	["Glenvarra", KitData.Pattern.PLAIN, ROYAL, WHITE, WHITE, ROYAL],
	["Rathmullock", KitData.Pattern.BAND, RED, WHITE, WHITE, RED],
	["Ballykeen", KitData.Pattern.HOOPS, GREEN, WHITE, WHITE, GREEN],
	["Tobernash", KitData.Pattern.SASH, WHITE, BLACK, BLACK, WHITE],
	["Dunlarkin", KitData.Pattern.STRIPES, BLACK, GOLD, BLACK, GOLD],
	["Carrowbeg", KitData.Pattern.YOKE, MAROON, SKY, WHITE, MAROON],
	["Knockfinn", KitData.Pattern.HALVES, ORANGE, NAVY, NAVY, ORANGE],
	["Inishdara", KitData.Pattern.CHEVRON, SKY, NAVY, NAVY, SKY],
	["Kilbrack", KitData.Pattern.SLEEVES, GOLD, PURPLE, PURPLE, GOLD],
	["Moyderry", KitData.Pattern.QUARTERS, WHITE, RED, WHITE, RED],
	["Cloonagh", KitData.Pattern.HOOPS, NAVY, GOLD, NAVY, NAVY],
	["Ardcullen", KitData.Pattern.STRIPES, TEAL, WHITE, WHITE, TEAL],
]

## Kits for the counties, by club name: pattern, main colour, second colour, shorts. The
## socks are the main colour.
const COUNTY_KITS := {
	"Kerry": [KitData.Pattern.BAND, GREEN, GOLD, WHITE],
	"Donegal": [KitData.Pattern.YOKE, GOLD, GREEN, GREEN],
	"Mayo": [KitData.Pattern.YOKE, GREEN, RED, WHITE],
	"Galway": [KitData.Pattern.PLAIN, MAROON, WHITE, WHITE],
	"Armagh": [KitData.Pattern.CHEVRON, ORANGE, WHITE, WHITE],
	"Roscommon": [KitData.Pattern.SLEEVES, GOLD, ROYAL, ROYAL],
	"Cork": [KitData.Pattern.PLAIN, RED, WHITE, WHITE],
	"Meath": [KitData.Pattern.PLAIN, GREEN, GOLD, WHITE],
	"Dublin": [KitData.Pattern.SLEEVES, SKY, NAVY, NAVY],
	"Tyrone": [KitData.Pattern.CHEVRON, WHITE, RED, RED],
	"Derry": [KitData.Pattern.BAND, WHITE, RED, WHITE],
	"Monaghan": [KitData.Pattern.SLEEVES, WHITE, ROYAL, ROYAL],
	"Louth": [KitData.Pattern.SASH, RED, WHITE, WHITE],
	"Down": [KitData.Pattern.SLEEVES, RED, BLACK, BLACK],
	"Cavan": [KitData.Pattern.PLAIN, ROYAL, WHITE, WHITE],
	"Wexford": [KitData.Pattern.YOKE, GOLD, PURPLE, PURPLE],
	"Kildare": [KitData.Pattern.PLAIN, WHITE, SILVER, WHITE],
	"Westmeath": [KitData.Pattern.BAND, MAROON, WHITE, WHITE],
	"Offaly": [KitData.Pattern.HOOPS, GREEN, GOLD, WHITE],
	"Laois": [KitData.Pattern.BAND, ROYAL, WHITE, WHITE],
	"Clare": [KitData.Pattern.BAND, GOLD, ROYAL, ROYAL],
	"Sligo": [KitData.Pattern.SASH, BLACK, WHITE, BLACK],
	"Longford": [KitData.Pattern.CHEVRON, ROYAL, GOLD, ROYAL],
	"Carlow": [KitData.Pattern.STRIPES, RED, GOLD, GREEN],
	"Fermanagh": [KitData.Pattern.SLEEVES, GREEN, WHITE, WHITE],
	"Limerick": [KitData.Pattern.PLAIN, GREEN, WHITE, WHITE],
	"Antrim": [KitData.Pattern.PLAIN, GOLD, WHITE, WHITE],
	"Wicklow": [KitData.Pattern.HALVES, ROYAL, GOLD, ROYAL],
	"Tipperary": [KitData.Pattern.BAND, ROYAL, GOLD, WHITE],
	"Leitrim": [KitData.Pattern.SASH, GREEN, GOLD, GREEN],
	"London": [KitData.Pattern.CHEVRON, GREEN, WHITE, WHITE],
	"Waterford": [KitData.Pattern.HOOPS, WHITE, ROYAL, WHITE],
}

# Skin tones, each with how common it is and whether the hair that goes with it is dark.
const _SKINS: Array[Array] = [
	[Color8(240, 184, 150), 30, false], [Color8(226, 160, 118), 34, false],
	[Color8(208, 146, 100), 12, false], [Color8(178, 118, 76), 6, true],
	[Color8(134, 84, 54), 6, true], [Color8(94, 58, 40), 6, true],
]
const _HAIR_COLORS: Array[Array] = [
	[Color8(84, 52, 34), 34], [Color8(44, 32, 32), 22], [Color8(130, 86, 48), 16],
	[Color8(208, 162, 80), 13], [Color8(186, 82, 34), 12], [Color8(236, 222, 176), 3],
]
const _DARK_HAIR: Array[Array] = [[Color8(38, 30, 32), 80], [Color8(64, 42, 32), 20]]
const _HAIR_STYLES: Array[Array] = [
	[LookData.Hair.BALD, 7], [LookData.Hair.CROPPED, 22], [LookData.Hair.SHORT, 32],
	[LookData.Hair.CURLY, 13], [LookData.Hair.LONG, 9], [LookData.Hair.QUIFF, 12], [LookData.Hair.BUN, 5],
]
const _BUILDS: Array[Array] = [[LookData.Build.LEAN, 30], [LookData.Build.STANDARD, 42], [LookData.Build.STOCKY, 28]]
const _PATTERNS: Array[Array] = [
	[KitData.Pattern.PLAIN, 14], [KitData.Pattern.HOOPS, 14], [KitData.Pattern.STRIPES, 11],
	[KitData.Pattern.SASH, 11], [KitData.Pattern.CHEVRON, 9], [KitData.Pattern.HALVES, 6],
	[KitData.Pattern.BAND, 12], [KitData.Pattern.YOKE, 9], [KitData.Pattern.SLEEVES, 9],
	[KitData.Pattern.QUARTERS, 5],
]
const _BOOTS: Array[Array] = [
	[Color8(48, 48, 60), 45], [Color8(232, 232, 240), 20], [Color8(224, 60, 56), 10],
	[Color8(60, 120, 230), 10], [Color8(214, 232, 60), 10], [Color8(244, 120, 176), 5],
]
const _GLOVES: Array[Array] = [[Color8(48, 48, 60), 40], [Color8(236, 236, 242), 40], [Color8(214, 60, 56), 20]]


## Give `club` its kits and everyone in its squad a look. Leaves alone anything already
## set, so it can be called again when players join. Takes one number from `rng`.
static func assign(club: ClubData, rng: RandomNumberGenerator) -> void:
	var own := assign_kits(club, rng)
	for player in club.squad:
		if player != null and player.look == null:
			player.look = make_look(own)


## Give `club` its kits, unless it has them. Takes one number from `rng`, and returns the
## generator it used so that assign() can carry on with it.
static func assign_kits(club: ClubData, rng: RandomNumberGenerator) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = rng.randi()
	if club.home_kit == null:
		club.home_kit = _home_kit(club, own)
	if club.away_kit == null:
		club.away_kit = _away_kit(club.home_kit, own)
	return own


## The player's own look, or the one that goes with their name if they were never given one.
static func look_of(player: PlayerData) -> LookData:
	if player.look != null:
		return player.look
	return make_look(_seeded("look " + player.display_name))


## The club's own kit for home games, or the one that goes with its name.
static func home_kit_of(club: ClubData) -> KitData:
	return club.home_kit if club.home_kit != null else _home_kit(club, _seeded("kit " + club.club_name))


## The club's own second kit, or one that goes with its name and home kit.
static func away_kit_of(club: ClubData) -> KitData:
	if club.away_kit != null:
		return club.away_kit
	return _away_kit(home_kit_of(club), _seeded("away " + club.club_name))


## The skin colours players have, lightest first.
static func skin_colors() -> Array[Color]:
	return _colors_in(_SKINS)


## The hair colours players have.
static func hair_colors() -> Array[Color]:
	return _colors_in(_HAIR_COLORS + _DARK_HAIR)


static func _colors_in(table: Array[Array]) -> Array[Color]:
	var out: Array[Color] = []
	for row in table:
		out.append(row[0])
	return out


static func make_look(rng: RandomNumberGenerator) -> LookData:
	var look := LookData.new()
	var skin := _pick(_SKINS, rng)
	look.skin       = skin[0]
	look.hair_color = _pick(_DARK_HAIR if skin[2] else _HAIR_COLORS, rng)[0]
	look.hair       = _pick(_HAIR_STYLES, rng)[0]
	look.has_beard  = rng.randf() < (0.6 if look.hair == LookData.Hair.BALD else 0.25)
	look.build      = _pick(_BUILDS, rng)[0]
	look.height     = 1.0 + rng.randi_range(-4, 4) / 64.0   # exact in binary, so it saves exactly
	look.boots      = _pick(_BOOTS, rng)[0]
	look.has_gloves = rng.randf() < 0.45
	look.gloves     = _pick(_GLOVES, rng)[0]
	return look


## One of the made-up sides for a match outside a career. `index` always gives the same
## name, colours and players.
static func exhibition_club(index: int) -> ClubData:
	var club := ClubData.new()
	var design := EXHIBITION_SIDES[index]
	club.club_name = design[0]
	club.home_kit = make_kit(design[1], design[2], design[3], design[4], design[5])
	for i in SQUAD_SIZE:
		var player := PlayerData.new()
		player.position = "GK" if i == 0 else ("DEF" if i <= 6 else ("MID" if i <= 8 else "FWD"))
		player.display_name = "No. %d" % (i + 1)
		club.squad.append(player)
	assign(club, _seeded("exhibition %d" % index))
	return club


static func make_kit(pattern: KitData.Pattern, primary: Color, secondary: Color, shorts: Color, socks: Color) -> KitData:
	var kit := KitData.new()
	kit.pattern   = pattern
	kit.primary   = primary
	kit.secondary = secondary
	kit.shorts    = shorts
	kit.socks     = socks
	return kit


static func _home_kit(club: ClubData, rng: RandomNumberGenerator) -> KitData:
	if club.is_county and COUNTY_KITS.has(club.club_name):
		var design: Array = COUNTY_KITS[club.club_name]
		return make_kit(design[0], design[1], design[2], design[3], design[1])
	var primary: Color = KIT_COLORS[rng.randi() % KIT_COLORS.size()]
	var secondary := _color_unlike(primary, rng)
	var shorts: Color = [WHITE, primary, secondary][rng.randi() % 3]
	var socks: Color = [primary, secondary][rng.randi() % 2]
	return make_kit(_pick(_PATTERNS, rng)[0], primary, secondary, shorts, socks)


## A plainer kit in other colours, light if the home kit is dark and dark if it is light.
static func _away_kit(home: KitData, rng: RandomNumberGenerator) -> KitData:
	var options: Array[Color] = KIT_COLORS.duplicate()
	options.sort_custom(func(a: Color, b: Color) -> bool:
		return KitRules.color_gap(a, home.primary) > KitRules.color_gap(b, home.primary))
	var primary := options[rng.randi() % 4]
	var trim := home.primary if KitRules.color_gap(primary, home.primary) > KitRules.CLASH else _color_unlike(primary, rng)
	var pattern: KitData.Pattern = [KitData.Pattern.PLAIN, KitData.Pattern.BAND, KitData.Pattern.SASH][rng.randi() % 3]
	return make_kit(pattern, primary, trim, [primary, trim][rng.randi() % 2], primary)


static func _color_unlike(color: Color, rng: RandomNumberGenerator) -> Color:
	var options := KIT_COLORS.filter(func(c: Color) -> bool: return KitRules.color_gap(c, color) > KitRules.CLASH)
	return options[rng.randi() % options.size()]


## One row of a table whose second column is how common the row is.
static func _pick(table: Array[Array], rng: RandomNumberGenerator) -> Array:
	var total := 0
	for row in table:
		total += row[1]
	var at := rng.randi() % total
	for row in table:
		at -= row[1]
		if at < 0:
			return row
	return table[-1]


static func _seeded(key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	return rng
