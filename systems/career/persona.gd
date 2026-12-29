class_name Persona
extends RefCounted
## Persona — what kind of person somebody has turned out to be in a Player Career, from how they answer what
## happens to them. Each kind has a small advantage every week, and nobody has to choose one.

enum Kind { NONE, PROFESSIONAL, SHOWMAN, HEART }

## Name, how others put it, and what it does.
const KINDS: Array[Array] = [
	["", "", ""],
	["The professional", "First in, last out. You never have to be told anything twice.",
			"Managers trust you sooner, and you have a little more energy."],
	["The showman", "People who don't like football know who you are.",
			"Your name grows by itself, and sponsors pay a quarter more."],
	["The heart of the team", "Ask anybody at the club who they'd ring in trouble.",
			"Friendships grow faster, and your spirits stay high."],
]
## How much older answers count beside the newest.
const _FADES := 0.93
## Counted in hundredths, as whole numbers come back from a save exactly as they were.
const _ONE := 100.0
## What it takes to be known for something, and how clear of the rest it has to be.
const _ENOUGH := 12.0 * _ONE
const _CLEAR := 1.25

const SPONSORS := 1.25
const EXTRA_TRUST := 8          ## higher that trust settles
const _ENERGY := 2
const _FAME := 0.5
const _SPIRITS := 70
const FRIENDSHIP := 1.6


## Take in what somebody chose, as PlayerEvents changes. Only what was given counts, not what it cost.
## The weights make up for how often each comes up, so that random answers lead anywhere.
static func count(life: PlayerLifeData, changes: Dictionary) -> void:
	if life.persona.size() != Kind.size():
		life.persona.resize(Kind.size())
		life.persona.fill(0)
	for kind in life.persona.size():
		life.persona[kind] = roundi(life.persona[kind] * _FADES)
	for change: PlayerEvents.Change in changes:
		var amount := roundi(maxf(changes[change], 0.0) * _ONE)
		match change:
			PlayerEvents.Change.TRUST: life.persona[Kind.PROFESSIONAL] += amount
			PlayerEvents.Change.FORM: life.persona[Kind.PROFESSIONAL] += roundi(amount * 0.5)
			PlayerEvents.Change.FAME: life.persona[Kind.SHOWMAN] += roundi(amount * 1.32)
			PlayerEvents.Change.SQUAD: life.persona[Kind.HEART] += amount
			PlayerEvents.Change.MORALE, PlayerEvents.Change.FRIENDSHIP: life.persona[Kind.HEART] += roundi(amount * 0.33)


## What they are known as now.
static func of(life: PlayerLifeData) -> Kind:
	return life.known_as as Kind


static func after_week(career: Career, rng: RandomNumberGenerator) -> void:
	var life := career.player_life
	var p := career.controlled_player
	var now := _leading(life)
	if now != Kind.NONE and now != life.known_as:
		life.known_as = now
		Inbox.post(career, Inbox.NEWS, "%s, they call you" % KINDS[now][0],
				"%s It is how you deal with people that does it, and now it is what they expect.\n\n%s" % [
				KINDS[now][1], KINDS[now][2]], People.SUPPORTER)
	match of(life):
		Kind.PROFESSIONAL:
			p.condition = mini(p.condition + _ENERGY, 100)
		Kind.SHOWMAN:
			life.fame = mini(life.fame + PlayerLife.roll(_FAME, rng), 100)
		Kind.HEART:
			if p.morale < _SPIRITS:
				p.morale += 1


## The kind that stands out, or NONE while nothing does.
static func _leading(life: PlayerLifeData) -> Kind:
	var best := Kind.NONE
	var second := 0
	for kind: Kind in life.persona.size():
		if best == Kind.NONE or life.persona[kind] > life.persona[best]:
			second = life.persona[best] if best != Kind.NONE else 0
			best = kind
		else:
			second = maxi(second, life.persona[kind])
	if best == Kind.NONE or life.persona[best] < _ENOUGH or life.persona[best] < second * _CLEAR:
		return Kind.NONE
	return best
