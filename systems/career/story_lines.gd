class_name StoryLines
extends RefCounted
## StoryLines — longer stories around the game in a Player Career: something that starts with one message, and
## comes back weeks later depending on what was said. One goes on at a time, and each happens once in a career.
##
## To add one, add a row to STORIES. Its steps are tried by tests/story_lines_test_cli.gd.

const _T := PlayerEvents.Change.TRUST
const _M := PlayerEvents.Change.MORALE
const _F := PlayerEvents.Change.FAME
const _E := PlayerEvents.Change.ENERGY
const _FORM := PlayerEvents.Change.FORM
const _MONEY := PlayerEvents.Change.MONEY
const _FRIEND := PlayerEvents.Change.FRIENDSHIP
const _SQUAD := PlayerEvents.Change.SQUAD
const _POTENTIAL := PlayerEvents.Change.POTENTIAL

## Chance that one starts in a week when none is going on.
const _STARTS := 0.09
const _WEEKS_TO_ANSWER := 2
const END := -1
## Those that go on when the player changes club.
const _ANYWHERE: Array[String] = ["film", "pitch", "ankle"]

## Name, when it can start (see PlayerEvents.can_happen), who it is about ("friend", "rival", "veteran" or ""), and the
## steps. A step is a title, a text, who writes (see PlayerEvents.FROM), and the answers: what it says, what it
## changes, what came of it, the step that follows (or END), the weeks until then, and at an end what to remember
## it by, if anything. "{them}" is who it is about, and "{club}" the player's club.
const STORIES: Array[Array] = [
	["film", "known", "", [
		["A film about you", "We make films about people in sport, and we would like to follow you for a few months. The good days and the bad ones.", "Film director", [
			["Let them in", {_F: 4, _T: -2}, "There is a camera in your kitchen by Tuesday.", 1, 5],
			["Only at matches", {_F: 1}, "They will take what they can get.", 2, 7],
			["No cameras", {_T: 2, _M: 1}, "They found a cyclist instead.", END, 0]]],
		["The camera in the dressing room", "We have your training, your dinners and your dog. What we don't have is the dressing room. Could you get us in?", "Film director", [
			["Ask the others first", {_SQUAD: 3, _E: -2}, "They voted. It was close, and there were conditions about the showers.", 2, 6],
			["Just bring them in", {_F: 5, _SQUAD: -5, _T: -5}, "Nobody spoke for ten minutes. That is in the film.", 3, 6],
			["That door stays shut", {_T: 4, _SQUAD: 2}, "The director sighed. Somebody left a coffee at your peg.", 2, 6]]],
		["The film is finished", "It is the best thing we have made. The first showing is on Thursday. Will you bring somebody?", "Film director", [
			["Bring the whole team", {_SQUAD: 6, _F: 5, _MONEY: -1}, "They cheered every time one of them was on the screen.", END, 0, "A film was made about you"],
			["Bring your family", {_M: 10, _F: 4}, "Your mother cried at the start, the middle and the end.", END, 0, "A film was made about you"],
			["You can't watch yourself", {_F: 3, _E: 3}, "Everybody else did.", END, 0, "A film was made about you"]]],
		["The film is finished", "You should know before it is shown: the row in the dressing room is the best scene we have. We can keep it, or lose it.", "Film director", [
			["Cut it", {_SQUAD: 6, _T: 3, _F: 1}, "It is a gentler film now. The others heard what you did.", END, 0, "A film was made about you"],
			["Keep it", {_F: 9, _SQUAD: -5, _T: -3}, "It won a prize. You weren't thanked at training.", END, 0, "A film was made about you"]]]]],
	["peg", "rival", "rival", [
		["Somebody is in your place", "Heads up: {them} has moved into your place in the dressing room, jersey and all. They're waiting to see what you do.", People.COACH, [
			["Move their things to the car park", {_M: 5, _T: -4}, "Everybody laughed but one.", 1, 3],
			["Take the peg beside it", {_T: 2}, "You sat down and said good morning. It is very quiet on that side of the room.", 2, 3],
			["Ask them what it is about", {_M: -2, _T: 1}, "They hadn't expected that.", 3, 2]]],
		["It has gone too far", "Your boots were found in a tree. I don't want to know who started it. I want to know who will finish it.", People.MANAGER, [
			["You will", {_T: 5, _M: -2}, "You shook hands in front of everybody. They looked relieved.", 3, 4],
			["They can", {_T: -7, _FORM: 4}, "You are both running laps until somebody gives in.", 4, 4]]],
		["An odd thing to say", "I took your place to get a rise out of you, and you said good morning. I've been thinking about it since. Do you want to stay on after training and do some work?", "them", [
			["Every day this week", {_FORM: 7, _E: -7, _T: 3}, "It turns out they know things you don't, and the other way round.", 5, 6],
			["Not with them", {_FORM: 2, _M: 1}, "You prefer it this way.", 4, 6]]],
		["What it was about", "You came in and everybody made room. Nobody ever made room for me. That's all it was.", "them", [
			["\"There's room for both of us.\"", {_T: 4, _M: 4, _SQUAD: 2}, "It isn't friendship. It is something, though.", 5, 6],
			["\"Then earn it.\"", {_FORM: 5, _M: 1}, "They nodded. They mean to.", 4, 6]]],
		["Everybody is watching", "The two of you haven't spoken for weeks, and the supporters have picked sides. There are T-shirts. Has it made you better players?", "reporter", [
			["\"It has, and they know it.\"", {_FORM: 6, _F: 5, _SQUAD: -2}, "They cut it out and hung it over their peg. Your old one.", END, 0, "The famous falling-out with {them}"],
			["\"It was about a peg.\"", {_F: 3, _SQUAD: 4, _T: 3}, "Somebody laughed, and then you both did.", END, 0, "You and {them} made peace"]]],
		["They have your back", "They asked me who should start on Saturday, if there was only one place. I said you. Don't let it go to your head.", "them", [
			["Tell the manager you both should", {_T: 5, _SQUAD: 4}, "The manager is thinking about it, and smiling.", END, 0, "You and {them} made peace"],
			["Say thanks, and mean it", {_M: 7, _T: 2}, "They told you to get lost, quite kindly.", END, 0, "You and {them} made peace"]]]]],
	["youngster", "settled", "", [
		["A letter from the academy", "We have a youngster here who plays in your position and wants to pack it in. They have your picture on the wall. Would you talk to them?", People.ACADEMY, [
			["Go and see them train", {_E: -4, _T: 3, _M: 2}, "They couldn't speak at first, and then they couldn't stop.", 1, 8],
			["Write them a note", {_M: 1}, "It said: \"Stay another month.\" They did.", 2, 8],
			["You've enough to do", {_E: 3, _T: -2}, "They understood. They took the picture down.", END, 0]]],
		["They want to be like you", "They're flying, but they copy everything you do, even the bad habits. They asked if you'd train them on Wednesdays.", People.ACADEMY, [
			["Every Wednesday", {_E: -7, _T: 5, _FORM: 2}, "You have to explain what you do, and it turns out you hadn't known.", 3, 12],
			["\"Be like yourself.\"", {_M: 3, _T: 2}, "They thought about that for a week, and scored three.", 3, 12]]],
		["The month is up", "They stayed, and then they stayed another. They would still like to meet you, if only to give you back the note.", People.ACADEMY, [
			["Meet them", {_M: 4, _E: -3, _T: 2}, "You signed the back of it.", 3, 12],
			["Let them get on with it", {_E: 2}, "They kept the note.", END, 0]]],
		["Their first contract", "Our youngster signed today. When they were asked who to thank, they said your name before their mother's. They want you there for the photograph.", People.ACADEMY, [
			["Stand beside them", {_M: 9, _F: 4}, "They are taller than you now.", END, 0, "Somebody made it because of you"],
			["Stand at the back", {_M: 6, _T: 4}, "It was their day. They pointed at you anyway.", END, 0, "Somebody made it because of you"]]]]],
	["pitch", "any", "", [
		["The river came up", "You won't have heard, but the pitch at home is under a metre of water, and the dressing rooms are gone. We don't like to ask.", "Your first coach", [
			["Send money", {_MONEY: -4, _M: 4}, "It went on pumps, and on a new kettle.", 1, 7],
			["Go home and shovel", {_E: -13, _M: 7, _F: 2}, "Half the parish was there. So was a photographer.", 2, 7],
			["Wish them well", {_M: -4}, "They thanked you for ringing.", END, 0]]],
		["The grass is back", "The pitch is dry. There's no roof, but there's grass. We were thinking of a match to pay for the rest, if you could bring a few names.", "Your first coach", [
			["Bring the whole team", {_SQUAD: 4, _F: 5, _E: -6, _T: -2}, "Four thousand people came to a village of nine hundred.", 3, 8],
			["Play in it yourself", {_F: 3, _E: -6, _M: 4}, "You were marked by your old schoolteacher, who fouled you twice.", 3, 8]]],
		["They want to name it after you", "The committee met. It was going to be a stone with your name on it, by the gate. Then somebody said it should be the whole pitch.", "Your first coach", [
			["Name it after the parish", {_M: 6, _T: 2, _F: 2}, "They did. There is still a stone.", 3, 8],
			["You'd be honoured", {_F: 7, _M: 3}, "The others at {club} call you \"the pitch\" now.", 3, 8]]],
		["Opening day", "It's ready. Under-eights first, and then speeches, which we'll keep short, if you'd throw in the ball.", "Your first coach", [
			["Throw in the ball", {_M: 10, _E: -3, _F: 3}, "It bounced twice, and forty children fell on it.", END, 0, "The pitch at home was opened again"],
			["Send a jersey for the wall", {_M: 4, _F: 1}, "It hangs over the new kettle.", END, 0, "The pitch at home was opened again"]]]]],
	["leak", "liked", "", [
		["You're leaving, it says here", "Have you seen the paper? It says you have signed for somebody else, and it quotes \"a source close to the player\". Have you?", People.MANAGER, [
			["\"I haven't. I'd have told you.\"", {_T: 3, _M: -2}, "The manager believes you. Most of the dressing room does.", 1, 2],
			["\"It's only paper talk.\"", {_T: -4, _F: 4}, "Which isn't a no, somebody pointed out.", 2, 2],
			["Ring the paper", {_M: 2, _F: 2}, "They wouldn't say who it was, but you heard them cover the phone.", 1, 2]]],
		["It was somebody you know", "I shouldn't tell you this. It was your cousin. They were paid for it, and not very much.", "reporter", [
			["Have it out with them", {_M: -4, _FORM: 3}, "They were sorry. They had spent it.", 3, 5],
			["Let it go", {_M: 3, _T: 2}, "They'll never know that you know.", 3, 5],
			["Tell your side to the paper", {_F: 6, _M: -3}, "It sold very well. It is a quiet Sunday lunch these days.", 3, 5]]],
		["The supporters want an answer", "There's a banner, and I don't think you will like it. If you're staying, now is the time to say so.", People.SUPPORTER, [
			["Say it on the pitch", {_FORM: 6, _F: 3, _E: -4}, "You kissed nothing and pointed at nothing. You just played.", 3, 5],
			["Say it out loud", {_T: 5, _F: 3}, "They have a new banner. It is much kinder.", 3, 5]]],
		["The paper says sorry", "Page 34, under the greyhounds: they got it wrong, and they regret it. The supporters have framed it.", People.SUPPORTER, [
			["Frame one yourself", {_M: 7}, "It hangs in your hall.", END, 0],
			["Give the damages to the academy", {_F: 5, _T: 4}, "There is a new set of goals with your name on it, spelt wrong.", END, 0]]]]],
	["ankle", "played", "", [
		["That ankle again", "It isn't the knock. There's something loose in there. It can wait, but it won't get better by itself.", People.PHYSIO, [
			["Have it seen to now", {PlayerEvents.Change.INJURY: 3, _M: -3}, "They showed it to you in a jar.", 2, 6],
			["Strap it up and play", {_T: 4, _E: -6}, "You can hear it on cold mornings.", 1, 6],
			["Do the exercises", {_E: -4, _FORM: -2}, "Twenty minutes, morning and night. It is very dull.", 3, 7]]],
		["It's worse", "I've run out of tape. You can have the operation now, or we can get you through to the summer, and I can't promise anything.", People.PHYSIO, [
			["Have the operation", {PlayerEvents.Change.INJURY: 5, _M: -4}, "You missed some weeks. You will have some years.", 2, 8],
			["Get me to the summer", {_T: 6, _E: -14, _FORM: -4}, "You got there. Nobody but the two of you knows how.", 3, 9]]],
		["As good as new", "Run on that. No, properly. How does it feel?", People.PHYSIO, [
			["Like somebody else's ankle", {_FORM: 7, _M: 6, _POTENTIAL: 1}, "You ran until they told you to stop.", END, 0, "You came back from the ankle"]]],
		["It held", "I've been doing this for thirty years, and I'd have put money against you. It has healed. Don't tell anybody how.", People.PHYSIO, [
			["Take the physio to dinner", {_M: 6, _MONEY: -0.5, _T: 1}, "They talked about ankles the whole evening.", END, 0, "You came back from the ankle"],
			["Keep up the exercises", {_E: 8, _FORM: 2}, "Morning and night. You almost miss it when you forget.", END, 0, "You came back from the ankle"]]]]],
	["last_dance", "veteran", "veteran", [
		["Don't tell the others", "This is my last season. I've told nobody but you. I'd like to go out with a win in the big one, and I'm not sure these legs have it.", "them", [
			["\"I'll do your running.\"", {_E: -8, _M: 4, _T: 2}, "They laughed, and then they saw that you meant it.", 1, 6],
			["\"You should tell the others.\"", {_SQUAD: 4, _M: 1}, "They did, badly, and then everybody hugged them.", 1, 6],
			["Keep it to yourself", {_M: -1}, "You are a safe pair of hands. You worry about it, though.", 1, 6]]],
		["The manager is asking", "{them} isn't right. Tired, is it, or is it something I ought to know?", People.MANAGER, [
			["\"Ask them, not me.\"", {_T: -2, _M: 2}, "The manager did. They had a long talk, and it did them good.", 2, 7],
			["\"One more season is all they want.\"", {_T: 4, _M: -2}, "The manager nodded. They will get their match.", 2, 7]]],
		["The last one", "Well, that's that. I've cleared my peg. There's one thing left in it, and I want you to have it.", "them", [
			["Take the old boots", {_M: 7, _POTENTIAL: 1}, "Size nine, and forty years out of fashion. There is a note in the left one, about how to read a kickout.", END, 0, "{them} left you their boots"],
			["\"Not until we've had one more run.\"", {_E: -6, _M: 6, _SQUAD: 4}, "The two of you kicked points until the lights went off.", END, 0, "The last evening with {them}"]]]]],
	["food", "rich", "friend", [
		["A place of our own", "You know I can cook. There's a place for rent beside the ground: twelve tables. I do the food, you do the smiling. Eight weeks' wages each.", "them", [
			["Shake on it", {_MONEY: -8, _FRIEND: 10, _M: 3}, "It is called Extra Time. You have opinions about chairs now.", 1, 6],
			["\"I'll come and eat there.\"", {_FRIEND: -3}, "They opened without you, and kept you a table.", 2, 8],
			["\"You can't boil an egg.\"", {_M: 3, _FRIEND: 2}, "They cooked you one to prove it. It was fine. They let it go.", END, 0]]],
		["A bad review", "\"The welcome is warm. The soup isn't.\" It's all over town. I want to answer them. Tell me not to answer them.", "them", [
			["Don't answer them", {_FRIEND: 5, _M: 1}, "They made better soup instead.", 3, 9],
			["Invite the critic back", {_F: 3, _E: -3, _FRIEND: 3}, "You served it yourself, and it was hot.", 3, 9],
			["Answer them, in rhyme", {_F: 6, _T: -3, _FRIEND: 5}, "It has been shared a hundred thousand times. The manager would like you to think about football.", 3, 9]]],
		["Your table is ready", "Full every night. I kept thinking you'd say \"I told you so\", and then I remembered that you didn't. Come in on Thursday?", "them", [
			["Go, and wash up after", {_FRIEND: 12, _M: 5, _E: -4}, "You broke two plates. They took it out of your dessert.", END, 0],
			["Send flowers", {_FRIEND: 4}, "They are on the counter.", END, 0]]],
		["We're in the guide", "One small star! They mention the soup! Somebody has offered to buy us out. It's good money. What do you think?", "them", [
			["Sell it", {_MONEY: 20, _FRIEND: -5}, "They signed, and looked at the sign over the door for a while.", END, 0, "Extra Time was sold"],
			["Never", {_MONEY: 5, _FRIEND: 15, _F: 3}, "There is a queue on Saturdays, and a table that is always yours.", END, 0, "Extra Time got its star"]]]]],
]


