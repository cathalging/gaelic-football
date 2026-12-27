class_name MailEvents
extends RefCounted
## MailEvents — what turns up in a manager's inbox during the week and needs a decision, where every
## answer gives something and costs something.
##
## To add one, add a row to ALL. Nothing else needs to change.

## What an answer changes. SQUAD, ENERGY and FORM are everybody's; the ones that start with PLAYER, and GROWTH,
## are for the player it is about. GROWTH is points of ability in what they are weakest at.
enum Effect { SQUAD, ENERGY, FORM, PLAYER, PLAYER_ENERGY, PLAYER_FORM, GROWTH, BOARD, PRESS }

## Key → who writes (a job in People, or PLAYER for the player it is about), when it can happen (see
## Mail._subject), the title, the text, and the answers: what it says, what it does, and what came of it.
## {player}, {surname}, {club} and {rival}, the next opponents, are filled in.
const ALL := {
	# ── Players ────────────────────────────────────────────────────────────────
	"exams": [Inbox.PLAYER, "county_young", "Exams", "I have exams all next week and I am miles behind. Could I miss training? I would still be there for the match.", [
		["Take the week. Good luck.", {Effect.PLAYER: 12, Effect.PLAYER_FORM: -6}, "{surname} passed everything, and is a bit rusty."],
		["Come to one session.", {Effect.PLAYER: 2, Effect.PLAYER_FORM: -2}, "{surname} came with a book in the bag."],
		["Football comes first.", {Effect.PLAYER: -14, Effect.BOARD: -1}, "{surname} was there every night, in body at least."]]],
	"night_shift": [Inbox.PLAYER, "county", "Night shifts", "They have me on nights at work and I am out on my feet at training. Is there anything you can do?", [
		["I'll ring your boss.", {Effect.PLAYER: 9, Effect.PLAYER_ENERGY: 8}, "It turns out the boss is a {club} supporter."],
		["Skip training, just rest.", {Effect.PLAYER: 4, Effect.PLAYER_ENERGY: 12, Effect.PLAYER_FORM: -5}, "{surname} slept for most of the week."],
		["We all have jobs.", {Effect.PLAYER: -10, Effect.SQUAD: 1}, "Some of the older players nodded. {surname} didn't."]]],
	"travel": [Inbox.PLAYER, "county", "The long road", "I'm working in Dublin and the drive down for training is killing me. A few of us could train together up here once a week instead.", [
		["Do that. I'll send a coach.", {Effect.PLAYER: 9, Effect.PLAYER_ENERGY: 8, Effect.BOARD: -2}, "The Dublin session is popular. The treasurer has seen the bill for petrol."],
		["No, we train together.", {Effect.PLAYER: -7, Effect.SQUAD: 2}, "{surname} is still driving."]]],
	"homesick": [Inbox.PLAYER, "pro_young", "Homesick", "I haven't been home since I signed. Could I go for a few days?", [
		["Go home. Come back for the match.", {Effect.PLAYER: 14, Effect.PLAYER_ENERGY: -6, Effect.PLAYER_FORM: -3}, "{surname} came back with a smile and a cake for the squad."],
		["Bring your family over instead.", {Effect.PLAYER: 8, Effect.BOARD: -1}, "The club put them up for the weekend."],
		["You're a professional now.", {Effect.PLAYER: -12, Effect.PLAYER_FORM: 2}, "{surname} said no more about it. To you."]]],
	"baby": [Inbox.PLAYER, "adult", "Some news", "We had a baby girl last night! Both doing great. I haven't slept, but I can play if you need me.", [
		["Congratulations. Take the week.", {Effect.PLAYER: 15, Effect.SQUAD: 2, Effect.PLAYER_FORM: -5}, "The squad clubbed together for a very small {club} jersey."],
		["Congratulations. See you at training.", {Effect.PLAYER: 3, Effect.PLAYER_ENERGY: -10}, "{surname} fell asleep in the stretching circle."]]],
	"extra_work": [Inbox.PLAYER, "young", "Staying behind", "I want to get better, and quickly. Would you stay behind with me after training this week?", [
		["Every evening, if you like.", {Effect.GROWTH: 1, Effect.PLAYER: 6, Effect.PLAYER_ENERGY: -14}, "You can see the difference already. {surname} is exhausted."],
		["One evening. Mind your legs.", {Effect.PLAYER: 4, Effect.PLAYER_FORM: 4, Effect.PLAYER_ENERGY: -4}, "A good hour's work."],
		["Get some rest instead.", {Effect.PLAYER: -3, Effect.PLAYER_ENERGY: 6}, "{surname} went home early, and not very happy."]]],
	"confidence": [Inbox.PLAYER, "out_of_form", "I can't buy a score", "Nothing is going right for me. Should I be worried about my place?", [
		["You're playing. Stop thinking.", {Effect.PLAYER: 12, Effect.PLAYER_FORM: 6}, "{surname} walked out a foot taller."],
		["Let's go through the video.", {Effect.PLAYER_FORM: 10, Effect.PLAYER: -2}, "It wasn't fun to watch, but {surname} spotted the problem."],
		["Yes, you should.", {Effect.PLAYER: -12, Effect.PLAYER_FORM: 4, Effect.SQUAD: 1}, "It was honest, anyway."]]],
	"veteran": [Inbox.PLAYER, "veteran", "The body isn't what it was", "I need a lighter week, or there will be nothing left of me by the summer.", [
		["Do your own programme this week.", {Effect.PLAYER: 8, Effect.PLAYER_ENERGY: 14, Effect.PLAYER_FORM: -3}, "{surname} swam, slept, and turned up fresh."],
		["Help me coach instead.", {Effect.PLAYER: 5, Effect.FORM: 2, Effect.PLAYER_FORM: -4}, "The younger players hung on every word."],
		["Same as everyone else.", {Effect.PLAYER: -9, Effect.PLAYER_ENERGY: -4}, "{surname} did every run, and said nothing."]]],
	"captain": [Inbox.PLAYER, "star", "A word from the dressing room", "The lads are flat. I think a night out together would do us good.", [
		["Go on. I'm buying.", {Effect.SQUAD: 7, Effect.ENERGY: -8, Effect.PLAYER: 4}, "There was singing. There were sore heads."],
		["Bring them bowling.", {Effect.SQUAD: 4, Effect.ENERGY: -2}, "The goalkeeper won, and won't stop talking about it."],
		["Not before a match.", {Effect.SQUAD: -4, Effect.ENERGY: 3, Effect.BOARD: 1}, "An early night all round."]]],
	# ── The people you work with ───────────────────────────────────────────────
	"row": [People.ASSISTANT, "any", "Words at training", "{player} and one of the backs squared up to each other tonight. I got between them. What do you want to do?", [
		["Send them both home.", {Effect.PLAYER: -8, Effect.SQUAD: 2, Effect.BOARD: 1}, "Order was restored."],
		["Make them room together.", {Effect.PLAYER: 3, Effect.SQUAD: 2, Effect.ENERGY: -2}, "They were laughing by breakfast. Nobody else got any sleep."],
		["I like the edge. Leave it.", {Effect.FORM: 3, Effect.SQUAD: -3}, "Training was fierce all week."]]],
	"double_session": [People.ASSISTANT, "any", "An extra session?", "We look a bit off the pace to me. I could put on an extra session before we play {rival}.", [
		["Do it, and make it hard.", {Effect.FORM: 6, Effect.ENERGY: -10, Effect.SQUAD: -2}, "They were sharp, and they were shattered."],
		["A walk-through, no running.", {Effect.FORM: 2, Effect.ENERGY: -1}, "Everyone knows their job."],
		["Give them the night off.", {Effect.SQUAD: 3, Effect.ENERGY: 5, Effect.FORM: -2}, "Nobody argued."]]],
	"knock": [People.PHYSIO, "tired", "I'm worried about {player}", "{player} is carrying a lot of tiredness, and that is when people get hurt. I'd like a few days with no training.", [
		["Rest {surname} completely.", {Effect.PLAYER_ENERGY: 18, Effect.PLAYER_FORM: -5}, "Feet up, by order of the physio."],
		["Light work only.", {Effect.PLAYER_ENERGY: 9, Effect.PLAYER_FORM: -2}, "A bit of cycling and a lot of stretching."],
		["{surname} will be grand.", {Effect.PLAYER: 2, Effect.PLAYER_ENERGY: -4}, "The physio wrote it down, with the date."]]],
	"ice_baths": [People.PHYSIO, "any", "Ice baths", "I have found somebody who will lend us six ice baths. The players will hate them, but they'll recover quicker.", [
		["Into the ice with them.", {Effect.ENERGY: 6, Effect.SQUAD: -3}, "You could hear it from the car park."],
		["Whoever wants to.", {Effect.ENERGY: 2}, "Four of them did. One of them twice."],
		["Hot tea instead.", {Effect.SQUAD: 2}, "The tea went down very well."]]],
	"prospect": [People.ACADEMY, "young", "Keep an eye on {player}", "I have known {player} for years. There is a serious footballer in there. A week of one-to-one coaching would bring it out.", [
		["Give {surname} the week.", {Effect.GROWTH: 1, Effect.PLAYER: 5, Effect.SQUAD: -1}, "{surname} has come on. One or two others wondered where theirs was."],
		["{surname} can learn from the seniors.", {Effect.PLAYER: 3, Effect.PLAYER_FORM: 3}, "{surname} was paired with the oldest player in the squad."],
		["All in good time.", {Effect.PLAYER: -3}, "The youth coach went away muttering."]]],
	"open_day": [People.ACADEMY, "any", "The children want to meet you", "Two hundred under-tens are coming on Wednesday. Could some of the players come out to them?", [
		["All of them will be there.", {Effect.BOARD: 3, Effect.SQUAD: 3, Effect.ENERGY: -4, Effect.PRESS: 2}, "It went on for three hours. There are photographs."],
		["I'll go myself.", {Effect.BOARD: 2, Effect.PRESS: 2}, "You were beaten by a seven-year-old in the shoot-out."],
		["Not this week.", {Effect.BOARD: -2, Effect.ENERGY: 2}, "They got signed posters."]]],
	# ── The office ─────────────────────────────────────────────────────────────
	"sponsor": [People.CHAIR, "any", "The sponsor's lunch", "Our sponsor would like the team at a lunch on Thursday. I said I'd ask, but I'd take it as a favour.", [
		["We'll all be there.", {Effect.BOARD: 6, Effect.ENERGY: -5, Effect.SQUAD: -2}, "The speeches were long. The chairperson is delighted."],
		["You can have me and {player}.", {Effect.BOARD: 3, Effect.PLAYER: -3}, "{surname} had two desserts."],
		["We have a match to win.", {Effect.BOARD: -5, Effect.SQUAD: 2}, "The sponsor ate alone."]]],
	"pick_nephew": [People.CHAIR, "young", "About {player}", "I would never interfere with the team. But {player} is a neighbour of mine, and people have been asking.", [
		["Then don't interfere.", {Effect.BOARD: -4, Effect.SQUAD: 4}, "Word got around the dressing room. They liked it."],
		["I'll keep an eye on {surname}.", {Effect.BOARD: 2, Effect.PLAYER: 3}, "You promised nothing, very politely."]]],
	"bus": [People.SECRETARY, "away", "The bus to {rival}", "The good bus is booked for a wedding. I can get the old one, or put everyone in a hotel the night before.", [
		["Book the hotel.", {Effect.ENERGY: 5, Effect.SQUAD: 3, Effect.BOARD: -3}, "A good night's sleep, and a very good breakfast."],
		["The old bus will do.", {Effect.ENERGY: -5, Effect.BOARD: 2}, "It only broke down once."],
		["They can make their own way.", {Effect.SQUAD: -4, Effect.BOARD: 1}, "Two cars got lost."]]],
	"pitch": [People.SECRETARY, "home_match", "The state of the pitch", "The pitch is like a bog. The groundskeeper wants the team off it until the match.", [
		["Train somewhere else.", {Effect.BOARD: 2, Effect.FORM: -2, Effect.SQUAD: 1}, "The pitch looked well on the day."],
		["We need it. Train as usual.", {Effect.FORM: 3, Effect.BOARD: -2}, "The groundskeeper isn't speaking to you."]]],
	"jersey": [People.SECRETARY, "pro", "Boot money", "A bootmaker wants our players to wear a new model for a week, and will pay the club well for it.", [
		["Sign it.", {Effect.BOARD: 4, Effect.FORM: -4}, "The accounts look better. The feet look worse."],
		["Let them wear what they like.", {Effect.SQUAD: 2, Effect.BOARD: -1}, "Comfort won."]]],
	# ── Supporters ─────────────────────────────────────────────────────────────
	"quiz": [People.SUPPORTER, "any", "Quiz night", "We're having a quiz on Tuesday to raise money for the club. Would you ask the questions?", [
		["I will, and I'll bring players.", {Effect.BOARD: 3, Effect.SQUAD: 2, Effect.ENERGY: -3}, "The full-back line came last."],
		["I'll do it myself.", {Effect.BOARD: 2}, "There was a row about question nine."],
		["I'm up to my eyes.", {Effect.BOARD: -2}, "They asked the manager of the hurling team."]]],
	"open_training": [People.SUPPORTER, "won", "Can we come and watch?", "Everybody is talking about the team. Would you open training to supporters this week?", [
		["Open the gates.", {Effect.SQUAD: 5, Effect.PRESS: 3, Effect.FORM: -2}, "Hundreds came. The players showed off."],
		["Behind closed doors, sorry.", {Effect.FORM: 3, Effect.PRESS: -2}, "A quiet, useful week."]]],
	"banner": [People.SUPPORTER, "lost", "Some of them aren't happy", "There is talk of a banner about you at the next match. I could have a word, or you could come and talk to them.", [
		["I'll come and face them.", {Effect.BOARD: 3, Effect.PRESS: 3, Effect.SQUAD: 1}, "It was loud, and then it wasn't. They shook your hand."],
		["Have a word for me.", {Effect.BOARD: 1}, "No banner."],
		["Let them make their banner.", {Effect.PRESS: 2, Effect.SQUAD: -3}, "The spelling was poor, but everyone could read it."]]],
}
