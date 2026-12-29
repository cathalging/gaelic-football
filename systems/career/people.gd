class_name People
extends RefCounted
## People — everyone around a career who doesn't play: chairpersons, coaches, doctors, reporters. They
## are worked out from the career's seed and never stored, so the same job at the same club always has
## the same person in it.

## A job at a club, and what it is called. CHAIR is of a county's board or a professional club's.
const CHAIR := "Chairperson"
const MANAGER := "Manager"          ## of a club that no person runs
const ASSISTANT := "Assistant manager"
const COACH := "Coach"
const PHYSIO := "Physio"
const PSYCHOLOGIST := "Sports psychologist"
const SCOUT := "Head scout"
const ACADEMY := "Head of youth"
const SECRETARY := "Secretary"
const SUPPORTER := "Supporters' club"
## Not at a club.
const GAMES := "Games office"
const PAPER := "The Midweek Gael"

const _WOMEN: Array[String] = ["Aoife", "Niamh", "Gráinne", "Sinéad", "Ciara", "Orla", "Róisín", "Deirdre",
		"Eimear", "Caoimhe", "Fionnuala", "Maeve", "Bríd", "Siobhán", "Áine", "Nuala", "Clodagh", "Marian"]


## Who has a job. `job` can be anything, and `club` null for somebody outside the clubs.
static func name_of(career: Career, job: String, club: ClubData = null) -> String:
	var rng := RandomNumberGenerator.new()
	var of := [career.career_seed, job, club.id if club != null else 0, "people"]
	if job == MANAGER and club != null and club.manager_terms > 0:
		of.append(club.manager_terms)   # somebody else has the job by now
	rng.seed = hash(of)
	var country := club.country if club != null else "Ireland"
	var full := PlayerFactory.make_name(country, rng)
	if country == "Ireland" and rng.randf() < 0.45:
		full = "%s %s" % [_WOMEN[rng.randi_range(0, _WOMEN.size() - 1)], full.get_slice(" ", 1)]
	return full


## What somebody looks like, from their name alone.
static func look_of(full_name: String) -> LookData:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("person " + full_name)
	var look := Appearance.make_look(rng)
	if full_name.get_slice(" ", 0) in _WOMEN:
		look.has_beard = false
		if look.hair in [LookData.Hair.BALD, LookData.Hair.CROPPED, LookData.Hair.QUIFF]:
			look.hair = LookData.Hair.LONG if rng.randf() < 0.6 else LookData.Hair.BUN
	return look


## What somebody wears to work. `club` is null for somebody outside the clubs.
static func clothes_of(full_name: String, club: ClubData = null) -> KitData:
	if club != null:
		return Bainisteoir.outfit_kit(0, club)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("clothes " + full_name)
	var top: Color = [Appearance.NAVY, Appearance.SILVER, Appearance.TEAL, Appearance.MAROON, Appearance.WHITE,
			Appearance.PURPLE][rng.randi_range(0, 5)]
	return Appearance.make_kit(KitData.Pattern.PLAIN, top, Appearance.BLACK, Appearance.BLACK, Appearance.BLACK)