## A week has gone by. Returns true if something came of it, so that nothing else has to happen this week.
static func after_week(career: Career, stats: PlayerMatchStats) -> bool:
	var life := career.player_life
	if career.current_round >= LeagueRules.last_round(career) or _is_waiting(career):
		return _is_waiting(career)
	if life.story != "":
		if life.story_wait == 0:   # nobody answered, so that was the end of it
			_end(life)
			return false
		life.story_wait -= 1
		if life.story_wait > 0:
			return false
		if _row(life.story).is_empty() or not _is_about_somebody(career):
			_end(life)
			return false
		_ask(career)
		return true
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerLife.seed_for(career, "stories")
	if rng.randf() >= _STARTS:
		return false
	var possible := STORIES.filter(func(row: Array) -> bool:
		return row[0] not in life.stories_told and PlayerEvents.can_happen(career, row[1], stats))
	if possible.is_empty():
		return false
	var row: Array = possible[rng.randi_range(0, possible.size() - 1)]
	var them := PlayerEvents.who(career, row[2], rng) if row[2] != "" else null
	if row[2] != "" and them == null:
		return false
	life.story = row[0]
	life.story_step = 0
	life.story_about = them.id if them != null else 0
	life.stories_told.append(row[0])
	_ask(career)
	return true


## Carry out an answer, which decides what comes next. Returns false, having changed nothing, if the story is over.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	var life := career.player_life
	var row := _row(life.story)
	if row.is_empty() or m.event != life.story or choice >= _step(life)[3].size():
		return false
	var option: Array = _step(life)[3][choice]
	PlayerEvents.apply(career, option[1])
	var effects := PlayerEvents.effects_text(option[1])
	m.text += "\n\n%s%s" % [_fill_in(career, option[2]), "\n\n" + effects if effects != "" else ""]
	if option.size() > 5:
		PlayerStory.remember(career, _fill_in(career, option[5]), "")
	if option[3] == END:
		_end(life)
	else:
		life.story_step = option[3]
		life.story_wait = option[4]
	return true


