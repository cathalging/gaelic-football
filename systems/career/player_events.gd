class_name PlayerEvents
extends RefCounted
## PlayerEvents — life around the game in a Player Career: things that turn up in the inbox and
## ask for a choice, where each answer gives something and costs something.
##
## To add one, add a row to EVENTS. Nothing else needs to change.

## Chance that something happens in a week, if nothing is waiting for an answer.
const _CHANCE := 0.5
## An event doesn't come back for this many messages of its kind.
const _NOT_AGAIN := 7

## What an answer can change. MONEY is in weeks of the player's wages, INJURY in weeks out.
enum Change { MORALE, TRUST, FAME, FORM, ENERGY, MONEY, INJURY, POTENTIAL, FRIENDSHIP, SQUAD }

## Name, when it can happen (see _can_happen), title, text, and the answers: what it says, what
## it changes, and what came of it. "%s" in a text is the friend at the club, unless WHO says otherwise.
const EVENTS: Array[Array] = [
	["night_out", "any", "%s's birthday", "I'm out for my birthday on Thursday. I know it's two days before the match, but it won't be the same without you.", [
		["Go along", {Change.MORALE: 8, Change.ENERGY: -14, Change.TRUST: -3, Change.FRIENDSHIP: 12}, "A great night. Your legs felt it on Saturday, and the manager heard."],
		["Drop in for an hour", {Change.MORALE: 3, Change.ENERGY: -4, Change.FRIENDSHIP: 4}, "You were home by ten, and nobody minded."],
		["Stay in", {Change.MORALE: -3, Change.TRUST: 2, Change.FRIENDSHIP: -8}, "A quiet night. The manager noticed who was fresh."]]],
	["boots", "known", "A boot sponsor calls", "A boot company wants you in its pairs this season. The money is good, but they pinch.", [
		["Take the deal", {Change.MONEY: 8, Change.FAME: 2, Change.FORM: -6}, "The money is in the bank, and the blisters are on your heels."],
		["Keep your own boots", {Change.FORM: 4}, "You know where you are with the old pair."]]],
	["school", "any", "A school visit", "A local school has asked you to take a training session on your afternoon off.", [
		["Go and coach them", {Change.FAME: 3, Change.MORALE: 3, Change.ENERGY: -5}, "Two hundred children now have a favourite player."],
		["Send signed jerseys", {Change.FAME: 1, Change.MONEY: -0.2}, "They went up on the wall."],
		["Say you're too busy", {Change.FAME: -2, Change.ENERGY: 3}, "You put your feet up instead."]]],
	["interview", "bad_result", "A reporter wants a word", "You were out there. What went wrong?", [
		["Take the blame", {Change.TRUST: 4, Change.MORALE: -4, Change.FAME: 1}, "The dressing room appreciated it."],
		["Blame the tactics", {Change.TRUST: -10, Change.FAME: 5}, "It made the back page. The manager reads the back page."],
		["Say nothing", {Change.MORALE: 1}, "No comment, no headlines."]]],
	["praise", "good_match", "The papers love you", "You are on every sports page after that performance. Would you do a photo shoot for our magazine during the week?", [
		["Do the photo shoot", {Change.FAME: 6, Change.MONEY: 1, Change.TRUST: -3, Change.ENERGY: -5}, "You look well on the cover."],
		["Credit your team-mates", {Change.TRUST: 3, Change.MORALE: 3}, "The team liked that a lot."]]],
	["shooting", "attacker", "Staying behind", "I'm staying behind after training this week to practise my shooting. Will you stay too? It's dull on my own.", [
		["Stay every evening", {Change.FORM: 8, Change.ENERGY: -10, Change.FRIENDSHIP: 6}, "You are striking the ball beautifully, and your legs are heavy."],
		["Stay once", {Change.FORM: 3, Change.ENERGY: -3}, "A useful hour."],
		["Go home", {Change.ENERGY: 4}, "Rest is training too."]]],
	["knock", "played", "A sore knee", "That knee won't settle by itself. We can rest you, or the doctor can give you an injection and you can play.", [
		["Rest it for a week", {Change.INJURY: 1, Change.MORALE: -2}, "You watched from the stand, and it settled down."],
		["Have the injection", {Change.TRUST: 4, Change.ENERGY: -16}, "You are fit to play, more or less."]]],
	["row", "any", "Words in training", "I saw %s go in late on you in training, and then heard them say it was your fault. How do you want to deal with it?", [
		["Give it back", {Change.MORALE: 3, Change.TRUST: -5}, "You felt better. The manager sent you both home."],
		["Shake hands", {Change.MORALE: 2, Change.TRUST: 2}, "It was forgotten by lunchtime."],
		["Tell the manager", {Change.TRUST: 1, Change.MORALE: -5}, "Dealt with, but the dressing room has gone quiet."]]],
	["family", "any", "A call from home", "Everybody will be home on Wednesday, for the first time in years. It is a long way to come before a match, I know.", [
		["Make the trip", {Change.MORALE: 10, Change.ENERGY: -10}, "It was good to be home."],
		["Send your apologies", {Change.MORALE: -5, Change.TRUST: 2}, "They understood. Mostly."]]],
	["invest", "rich", "A business idea", "I'm opening a sandwich bar, and I'm looking for a partner. Five weeks' wages would do it. What could go wrong?", [
		["Invest", {Change.MONEY: -5, Change.MORALE: 4, Change.FAME: 2, Change.FRIENDSHIP: 15}, "There is a sandwich named after you."],
		["Politely decline", {Change.MORALE: -1, Change.FRIENDSHIP: -4}, "No hard feelings."]]],
	["mentor", "young", "An old hand offers help", "I've been around a long time, and I like what I see. I could spend a few evenings on your game with you, if you'll listen.", [
		["Learn all you can", {Change.POTENTIAL: 1, Change.FORM: 3, Change.ENERGY: -7}, "You see the game a little differently now."],
		["You know your own game", {Change.MORALE: 2, Change.TRUST: -2}, "Confidence is no bad thing, up to a point."]]],
	["teach", "old", "The youngsters look up to you", "The academy players talk about nobody but you. Would you take them under your wing for a few weeks?", [
		["Gladly", {Change.TRUST: 7, Change.ENERGY: -6, Change.MORALE: 3}, "You have your own fan club at the academy."],
		["You need the rest", {Change.ENERGY: 5, Change.TRUST: -3}, "The manager found somebody else."]]],
	["diet", "any", "A new diet", "I have drawn up a plan for you. I won't lie to you, it is mostly lentils.", [
		["Follow it to the letter", {Change.ENERGY: 9, Change.MORALE: -5}, "You have never felt fitter, or hungrier."],
		["Follow some of it", {Change.ENERGY: 4}, "Lentils on weekdays."],
		["Not a chance", {Change.MORALE: 3, Change.TRUST: -2}, "You had chips."]]],
	["song", "liked", "They have a song about you", "We have made up a song about you. Will you come and hear it on Thursday?", [
		["Go and sing along", {Change.FAME: 4, Change.MORALE: 5, Change.ENERGY: -4}, "It has nine verses."],
		["Give them a wave", {Change.MORALE: 3}, "They sang it anyway."]]],
	["target", "any", "The manager's challenge", "I think there is more in you than we have seen. Are you ready for more responsibility on the pitch?", [
		["Ask for it", {Change.TRUST: 5, Change.FORM: -4}, "It is yours. Now you feel the weight of it."],
		["Ask to keep it simple", {Change.FORM: 4, Change.TRUST: -2}, "You play better with a clear head."]]],
	["online", "bad_match", "They are being hard on you", "They are picking your last match apart online, and some of it is cruel. I thought you should hear it from one of us.", [
		["Stop reading it", {Change.MORALE: 4}, "It turns out the world carries on."],
		["Answer them all", {Change.FAME: 4, Change.MORALE: -7}, "It didn't help, but plenty of people read it."],
		["Use it as fuel", {Change.FORM: 7, Change.ENERGY: -8, Change.MORALE: -2}, "You were first in and last out all week."]]],
	["charity", "known", "A charity match", "There is a charity match on Wednesday with players from all over the league.", [
		["Play in it", {Change.FAME: 5, Change.MORALE: 3, Change.ENERGY: -13}, "You scored with your weaker foot, which will be mentioned for years."],
		["Donate instead", {Change.MONEY: -1, Change.FAME: 2}, "They were very grateful."]]],
	["benched", "left_out", "Left out again", "You should be playing, and everybody knows it. If I were you I'd make some noise about it.", [
		["Work harder than anyone", {Change.TRUST: 5, Change.ENERGY: -8}, "The manager watched you all week."],
		["Complain to the papers", {Change.FAME: 4, Change.TRUST: -9}, "Everybody knows how you feel now."],
		["Wait your turn", {Change.MORALE: -2, Change.TRUST: 1}, "You keep your head down."]]],
	["wedding", "close_friend", "%s is getting married", "I want you beside me on the day. It's on Friday, and I have to warn you that there will be speeches.", [
		["Give a speech", {Change.MORALE: 10, Change.ENERGY: -12, Change.FRIENDSHIP: 20}, "They laughed, they cried, and you were in bed by three."],
		["Leave after the dinner", {Change.MORALE: 5, Change.ENERGY: -4, Change.FRIENDSHIP: 5}, "You saw the important part."]]],
	["late", "friend", "%s was late again", "%s missed the start of training again. The two of you are close. Do you know why?", [
		["Cover for them", {Change.FRIENDSHIP: 14, Change.TRUST: -5}, "The manager didn't believe a word of it. Your friend won't forget it."],
		["Tell the truth", {Change.FRIENDSHIP: -16, Change.TRUST: 5}, "They got a fine, and you got a look."],
		["Say you don't know", {Change.TRUST: -1}, "Nobody was fooled, and nobody was hurt."]]],
	["slump", "friend", "%s is having a bad time", "I can't do anything right at the moment, and I don't want to say it to the coaches. Are you around this week?", [
		["Spend the week with them", {Change.FRIENDSHIP: 15, Change.ENERGY: -6, Change.MORALE: 2}, "You mostly listened. It was what they needed."],
		["Send a message", {Change.FRIENDSHIP: 2}, "They sent a thumb back."]]],
	["quote", "rival", "%s has been talking", "%s told me that the place in the team is theirs, and that you know it. Have you anything to say to that?", [
		["Answer on the pitch", {Change.FORM: 5, Change.TRUST: 3}, "You trained like somebody with a point to make."],
		["Answer in the papers", {Change.FAME: 5, Change.TRUST: -5, Change.MORALE: 3}, "The supporters are enjoying this. The manager isn't."],
		["Laugh it off", {Change.MORALE: 3}, "You both laughed about it, a little too loudly."]]],
	["race", "rival", "A race", "I'm faster than you, and I have told everybody. After training, end line to end line. They will all be watching.", [
		["Race them", {Change.FORM: 4, Change.MORALE: 4, Change.ENERGY: -8}, "You won by a chest, whatever they tell people."],
		["Save it for the match", {Change.ENERGY: 2, Change.TRUST: 2, Change.MORALE: -2}, "They ran it alone, and won."]]],
	["advice", "rival", "Help for a rival", "I know, I know. But this is a big week for me, and nobody at the club is better at this than you. Will you help me get ready?", [
		["Help them", {Change.TRUST: 7, Change.ENERGY: -5, Change.MORALE: 2}, "The manager saw it, and so did everybody else."],
		["You have your own work to do", {Change.FORM: 3, Change.TRUST: -3}, "It's a team game, somebody muttered."]]],
	["first_words", "early", "Your first interview", "You're new to most of our readers. What should they know about you?", [
		["\"I'm here to win things.\"", {Change.FAME: 4, Change.TRUST: -1}, "It was a small headline, but it was yours."],
		["\"I'm here to learn.\"", {Change.TRUST: 3, Change.FAME: 1}, "The manager cut it out and pinned it up."],
		["\"My mother has all the stories.\"", {Change.FAME: 3, Change.MORALE: 3}, "They rang her. She had all the stories."]]],
	["how_good", "good_match", "How good can you be?", "People are starting to say that you could be the best in the league. Could you?", [
		["\"Why not?\"", {Change.FAME: 6, Change.FORM: -3}, "Now they are all watching to see."],
		["\"Ask me in five years.\"", {Change.FAME: 2, Change.TRUST: 3}, "A sensible head, the paper said."],
		["\"I have good people around me.\"", {Change.MORALE: 4, Change.TRUST: 1}, "The good people were delighted."]]],
	["staying", "wanted", "Are you staying?", "There is talk of bigger clubs. Will you be here next season?", [
		["\"I'm happy here.\"", {Change.TRUST: 5, Change.MORALE: 1}, "The supporters will hold you to that."],
		["\"You never know in football.\"", {Change.FAME: 5, Change.TRUST: -5}, "Everybody knew what you meant."],
		["\"Talk to my agent.\"", {Change.FAME: 2, Change.TRUST: -1}, "They did, for an hour."]]],
	["beat_them", "any", "A word about the next match", "Everyone wants to know. Will you win at the weekend?", [
		["\"We will, and I'll play well.\"", {Change.FAME: 4, Change.FORM: 3, Change.ENERGY: -3}, "You said it out loud. Now for the easy part."],
		["\"It will be tight.\"", {Change.TRUST: 1}, "Nobody could argue with that."],
		["\"I only think about my own game.\"", {Change.FORM: 3, Change.MORALE: -2}, "The others read it over breakfast."]]],
	["home_truths", "captain_lost", "The dressing room is flat", "That defeat is still in the room. They'll listen to their captain sooner than to me. Will you say something?", [
		["Tell them a few home truths", {Change.SQUAD: 6, Change.TRUST: 3, Change.MORALE: -4}, "It was quiet for a minute, and then it was very loud."],
		["Take them all to dinner", {Change.SQUAD: 9, Change.MONEY: -1, Change.ENERGY: -4}, "Nobody mentioned the match until dessert."],
		["Leave it to the manager", {Change.TRUST: -4, Change.ENERGY: 2}, "The manager said it. It wasn't the same."]]],
	["bonuses", "captain", "The players want a word", "None of us has seen the bonus we were promised. You're the captain. Will you take it up with the club?", [
		["Knock on the door today", {Change.SQUAD: 8, Change.TRUST: -5, Change.MORALE: 2}, "It was paid by Friday. The manager would sooner have heard it first."],
		["Ask the manager to do it", {Change.SQUAD: 3, Change.TRUST: 2}, "It took three weeks, but nobody fell out."],
		["Tell them to wait", {Change.SQUAD: -6, Change.TRUST: 4}, "They are waiting, and they aren't happy."]]],
	["new_face", "captain", "Somebody is far from home", "One of the young ones hasn't said a word in a week. They miss home. They might talk to you.", [
		["Have them over for the week", {Change.SQUAD: 5, Change.ENERGY: -5, Change.MORALE: 3}, "They ate everything in the house, and scored in training."],
		["Have a quiet word", {Change.SQUAD: 2}, "It helped that somebody noticed."],
		["They have to toughen up", {Change.SQUAD: -4, Change.ENERGY: 2}, "Word of that got around."]]],
	["armband", "captain", "Who do you play for?", "You're the captain now. Do you lead by talking, or by example?", [
		["\"I say what needs saying.\"", {Change.SQUAD: 3, Change.FAME: 3, Change.FORM: -2}, "They could hear you from the back of the stand."],
		["\"Watch me on the pitch.\"", {Change.FORM: 5, Change.SQUAD: 1}, "They did."],
		["\"There are fifteen captains here.\"", {Change.SQUAD: 5, Change.FAME: -1}, "It is written on the dressing-room wall now."]]],
]
## Events that talk about the match at the end of the week, so there has to be one.
const BEFORE_A_MATCH: Array[String] = ["night_out", "family", "race", "advice", "beat_them"]
## Events about somebody other than the friend.
const WHO: Dictionary[String, String] = {
	"mentor": "older", "row": "rival", "quote": "rival", "race": "rival", "advice": "rival",
}
## Who writes: the person it is about, a reporter, or a job. Anything else that happens just happens.
const FROM: Dictionary[String, String] = {
	"night_out": "them", "shooting": "them", "invest": "them", "mentor": "them", "wedding": "them",
	"slump": "them", "advice": "them", "race": "them", "row": People.COACH, "late": People.MANAGER,
	"teach": People.MANAGER, "target": People.MANAGER, "knock": People.PHYSIO, "diet": "Nutritionist",
	"song": People.SUPPORTER, "interview": "reporter", "praise": "reporter", "quote": "reporter",
	"first_words": "reporter", "how_good": "reporter", "staying": "reporter", "beat_them": "reporter",
	"online": People.ASSISTANT, "home_truths": People.ASSISTANT, "bonuses": "them", "new_face": People.COACH, "armband": "reporter", "benched": "them",
}


