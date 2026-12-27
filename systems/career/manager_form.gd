class_name ManagerForm
extends RefCounted
## ManagerForm — what somebody fills in to create their bainisteoir, as places in lists. It travels as
## a ManagerDecision, so nothing in it can be trusted until problem() says it is fine.

const AGES := Vector2i(25, 75)

var manager_name := ""
var home := ""               ## one of Bainisteoir.homes()
var background := ""         ## a key of Bainisteoir.BACKGROUNDS
var age := 40
var outfit := 0              ## a place in Bainisteoir.OUTFITS
var build := 0               ## a LookData.Build
var skin := 0                ## a place in Appearance.skin_colors()
var hair := 0                ## a LookData.Hair
var hair_color := 0          ## a place in Appearance.hair_colors()
var has_beard := false


func words() -> Array[String]:
	return [manager_name, home, background]


func numbers() -> Array[int]:
	return [age, outfit, build, skin, hair, hair_color, int(has_beard)]


## The form a decision carries, or null if it makes no sense.
static func from_decision(d: ManagerDecision) -> ManagerForm:
	if d.words.size() != 3 or d.numbers.size() != 7:
		return null
	var form := ManagerForm.new()
	form.manager_name = d.words[0]
	form.home = d.words[1]
	form.background = d.words[2]
	form.age = d.numbers[0]
	form.outfit = d.numbers[1]
	form.build = d.numbers[2]
	form.skin = d.numbers[3]
	form.hair = d.numbers[4]
	form.hair_color = d.numbers[5]
	form.has_beard = d.numbers[6] == 1
	return form if form._is_sensible() else null


## The form that describes a manager as they are now.
static func of(manager: ManagerData) -> ManagerForm:
	var form := ManagerForm.new()
	form.manager_name = manager.manager_name
	var profile := manager.profile
	if profile != null:
		form.home = profile.home
		form.background = profile.background
		form.age = profile.age
		form.outfit = profile.outfit
		form.build = profile.look.build
		form.skin = maxi(Appearance.skin_colors().find(profile.look.skin), 0)
		form.hair = profile.look.hair
		form.hair_color = maxi(Appearance.hair_colors().find(profile.look.hair_color), 0)
		form.has_beard = profile.look.has_beard
	return form


func look() -> LookData:
	var out := LookData.new()
	out.build = build as LookData.Build
	out.skin = Appearance.skin_colors()[skin]
	out.hair = hair as LookData.Hair
	out.hair_color = Appearance.hair_colors()[hair_color]
	out.has_beard = has_beard
	return out


func _is_sensible() -> bool:
	return manager_name.strip_edges().strip_escapes() != "" and home in Bainisteoir.homes() \
			and Bainisteoir.BACKGROUNDS.has(background) and age >= AGES.x and age <= AGES.y \
			and outfit in range(Bainisteoir.OUTFITS.size()) and build in range(LookData.Build.size()) \
			and skin in range(Appearance.skin_colors().size()) and hair in range(LookData.Hair.size()) \
			and hair_color in range(Appearance.hair_colors().size())