## The player has moved: what was about the last club is over.
static func change_club(life: PlayerLifeData) -> void:
	if life.story not in _ANYWHERE:
		_end(life)


static func _ask(career: Career) -> void:
	var life := career.player_life
	var step := _step(life)
	var choices: Array[String] = []
	for option: Array in step[3]:
		choices.append(option[0])
	var m := Inbox.ask(career, Inbox.STORY, _fill_in(career, step[0]), _fill_in(career, step[1]), choices, _WEEKS_TO_ANSWER)
	m.event = life.story
	m.player_id = career.controlled_player.id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([career.career_seed, life.story])   # the same reporter each time
	PlayerEvents.sign_from(career, m, step[2], _them(career), rng)


static func _is_waiting(career: Career) -> bool:
	return career.inbox.any(func(m: InboxMessage) -> bool: return m.kind == Inbox.STORY and Inbox.can_answer(m))


static func _end(life: PlayerLifeData) -> void:
	life.story = ""
	life.story_step = 0
	life.story_wait = 0
	life.story_about = 0


static func _row(story: String) -> Array:
	for row in STORIES:
		if row[0] == story:
			return row
	return []


static func _step(life: PlayerLifeData) -> Array:
	return _row(life.story)[3][life.story_step]


## A story about somebody is over once they, or the player, have left the club.
static func _is_about_somebody(career: Career) -> bool:
	return career.player_life.story_about == 0 or _them(career) != null


static func _them(career: Career) -> PlayerData:
	var place := DecisionRules.place_of(career.managed_club, career.player_life.story_about)
	return career.managed_club.squad[place] if place != -1 else null


static func _fill_in(career: Career, text: String) -> String:
	var them := _them(career)
	return text.replace("{them}", them.display_name if them != null else "A team-mate").replace("{club}", career.managed_club.club_name)