static func after_week(career: Career, stats: PlayerMatchStats) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerLife.seed_for(career, "events")
	if rng.randf() >= _CHANCE or career.current_round >= LeagueRules.last_round(career):
		return
	var lately: Array[String] = []
	for m in career.inbox:
		if m.kind != Inbox.LIFE:
			continue
		if Inbox.can_answer(m):
			return
		if lately.size() < _NOT_AGAIN:
			lately.append(m.event)
	var has_match := LeagueRules.club_fixture(career, SeriesRules.team_of(career),
			career.current_round + 1) != null
	var possible: Array[Array] = EVENTS.filter(func(row: Array) -> bool:
		return row[0] not in lately and (has_match or row[0] not in BEFORE_A_MATCH) \
				and can_happen(career, row[1], stats))
	if possible.is_empty():
		return
	var row: Array = possible[rng.randi_range(0, possible.size() - 1)]
	var them := who(career, WHO.get(row[0], "friend"), rng)
	var friend := them.display_name if them != null else "One of the coaches"
	var choices: Array[String] = []
	for option: Array in row[4]:
		choices.append(option[0])
	var m := Inbox.ask(career, Inbox.LIFE, _named(row[2], friend), _named(row[3], friend), choices, 1)
	m.event = row[0]
	m.player_id = career.controlled_player.id
	sign_from(career, m, FROM.get(row[0], ""), them, rng)


