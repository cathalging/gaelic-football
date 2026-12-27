class_name PlayerBelongings
extends RefCounted
## PlayerBelongings — what the person's own player can spend their money on in a Player Career.
## Each is bought once, kept for good, and does a little every week.
##
## Saves hold places in this list, so only ever add to the end of it.

enum Thing { CAR, FLAT, GYM, VIDEO_ROOM, FAMILY_HOME, CAFE, PITCH, SEA_HOUSE, ACADEMY }

const NAMES: Array[String] = ["A decent car", "A flat by the training ground", "A gym at home",
		"A video room", "A house for your family", "A café in town", "A pitch for your home club",
		"A house by the sea", "An academy in your name"]
const HELP: Array[String] = [
	"No more buses. A little more energy.",
	"Ten more minutes in bed. More energy.",
	"You improve a little faster.",
	"You see what went wrong. Form recovers sooner.",
	"Your spirits never sink too low.",
	"It earns about €2,500 a week.",
	"Where you started. People forget you more slowly.",
	"Somewhere to switch off. It lifts your spirits.",
	"Your name will always mean something.",
]
const PRICES: Array[int] = [15_000, 60_000, 90_000, 150_000, 350_000, 450_000, 900_000, 1_500_000, 5_000_000]

const _ENERGY: Dictionary[Thing, int] = {Thing.CAR: 1, Thing.FLAT: 2}
const _GYM_RATE := 1.05
const _FORM_BACK_TO := 50
const _LOWEST_SPIRITS := 45
const _CAFE_EARNS := 2500
const _PITCH_FADES := 0.6
const _SEA_SPIRITS := 75
const _LOWEST_FAME := 60


static func has(life: PlayerLifeData, thing: Thing) -> bool:
	return thing in life.owned


static func can_buy(life: PlayerLifeData, thing: int) -> bool:
	return thing >= 0 and thing < PRICES.size() and thing not in life.owned and life.savings >= PRICES[thing]


static func buy(life: PlayerLifeData, thing: int) -> bool:
	if not can_buy(life, thing):
		return false
	life.savings -= PRICES[thing]
	life.owned.append(thing)
	return true


## What they bring in each week.
static func income(life: PlayerLifeData) -> int:
	return _CAFE_EARNS if has(life, Thing.CAFE) else 0


## How much faster they improve.
static func training_rate(life: PlayerLifeData) -> float:
	return _GYM_RATE if has(life, Thing.GYM) else 1.0


## How fast they are forgotten, next to anyone else.
static func fame_fades(life: PlayerLifeData) -> float:
	return _PITCH_FADES if has(life, Thing.PITCH) else 1.0


static func after_week(career: Career) -> void:
	var p := career.controlled_player
	var life := career.player_life
	for thing: Thing in _ENERGY:
		if has(life, thing):
			p.condition = mini(p.condition + _ENERGY[thing], 100)
	if has(life, Thing.VIDEO_ROOM) and p.form < _FORM_BACK_TO:
		p.form = mini(p.form + 2, _FORM_BACK_TO)
	if has(life, Thing.SEA_HOUSE) and p.morale < _SEA_SPIRITS:
		p.morale += 1
	if has(life, Thing.FAMILY_HOME):
		p.morale = maxi(p.morale, _LOWEST_SPIRITS)
	if has(life, Thing.ACADEMY):
		life.fame = maxi(life.fame, _LOWEST_FAME)
