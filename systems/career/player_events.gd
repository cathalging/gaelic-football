class_name PlayerEvents
extends RefCounted
## PlayerEvents — life around the game in a Player Career: things that turn up in the inbox and
## ask for a choice, where each answer gives something and costs something.
##
## To add one, add a row to EVENTS. Nothing else needs to change.

## Chance that something happens in a week, if nothing is waiting for an answer.
const _CHANCE := 0.4
## An event doesn't come back for this many messages of its kind.
const _NOT_AGAIN := 7

## What an answer can change. MONEY is in weeks of the player's wages, INJURY in weeks out.
enum Change { MORALE, TRUST, FAME, FORM, ENERGY, MONEY, INJURY, POTENTIAL, FRIENDSHIP }

## Name, when it can happen (see _can_happen), title, text, and the answers: what it says, what
## it changes, and what came of it. "%s" in a text is the friend at the club, unless WHO says otherwise.
const EVENTS: Array[Array] = [
	["night_out", "any", "%s's birthday", "%s is out for a birthday on Thursday, two days before the match, and wants you there.", [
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
	["interview", "bad_result", "A reporter wants a word", "After the defeat a reporter asks you what went wrong.", [
		["Take the blame", {Change.TRUST: 4, Change.MORALE: -4, Change.FAME: 1}, "The dressing room appreciated it."],
		["Blame the tactics", {Change.TRUST: -10, Change.FAME: 5}, "It made the back page. The manager reads the back page."],
		["Say nothing", {Change.MORALE: 1}, "No comment, no headlines."]]],
	["praise", "good_match", "The papers love you", "You are on every sports page after that performance. A magazine wants a photo shoot during the week.", [
		["Do the photo shoot", {Change.FAME: 6, Change.MONEY: 1, Change.TRUST: -3, Change.ENERGY: -5}, "You look well on the cover."],
		["Credit your team-mates", {Change.TRUST: 3, Change.MORALE: 3}, "The team liked that a lot."]]],
	["shooting", "attacker", "Staying behind", "%s is staying behind after training to practise shooting, and asks if you will too.", [
		["Stay every evening", {Change.FORM: 8, Change.ENERGY: -10, Change.FRIENDSHIP: 6}, "You are striking the ball beautifully, and your legs are heavy."],
		["Stay once", {Change.FORM: 3, Change.ENERGY: -3}, "A useful hour."],
		["Go home", {Change.ENERGY: 4}, "Rest is training too."]]],
	["knock", "played", "A sore knee", "Your knee has been sore since the match. The doctor could rest you, or give you an injection and let you play.", [
		["Rest it for a week", {Change.INJURY: 1, Change.MORALE: -2}, "You watched from the stand, and it settled down."],
		["Have the injection", {Change.TRUST: 4, Change.ENERGY: -16}, "You are fit to play, more or less."]]],
	["row", "any", "Words in training", "%s went in late on you in training, and then said it was your fault.", [
		["Give it back", {Change.MORALE: 3, Change.TRUST: -5}, "You felt better. The manager sent you both home."],
		["Shake hands", {Change.MORALE: 2, Change.TRUST: 2}, "It was forgotten by lunchtime."],
		["Tell the manager", {Change.TRUST: 1, Change.MORALE: -5}, "Dealt with, but the dressing room has gone quiet."]]],
	["family", "any", "A call from home", "There is a big family do at home midweek. It is a long way to travel before a match.", [
		["Make the trip", {Change.MORALE: 10, Change.ENERGY: -10}, "It was good to be home."],
		["Send your apologies", {Change.MORALE: -5, Change.TRUST: 2}, "They understood. Mostly."]]],
	["invest", "rich", "A business idea", "%s is opening a café and wants you to put in five weeks' wages.", [
		["Invest", {Change.MONEY: -5, Change.MORALE: 4, Change.FAME: 2, Change.FRIENDSHIP: 15}, "There is a sandwich named after you."],
		["Politely decline", {Change.MORALE: -1, Change.FRIENDSHIP: -4}, "No hard feelings."]]],
	["mentor", "young", "An old hand offers help", "%s has seen it all, and offers to spend some evenings on your game.", [
		["Learn all you can", {Change.POTENTIAL: 1, Change.FORM: 3, Change.ENERGY: -7}, "You see the game a little differently now."],
		["You know your own game", {Change.MORALE: 2, Change.TRUST: -2}, "Confidence is no bad thing, up to a point."]]],
	["teach", "old", "The youngsters look up to you", "The manager asks you to take the academy players under your wing.", [
		["Gladly", {Change.TRUST: 7, Change.ENERGY: -6, Change.MORALE: 3}, "You have your own fan club at the academy."],
		["You need the rest", {Change.ENERGY: 5, Change.TRUST: -3}, "The manager found somebody else."]]],
	["diet", "any", "A new diet", "The club's nutritionist has a plan for you. It is mostly lentils.", [
		["Follow it to the letter", {Change.ENERGY: 9, Change.MORALE: -5}, "You have never felt fitter, or hungrier."],
		["Follow some of it", {Change.ENERGY: 4}, "Lentils on weekdays."],
		["Not a chance", {Change.MORALE: 3, Change.TRUST: -2}, "You had chips."]]],
	["song", "liked", "They have a song about you", "The supporters have made up a song about you, and want you to come and hear it.", [
		["Go and sing along", {Change.FAME: 4, Change.MORALE: 5, Change.ENERGY: -4}, "It has nine verses."],
		["Give them a wave", {Change.MORALE: 3}, "They sang it anyway."]]],
	["target", "any", "The manager's challenge", "The manager calls you in and asks if you are ready for more responsibility on the pitch.", [
		["Ask for it", {Change.TRUST: 5, Change.FORM: -4}, "It is yours. Now you feel the weight of it."],
		["Ask to keep it simple", {Change.FORM: 4, Change.TRUST: -2}, "You play better with a clear head."]]],
	["online", "bad_match", "They are being hard on you", "Your last match has been picked apart online, and some of it is cruel.", [
		["Stop reading it", {Change.MORALE: 4}, "It turns out the world carries on."],
		["Answer them all", {Change.FAME: 4, Change.MORALE: -7}, "It didn't help, but plenty of people read it."],
		["Use it as fuel", {Change.FORM: 7, Change.ENERGY: -8, Change.MORALE: -2}, "You were first in and last out all week."]]],
	["charity", "known", "A charity match", "There is a charity match on Wednesday with players from all over the league.", [
		["Play in it", {Change.FAME: 5, Change.MORALE: 3, Change.ENERGY: -13}, "You scored with your weaker foot, which will be mentioned for years."],
		["Donate instead", {Change.MONEY: -1, Change.FAME: 2}, "They were very grateful."]]],
	["benched", "left_out", "Left out again", "You haven't been playing. %s says you should make some noise about it.", [
		["Work harder than anyone", {Change.TRUST: 5, Change.ENERGY: -8}, "The manager watched you all week."],
		["Complain to the papers", {Change.FAME: 4, Change.TRUST: -9}, "Everybody knows how you feel now."],
		["Wait your turn", {Change.MORALE: -2, Change.TRUST: 1}, "You keep your head down."]]],
	["wedding", "close_friend", "%s is getting married", "%s wants you beside them on the day. It is on Friday, and the speeches will go on.", [
		["Give a speech", {Change.MORALE: 10, Change.ENERGY: -12, Change.FRIENDSHIP: 20}, "They laughed, they cried, and you were in bed by three."],
		["Leave after the dinner", {Change.MORALE: 5, Change.ENERGY: -4, Change.FRIENDSHIP: 5}, "You saw the important part."]]],
	["late", "friend", "%s was late again", "%s missed the start of training, and the manager asks you if you know why. You do.", [
		["Cover for them", {Change.FRIENDSHIP: 14, Change.TRUST: -5}, "The manager didn't believe a word of it. Your friend won't forget it."],
		["Tell the truth", {Change.FRIENDSHIP: -16, Change.TRUST: 5}, "They got a fine, and you got a look."],
		["Say you don't know", {Change.TRUST: -1}, "Nobody was fooled, and nobody was hurt."]]],
	["slump", "friend", "%s is having a bad time", "%s can't do anything right at the moment, and could do with somebody to talk to.", [
		["Spend the week with them", {Change.FRIENDSHIP: 15, Change.ENERGY: -6, Change.MORALE: 2}, "You mostly listened. It was what they needed."],
		["Send a message", {Change.FRIENDSHIP: 2}, "They sent a thumb back."]]],
	["quote", "rival", "%s has been talking", "%s has told a reporter that the place in the team is theirs, and that you know it.", [
		["Answer on the pitch", {Change.FORM: 5, Change.TRUST: 3}, "You trained like somebody with a point to make."],
		["Answer in the papers", {Change.FAME: 5, Change.TRUST: -5, Change.MORALE: 3}, "The supporters are enjoying this. The manager isn't."],
		["Laugh it off", {Change.MORALE: 3}, "You both laughed about it, a little too loudly."]]],
	["race", "rival", "A race", "%s says they are faster than you, and half the squad has stopped to watch.", [
		["Race them", {Change.FORM: 4, Change.MORALE: 4, Change.ENERGY: -8}, "You won by a chest, whatever they tell people."],
		["Save it for the match", {Change.ENERGY: 2, Change.TRUST: 2, Change.MORALE: -2}, "They ran it alone, and won."]]],
	["advice", "rival", "Help for a rival", "%s has a big chance to impress this week, and asks you, of all people, to help them get ready.", [
		["Help them", {Change.TRUST: 7, Change.ENERGY: -5, Change.MORALE: 2}, "The manager saw it, and so did everybody else."],
		["You have your own work to do", {Change.FORM: 3, Change.TRUST: -3}, "It's a team game, somebody muttered."]]],
]
## Events about somebody other than the friend.
const WHO: Dictionary[String, String] = {
	"mentor": "older", "row": "rival", "quote": "rival", "race": "rival", "advice": "rival",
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
	var possible: Array[Array] = EVENTS.filter(func(row: Array) -> bool:
		return row[0] not in lately and _can_happen(career, row[1], stats))
	if possible.is_empty():
		return
	var row: Array = possible[rng.randi_range(0, possible.size() - 1)]
	var friend := _who(career, WHO.get(row[0], "friend"), rng)
	var choices: Array[String] = []
	for option: Array in row[4]:
		choices.append(option[0])
	var m := Inbox.ask(career, Inbox.LIFE, _named(row[2], friend), _named(row[3], friend), choices, 1)
	m.event = row[0]
	m.player_id = career.controlled_player.id


## Carry out an answer. Returns false, having changed nothing, if the event isn't known.
static func answer(career: Career, m: InboxMessage, choice: int) -> bool:
	for row in EVENTS:
		if row[0] == m.event and choice < row[4].size():
			var option: Array = row[4][choice]
			for change: Change in option[1]:
				_change(career, change, option[1][change])
			m.text += "\n\n%s\n\n%s" % [option[2], effects_text(option[1])]
			return true
	return false


## "Morale up, energy well down".
static func effects_text(changes: Dictionary) -> String:
	var parts: Array[String] = []
	for change: Change in changes:
		if change in [Change.INJURY, Change.POTENTIAL]:
			continue   # the text says enough
		var amount: float = changes[change]
		var is_big := absf(amount) >= 8.0 if change != Change.MONEY else absf(amount) >= 5.0
		parts.append("%s %s%s" % [["Morale", "Trust", "Fame", "Form", "Energy", "Money", "", "", "Friendship"][change],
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
		Change.FRIENDSHIP: life.friendship = clampi(life.friendship + by, 0, 100)
		Change.INJURY:
			p.injury = "a sore knee"
			p.injury_weeks = maxi(p.injury_weeks, by)
			SquadRules.pick_best(career.managed_club)
			SeriesRules.replace_injured(career)


static func _can_happen(career: Career, when: String, stats: PlayerMatchStats) -> bool:
	var p := career.controlled_player
	var life := career.player_life
	if p.injury_weeks > 0:
		return false
	match when:
		"friend":     return PlayerCircle.friend(career) != null
		"close_friend": return PlayerCircle.is_close(career)
		"rival":      return PlayerCircle.rival(career) != null
		"known":      return life.fame >= 20
		"liked":      return life.fame >= 30 and p.trust >= 50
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


## Who it is about: the friend, the rival, or an older player who can teach them something.
static func _who(career: Career, which: String, rng: RandomNumberGenerator) -> String:
	var them := PlayerCircle.friend(career) if which == "friend" else PlayerCircle.rival(career)
	if which != "older" and them != null:
		return them.display_name
	var me := career.controlled_player
	var others := career.managed_club.squad.filter(func(p: PlayerData) -> bool:
		return p != me and (which != "older" or p.age >= 29))
	if others.is_empty():
		return "One of the coaches"
	return others[rng.randi_range(0, others.size() - 1)].display_name


static func _named(text: String, friend: String) -> String:
	return text % friend if "%s" in text else text