## Carry out an answer. Returns false, having changed nothing, if the event isn't known.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	for row in EVENTS:
		if row[0] == m.event and choice < row[4].size():
			var option: Array = row[4][choice]
			apply(career, option[1])
			m.text += "\n\n%s\n\n%s" % [option[2], effects_text(option[1])]
			return true
	return false


## Change what an answer changes, and what kind of person it makes them.
static func apply(career: Career, changes: Dictionary) -> void:
	for change: Change in changes:
		_change(career, change, changes[change])
	Persona.count(career.player_life, changes)


## "Morale up, energy well down".
static func effects_text(changes: Dictionary) -> String:
	var parts: Array[String] = []
	for change: Change in changes:
		if change in [Change.INJURY, Change.POTENTIAL]:
			continue   # the text says enough
		var amount: float = changes[change]
		var is_big := absf(amount) >= 8.0 if change != Change.MONEY else absf(amount) >= 5.0
		parts.append("%s %s%s" % [["Morale", "Trust", "Fame", "Form", "Energy", "Money", "", "", "Friendship", "Team spirit"][change],
				"well " if is_big else "", "up" if amount > 0.0 else "down"])
	return ", ".join(parts)


static func _change(career: Career, change: Change, amount: float) -> void:
	var p := career.controlled_player
	var life := career.player_life
	var by := roundi(amount)
	match change:
		Change.MORALE:    p.morale = clampi(p.morale + by, 0, 100)
		Change.TRUST:     p.trust = clampi(p.trust + by, 0, 100)
		Change.FAME:      life.fame = clampi(life.fame + by, 0, 100)
		Change.FORM:      p.form = clampi(p.form + by, 0, 100)
		Change.ENERGY:    p.condition = clampi(p.condition + by, 1, 100)
		Change.MONEY:     life.savings = maxi(life.savings + roundi(p.wage * amount), 0)
		Change.POTENTIAL: p.potential = mini(p.potential + by, 96)
		Change.FRIENDSHIP: life.friendship = clampi(life.friendship + (roundi(amount * Persona.FRIENDSHIP) \
				if by > 0 and Persona.of(life) == Persona.Kind.HEART else by), 0, 100)
		Change.SQUAD:
			for other in career.managed_club.squad:
				if other != p:
					other.morale = clampi(other.morale + by, 0, 100)
		Change.INJURY:
			p.injury = "a sore knee" if by == 1 else "an ankle operation"
			p.injury_weeks = maxi(p.injury_weeks, by)
			SquadRules.pick_best(career.managed_club)
			SeriesRules.replace_injured(career)


