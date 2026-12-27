class_name KitRules
extends RefCounted
## KitRules — who wears what in one match, so that the two teams, their goalkeepers and the
## referee can all be told apart. The home team always wears its home kit.

## Two jerseys closer than this (see kit_gap) look alike.
const CLASH := 0.2
## Two teams closer than this from head to toe (see outfit_gap) are hard to tell apart at
## match size, even when their jerseys differ.
const OUTFIT_CLASH := 0.3
## Team colours in the HUD must be at least this far apart.
const LABEL_CLASH := 0.16

## How much of a jersey is in the second colour, by KitData.Pattern.
const SECONDARY_SHARE: Array[float] = [0.05, 0.45, 0.45, 0.2, 0.2, 0.5, 0.25, 0.45, 0.35, 0.5]

# Kits for when a club's own two both clash.
const _SPARE: Array[Color] = [Appearance.WHITE, Appearance.NAVY, Appearance.GOLD, Appearance.RED]
# Goalkeeper and referee jerseys, favourites first. The bright ones are unlike anything a
# team wears; the rest are for when both teams are in bright colours.
const _KEEPER: Array[Color] = [
	Color8(255, 206, 32), Color8(255, 122, 196), Color8(72, 232, 216), Color8(255, 134, 40),
	Color8(186, 240, 64), Color8(150, 92, 226), Color8(150, 152, 164),
	Color8(24, 40, 110), Color8(96, 16, 36), Color8(16, 84, 60), Color8(244, 244, 248)]
const _REFEREE: Array[Color] = [
	Color8(51, 51, 64), Color8(150, 236, 90), Color8(244, 116, 170), Color8(120, 214, 236),
	Color8(255, 226, 70), Color8(236, 236, 242), Color8(120, 60, 170),
	Color8(236, 110, 30), Color8(16, 120, 130), Color8(110, 20, 44)]

var home: KitData
var away: KitData
var home_keeper: KitData
var away_keeper: KitData
var referee: KitData
## Colours for each team in the HUD: like their kits, but light enough to read.
var home_label: Color
var away_label: Color


static func choose(home_club: ClubData, away_club: ClubData) -> KitRules:
	var kits := KitRules.new()
	kits.home = Appearance.home_kit_of(home_club)
	kits.away = _away_choice(kits.home, away_club)
	kits.home_keeper = _keeper_kit([kits.home, kits.away])
	kits.away_keeper = _keeper_kit([kits.home, kits.away, kits.home_keeper])
	var players: Array[KitData] = [kits.home, kits.away, kits.home_keeper, kits.away_keeper]
	kits.referee = _plain(_standout(_REFEREE, players))
	kits.referee.shorts = _REFEREE[0]
	kits._choose_labels()
	return kits


## The away team's own kit, their second one, or a spare: the first that can't be mistaken for
## `against`, or else the one most unlike it.
static func _away_choice(against: KitData, club: ClubData) -> KitData:
	var options: Array[KitData] = [Appearance.home_kit_of(club), Appearance.away_kit_of(club)]
	for color in _SPARE:
		options.append(_plain(color))
	var best := options[0]
	var best_gap := -1.0
	for kit in options:
		if kit_gap(against, kit) < CLASH:
			continue
		var gap := outfit_gap(against, kit)
		if gap >= OUTFIT_CLASH:
			return kit
		if gap > best_gap:
			best = kit
			best_gap = gap
	return best


## How different two teams look from head to toe, 0 = the same: jersey against jersey, shorts
## against shorts and socks against socks, by roughly how much of a player each covers.
static func outfit_gap(a: KitData, b: KitData) -> float:
	return 0.6 * _jersey_gap(a, b, _hue_gap) + 0.28 * _hue_gap(a.shorts, b.shorts) \
			+ 0.12 * _hue_gap(a.socks, b.socks)


## How different two jerseys look, 0 = the same. Both kits' colours are matched up as well as
## they can be, in proportion, so white with blue hoops is close to blue with white hoops.
static func kit_gap(a: KitData, b: KitData) -> float:
	return _jersey_gap(a, b, color_gap)


static func _jersey_gap(a: KitData, b: KitData, gap: Callable) -> float:
	var a2 := SECONDARY_SHARE[a.pattern]
	var b2 := SECONDARY_SHARE[b.pattern]
	var pp: float = gap.call(a.primary, b.primary)
	var ps: float = gap.call(a.primary, b.secondary)
	var sp: float = gap.call(a.secondary, b.primary)
	var ss: float = gap.call(a.secondary, b.secondary)
	var best := INF
	# The best match is at one end or the other of how much main colour is paired up.
	for both: float in [maxf(0.0, 1.0 - a2 - b2), minf(1.0 - a2, 1.0 - b2)]:
		best = minf(best, both * pp + (1.0 - a2 - both) * ps + (1.0 - b2 - both) * sp + (a2 + b2 - 1.0 + both) * ss)
	return best


## How different two colours look, in OKLab. Red against green counts for half, because one
## man in twelve can't rely on it.
static func color_gap(a: Color, b: Color) -> float:
	var d := _oklab(a) - _oklab(b)
	return Vector3(d.x, d.y * 0.5, d.z).length()


## Like color_gap, but hue counts for more and shade for less, as it does for small figures
## seen side by side: red and blue are far apart, navy and sky blue are not.
static func _hue_gap(a: Color, b: Color) -> float:
	var d := _oklab(a) - _oklab(b)
	return Vector3(d.x, d.y, d.z * 1.75).length()


static func _oklab(color: Color) -> Vector3:
	var c := color.srgb_to_linear()
	var l := pow(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b, 1.0 / 3.0)
	var m := pow(0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b, 1.0 / 3.0)
	var s := pow(0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b, 1.0 / 3.0)
	return Vector3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


## What a team's keeper wears when only that team is shown.
static func keeper_kit(outfield: KitData) -> KitData:
	return _keeper_kit([outfield])


static func _plain(color: Color) -> KitData:
	return Appearance.make_kit(KitData.Pattern.PLAIN, color, color.darkened(0.5), color, color)


static func _keeper_kit(others: Array[KitData]) -> KitData:
	var kit := _plain(_standout(_KEEPER, others))
	kit.shorts = Appearance.BLACK
	return kit


## The first colour from `options` unlike every kit in `others`, or else the most unlike.
static func _standout(options: Array[Color], others: Array[KitData]) -> Color:
	var best := options[0]
	var best_gap := 0.0
	for color in options:
		var gap := _nearest(_plain(color), others)
		if gap > best_gap:
			best = color
			best_gap = gap
		if gap >= CLASH:
			break
	return best


static func _nearest(kit: KitData, others: Array[KitData]) -> float:
	var nearest := INF
	for other in others:
		nearest = minf(nearest, kit_gap(kit, other))
	return nearest


## The main colours if they can be told apart once lightened, or else a second colour.
func _choose_labels() -> void:
	for pair: Array in [[home.primary, away.primary], [home.primary, away.secondary],
			[home.secondary, away.primary], [home.secondary, away.secondary]]:
		home_label = _readable(pair[0])
		away_label = _readable(pair[1])
		if color_gap(home_label, away_label) >= LABEL_CLASH:
			return
	home_label = _readable(Appearance.ROYAL)
	away_label = _readable(Appearance.GOLD)


static func _readable(color: Color) -> Color:
	var out := color
	while _oklab(out).x < 0.68:
		if out.v < 1.0:
			out.v += 0.05
		else:
			out = out.lerp(Color.WHITE, 0.08)   # as strong as it gets, so make it paler
	return out
