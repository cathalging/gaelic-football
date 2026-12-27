class_name PlayerForm
extends RefCounted
## PlayerForm — what somebody fills in to create a player, as places in lists. It can be sent to
## the computer that hosts a career, which makes the player from it: so nobody can join with
## anything but an ordinary beginner.

const _LONGEST := 40

var first_name := ""
var surname := ""
var nationality := ""        ## a key of PlayerFactory.NAMES
var province := ""           ## one of SeriesRules.PROVINCES, or "" outside Ireland
var position := 0            ## a place in PlayerCareerFactory.POSITIONS
var kind := 0                ## a place in PlayerCareerFactory.KINDS for the position
var build := 0               ## a LookData.Build
var skin := 0                ## a place in Appearance.skin_colors()
var hair := 0                ## a LookData.Hair
var hair_color := 0          ## a place in Appearance.hair_colors()
var has_beard := false
var foot := 0                ## a PlayerData.Foot


func has_name() -> bool:
	return PlayerCareerFactory.tidy_name(first_name) != "" and PlayerCareerFactory.tidy_name(surname) != ""


func look() -> LookData:
	var out := LookData.new()
	out.build = build as LookData.Build
	out.skin = Appearance.skin_colors()[skin]
	out.hair = hair as LookData.Hair
	out.hair_color = Appearance.hair_colors()[hair_color]
	out.has_beard = has_beard
	return out


func make() -> PlayerData:
	var p := PlayerCareerFactory.new_player(first_name, surname, nationality,
			PlayerCareerFactory.POSITIONS[position], kind, look())
	p.foot = foot as PlayerData.Foot
	return p


func to_data() -> Dictionary:
	return {"names": [first_name, surname, nationality, province],
			"choices": [position, kind, build, skin, hair, hair_color, int(has_beard), foot]}


## The form in a message, or null if it makes no sense.
static func from_data(data: Dictionary) -> PlayerForm:
	var names: Variant = data.get("names")
	var choices: Variant = data.get("choices")
	if not names is Array or names.size() != 4 or not choices is Array or choices.size() != 8 \
			or names.any(func(n: Variant) -> bool: return not n is String) \
			or choices.any(func(n: Variant) -> bool: return not (n is float or n is int)):
		return null
	var form := PlayerForm.new()
	form.first_name = _clean(names[0])
	form.surname = _clean(names[1])
	form.nationality = names[2]
	form.province = names[3]
	if not form.has_name() or not PlayerFactory.NAMES.has(form.nationality) \
			or (form.province != "" and form.province not in SeriesRules.PROVINCES):
		return null
	var most: Array[int] = [PlayerCareerFactory.POSITIONS.size(), 0, LookData.Build.size(),
			Appearance.skin_colors().size(), LookData.Hair.size(), Appearance.hair_colors().size(), 2, PlayerData.Foot.size()]
	for i in choices.size():
		if i == 1:   # there is a position by now to count its kinds
			most[1] = PlayerCareerFactory.KINDS[PlayerCareerFactory.POSITIONS[int(choices[0])]].size()
		if int(choices[i]) < 0 or int(choices[i]) >= most[i]:
			return null
	form.position = int(choices[0])
	form.kind = int(choices[1])
	form.build = int(choices[2])
	form.skin = int(choices[3])
	form.hair = int(choices[4])
	form.hair_color = int(choices[5])
	form.has_beard = int(choices[6]) == 1
	form.foot = int(choices[7])
	return form


static func _clean(name: String) -> String:
	return name.left(_LONGEST).strip_escapes()