## Whether something with a condition from the lists could happen to them this week.
static func can_happen(career: Career, when: String, stats: PlayerMatchStats) -> bool:
	var p := career.controlled_player
	var life := career.player_life
	if p.injury_weeks > 0:
		return false
	match when:
		"friend":     return PlayerCircle.friend(career) != null
		"close_friend": return PlayerCircle.is_close(career)
		"rival":      return PlayerCircle.rival(career) != null
		"captain":    return Captaincy.is_captain(career)
		"captain_lost": return Captaincy.is_captain(career) and stats != null and _lost(career)
		"known":      return life.fame >= 20
		"liked":      return life.fame >= 30 and p.trust >= 50
		"early":      return career.player_life.records.is_empty()
		"wanted":     return p.trust >= 65 and life.fame >= 20
		"veteran":    # with enough of their last season left
			return career.current_round <= LeagueRules.last_round(career) - 15 \
					and career.managed_club.squad.any(func(o: PlayerData) -> bool: return o != p and o.age >= PlayerGrowth.RETIRES_AT - 1)
		"settled":    return p.age >= 21 and p.trust >= 50
		"rich":       return life.savings >= p.wage * 8
		"young":      return p.age <= 22
		"old":        return p.age >= 30
		"attacker":   return p.position in ["FWD", "MID"]
		"played":     return stats != null and stats.minutes >= 40
		"good_match": return stats != null and stats.rating >= 7.8
		"bad_match":  return stats != null and stats.rating <= 6.0
		"left_out":   return p.weeks_out >= 2
		"bad_result": return stats != null and _lost(career)
	return true


