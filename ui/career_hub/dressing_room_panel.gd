extends VBoxContainer
## The people in the squad: who the others look up to, who is captain, what each is like, and which young
## players learn from which older ones.

signal captain_picked(player_id: int)
signal teacher_picked(pupil_id: int, teacher_id: int)

const NOBODY := "Nobody"

var _career: Career = null
var _chosen_id := 0
var _teachers: Array[int] = []   # by place in the list, from 1


func show_career(career: Career) -> void:
	_career = career
	var club := career.managed_club
	_show_captain(club)
	%Mood.text = "The mood in the squad: %s. When nothing else happens it settles at %d out of 100." % [
			PlayerWords.mood_text(_mood(club)).to_lower(), SquadLife.morale_settles(career, club)]
	%Leaders.text = "They take their lead from %s. What you say to one of them, the others hear about." \
			% Managers.names_text(DressingRoom.leaders(career, club).map(
			func(p: PlayerData) -> String: return p.display_name))
	%Pairs.text = "%d of %d young players learning from somebody" % [DressingRoom.pupils(club).size(), DressingRoom.MOST_PAIRS]
	%Rows.text = FallingOut.summary(club)
	%Rows.visible = %Rows.text != ""
	%Players.show_players(DressingRoom.by_standing(career, club), career)


func _show_captain(club: ClubData) -> void:
	var captain := DressingRoom.captain(club)
	%Portrait.visible = captain != null
	if captain == null:
		%Captain.text = "No captain"
		%CaptainHelp.text = "Pick somebody from the list. The higher they stand with the others, the better."
		return
	%Portrait.show_look(Appearance.look_of(captain), Appearance.home_kit_of(club))
	%Captain.text = "Captain: %s" % captain.display_name
	%CaptainHelp.text = DressingRoom.captain_text(DressingRoom.suits(_career, club, captain))
	if DressingRoom.captain_place(club) == -1:
		%CaptainHelp.text = "Not in the team at the moment, so it makes no difference who is captain."


func _mood(club: ClubData) -> int:
	var sum := 0
	for p in club.squad:
		sum += p.morale
	return roundi(float(sum) / club.squad.size())


func _on_player_selected(player_id: int) -> void:
	_chosen_id = player_id
	var club := _career.managed_club
	var place := DecisionRules.place_of(club, player_id)
	%Chosen.visible = place != -1
	if place == -1:
		return
	var p := club.squad[place]
	%Name.text = "%s: %s" % [p.display_name, Nature.name_of(p).to_lower()]
	%Nature.text = " ".join([Nature.about(p), FallingOut.about(club, p)]).strip_edges()
	var is_captain := club.captain == p.id
	%MakeCaptain.text = "Take the captaincy away" if is_captain else "Make captain"
	%CaptainNote.text = "They would be hurt by it: morale %d." % DressingRoom.OLD_CAPTAIN if is_captain \
			else DressingRoom.captain_text(DressingRoom.suits(_career, club, p))
	_show_teachers(club, p)


func _show_teachers(club: ClubData, p: PlayerData) -> void:
	var teacher := DressingRoom.teacher_of(club, p)
	%Learning.visible = p.age <= DressingRoom.PUPIL_AGE
	%Teacher.clear()
	_teachers = [0]
	%Teacher.add_item(NOBODY)
	for other in DressingRoom.teachers_for(club, p):
		%Teacher.add_item("%s (%s)" % [other.display_name, DressingRoom.lesson(other)])
		_teachers.append(other.id)
		if other == teacher:
			%Teacher.select(_teachers.size() - 1)
	var problem := DressingRoom.problem(club, p)
	%Teacher.disabled = problem != "" and teacher == null
	%TeacherNote.text = problem if %Teacher.disabled \
			else "Improves half as fast again at what their teacher does best, in brackets, and a little faster at the rest." if teacher == null \
			else "Improves half as fast again at %s, and a little faster at the rest." % DressingRoom.lesson(teacher)


## The keyboard starts on the list. Call when the panel comes into view.
func focus_first() -> void:
	%Players.grab_focus()


func _on_make_captain_pressed() -> void:
	captain_picked.emit(0 if _career.managed_club.captain == _chosen_id else _chosen_id)


func _on_teacher_selected(index: int) -> void:
	teacher_picked.emit(_chosen_id, _teachers[index])