static func _lost(career: Career) -> bool:
	var team := SeriesRules.team_of(career)
	var f := LeagueRules.club_fixture(career, team, career.current_round)
	if f == null:
		return false
	var lead := LeagueRules.home_total(f) - LeagueRules.away_total(f)
	return lead < 0 if f.home == team else lead > 0


## Who it is about: the friend, the rival, an older player who can teach them something, or a
## veteran in their last season.
static func who(career: Career, which: String, rng: RandomNumberGenerator) -> PlayerData:
	var them := PlayerCircle.friend(career) if which == "friend" else PlayerCircle.rival(career)
	if which not in ["older", "veteran"] and them != null:
		return them
	var me := career.controlled_player
	var least: int = {"older": 29, "veteran": PlayerGrowth.RETIRES_AT - 1}.get(which, 0)
	var others := career.managed_club.squad.filter(func(p: PlayerData) -> bool: return p != me and p.age >= least)
	if others.is_empty():
		return null
	return others[rng.randi_range(0, others.size() - 1)]


static func sign_from(career: Career, m: InboxMessage, from: String, them: PlayerData,
		rng: RandomNumberGenerator) -> void:
	match from:
		"":
			pass
		"them":
			if them != null:
				Inbox.sign_as_player(career, m, them)
		"reporter":
			m.sender_job = Press.OUTLETS[rng.randi_range(0, Press.OUTLETS.size() - 1)]
			m.sender = People.name_of(career, m.sender_job)
		_:
			m.sender_job = from
			m.sender_club = career.managed_club.id
			m.sender = People.name_of(career, from, career.managed_club)


static func _named(text: String, friend: String) -> String:
	return text % friend if "%s" in text else text
