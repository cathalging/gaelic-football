class_name PressQuestions
extends RefCounted
## PressQuestions — what reporters ask a manager, and what each answer does.
##
## To add one, add a row to ALL. Nothing else needs to change.

## What an answer moves: everybody's morale, that of the player asked about, the board's confidence,
## the morale of the next opponents, and how the press feels about the manager. PLEDGE is a promise to
## win the next match (see Press).
enum Effect { SQUAD, PLAYER, BOARD, OPPONENT, PRESS, PLEDGE }

## What a question is about. One of each is asked where there is one.
enum About { LAST_MATCH, NEXT_MATCH, ANYTHING }

## Key → what it is about, when it can be asked (see Press._subject), the question, and the answers: what the
## manager says, what it does, and the headline. {player}, {surname} (the same, for the second time), {rival} (the next opponents, or the last ones after a
## match), {club} and {manager} are filled in.
const ALL := {
	# ── The last match ─────────────────────────────────────────────────────────
	"won": [About.LAST_MATCH, "won", "A win over {rival}. How pleased are you with the performance?", [
		["Delighted. The players were outstanding.", {Effect.SQUAD: 4, Effect.PRESS: 1}, "{manager} hails \"outstanding\" {club}"],
		["A win is a win. We have plenty to work on.", {Effect.SQUAD: -1, Effect.BOARD: 2}, "Plenty to work on, says {manager}"],
		["We were lucky. {rival} deserved something.", {Effect.SQUAD: -3, Effect.PRESS: 4}, "{manager}: \"We were lucky\""]]],
	"won_big": [About.LAST_MATCH, "won_big", "You took {rival} apart. Is this the best team in the country?", [
		["On that form, who is better?", {Effect.SQUAD: 5, Effect.OPPONENT: 4, Effect.PRESS: 3}, "Who is better? asks {manager}"],
		["One match. Nobody gets a medal in the middle of a season.", {Effect.BOARD: 2, Effect.SQUAD: 1}, "Feet on the ground at {club}"],
		["I felt for {rival}. They are better than that.", {Effect.PRESS: 4}, "{manager} spares a thought for {rival}"]]],
	"won_scoring": [About.LAST_MATCH, "won_star", "{player} was the difference against {rival}. How good can {surname} be?", [
		["The best I have worked with.", {Effect.PLAYER: 12, Effect.SQUAD: -1, Effect.PRESS: 2}, "{surname} is the best I have had: {manager}"],
		["Very good. And fourteen others did the donkey work.", {Effect.PLAYER: 3, Effect.SQUAD: 3}, "{manager} praises the unsung fourteen"],
		["Ask me again when it has happened ten weeks in a row.", {Effect.PLAYER: -6, Effect.BOARD: 1, Effect.PRESS: 2}, "{surname} has it all to prove, says {manager}"]]],
	"lost": [About.LAST_MATCH, "lost", "You lost to {rival}. What went wrong?", [
		["That one is on me. I got it wrong.", {Effect.SQUAD: 4, Effect.BOARD: -2, Effect.PRESS: 2}, "\"That one is on me\": {manager} takes the blame"],
		["We didn't work hard enough. The players know it.", {Effect.SQUAD: -4, Effect.BOARD: 2, Effect.PRESS: 2}, "{manager} questions {club}'s work rate"],
		["Nothing much. The ball didn't bounce for us.", {Effect.SQUAD: 1, Effect.BOARD: -1}, "Bad bounce to blame, says {manager}"]]],
	"lost_big": [About.LAST_MATCH, "lost_big", "That was a hiding from {rival}. Have you lost the dressing room?", [
		["Not at all. Come to training and see for yourself.", {Effect.SQUAD: 3, Effect.PRESS: 3}, "{manager} opens the gates to the doubters"],
		["Some of them need to take a long look at themselves.", {Effect.SQUAD: -6, Effect.BOARD: 3, Effect.PRESS: 4}, "Take a long look at yourselves: {manager}'s blast"],
		["Next question.", {Effect.PRESS: -6, Effect.SQUAD: 1}, "Touchy {manager} dodges the question"]]],
	"lost_referee": [About.LAST_MATCH, "lost_close", "There was very little in it against {rival}. What did you make of the referee?", [
		["I have no complaints. The better team won.", {Effect.BOARD: 1, Effect.PRESS: 2, Effect.SQUAD: -1}, "No complaints from {manager}"],
		["I would need a longer interview.", {Effect.SQUAD: 4, Effect.BOARD: -3, Effect.PRESS: 4}, "{manager} takes aim at the referee"],
		["The referee had the same view as the rest of us. A bad one.", {Effect.SQUAD: 2, Effect.PRESS: 3, Effect.BOARD: -1}, "Referee needs glasses, hints {manager}"]]],
	"drew": [About.LAST_MATCH, "drew", "All square with {rival}. A point won or a point lost?", [
		["Won. That is a hard team to take anything from.", {Effect.SQUAD: 2, Effect.PRESS: 1}, "{manager} happy with a share"],
		["Lost. We should have been out of sight.", {Effect.SQUAD: -2, Effect.BOARD: 2}, "{manager} rues one that got away"],
		["I'll tell you at the end of the season.", {Effect.PRESS: 1}, "Ask me later, says {manager}"]]],
	"win_run": [About.LAST_MATCH, "win_run", "That is a lovely run of wins. Can anybody stop you?", [
		["Not if we keep playing like this.", {Effect.SQUAD: 5, Effect.OPPONENT: 5, Effect.PRESS: 3}, "{club} can't be stopped: {manager}"],
		["Any team can beat you on a wet day.", {Effect.BOARD: 1, Effect.SQUAD: 1}, "{manager} keeps the lid on it"],
		["Every run ends. Ours will too.", {Effect.SQUAD: -3, Effect.PRESS: 1}, "It can't last, admits {manager}"]]],
	"loss_run": [About.LAST_MATCH, "loss_run", "You can't buy a win at the moment. Are you the right person for the job?", [
		["I am. Judge me at the end of the season.", {Effect.BOARD: 3, Effect.PRESS: 1}, "\"Judge me at the end\": defiant {manager}"],
		["That is for others to decide.", {Effect.BOARD: -4, Effect.SQUAD: -2, Effect.PRESS: 2}, "Doubts grow over {manager}"],
		["Forget me. These lads are killing themselves for {club}.", {Effect.SQUAD: 6, Effect.BOARD: -1}, "{manager} stands by the players"]]],
	# ── The next match ─────────────────────────────────────────────────────────
	"next": [About.NEXT_MATCH, "next", "{rival} are up next. How do you see it going?", [
		["We will win. I'd put my house on it.", {Effect.PLEDGE: 1, Effect.SQUAD: 3, Effect.OPPONENT: 5, Effect.PRESS: 3}, "{manager} bets the house on beating {rival}"],
		["It will be very tight. They are a good side.", {Effect.OPPONENT: -1, Effect.PRESS: 1}, "{manager} expects a tight one"],
		["We only think about ourselves.", {Effect.SQUAD: 1, Effect.PRESS: -1}, "Eyes inward at {club}"]]],
	"next_strong": [About.NEXT_MATCH, "next_strong", "{rival} look stronger than you on paper. What chance have you?", [
		["Matches aren't played on paper.", {Effect.SQUAD: 4, Effect.PRESS: 2}, "Paper talk doesn't scare {manager}"],
		["We will beat them. Write that down.", {Effect.PLEDGE: 1, Effect.SQUAD: 5, Effect.OPPONENT: 6, Effect.PRESS: 5}, "Write it down: {manager} promises to beat {rival}"],
		["All the pressure is on them.", {Effect.OPPONENT: -4, Effect.SQUAD: 1, Effect.BOARD: -1}, "The pressure is on {rival}, says {manager}"]]],
	"next_weak": [About.NEXT_MATCH, "next_weak", "Everybody expects you to beat {rival}. Do you?", [
		["If we play well, there will be one winner.", {Effect.SQUAD: 2, Effect.OPPONENT: 3, Effect.BOARD: 1}, "One winner if we show up: {manager}"],
		["They have beaten better teams than us.", {Effect.OPPONENT: -2, Effect.SQUAD: -1, Effect.PRESS: 2}, "{manager} is full of respect for {rival}"],
		["I would be worried if we didn't.", {Effect.PLEDGE: 1, Effect.OPPONENT: 6, Effect.PRESS: 4, Effect.BOARD: 2}, "Worried if we don't win: {manager}'s dig at {rival}"]]],
	"next_cup": [About.NEXT_MATCH, "next_cup", "It is knockout football against {rival}. Are the nerves at you?", [
		["This is what you get out of bed for.", {Effect.SQUAD: 4, Effect.PRESS: 2}, "{manager} can't wait for {rival}"],
		["I haven't slept since Tuesday.", {Effect.PRESS: 5, Effect.SQUAD: -1}, "Sleepless nights for {manager}"],
		["We are going to win it.", {Effect.PLEDGE: 1, Effect.SQUAD: 5, Effect.OPPONENT: 5, Effect.PRESS: 3}, "We will win it, vows {manager}"]]],
	"next_team": [About.NEXT_MATCH, "next", "Will there be changes to the team for {rival}?", [
		["The team picks itself at the moment.", {Effect.SQUAD: 1, Effect.BOARD: 1}, "Same again for {club}"],
		["Everybody is playing for a place.", {Effect.SQUAD: 2, Effect.PRESS: 1}, "Nobody is safe at {club}"],
		["If you name your team first, I'll name mine.", {Effect.PRESS: 3, Effect.OPPONENT: -1}, "{manager} keeps the cards close"]]],
	"next_plan": [About.NEXT_MATCH, "next", "{rival} will have watched you closely. Have you something new for them?", [
		["We might. Wait and see.", {Effect.OPPONENT: -3, Effect.PRESS: 2}, "{manager} hints at a surprise for {rival}"],
		["No secrets here. Stop us if you can.", {Effect.SQUAD: 3, Effect.OPPONENT: 3}, "Stop us if you can: {manager}"],
		["They have more to worry about than us.", {Effect.OPPONENT: 4, Effect.SQUAD: 2, Effect.PRESS: 2}, "{manager} stirs it with {rival}"]]],
	"next_final": [About.NEXT_MATCH, "next_final", "A final against {rival}. What would winning it mean?", [
		["Everything. To the players, and every person in the place.", {Effect.SQUAD: 6, Effect.BOARD: 2, Effect.PRESS: 3}, "It would mean everything, says {manager}"],
		["It is another match, and we will treat it like one.", {Effect.SQUAD: 2, Effect.OPPONENT: -2}, "Just another match for {manager}"],
		["We haven't come this far to lose it.", {Effect.PLEDGE: 1, Effect.SQUAD: 6, Effect.OPPONENT: 3, Effect.PRESS: 3}, "{manager}: we haven't come this far to lose"]]],
	# ── Anything else ──────────────────────────────────────────────────────────
	"first_day": [About.ANYTHING, "first_day", "Welcome to {club}. What can the supporters expect from you?", [
		["Silverware. That is why I came.", {Effect.BOARD: -2, Effect.SQUAD: 5, Effect.PRESS: 4}, "{manager} promises silverware at {club}"],
		["Hard work, and a team they can be proud of.", {Effect.BOARD: 3, Effect.SQUAD: 2}, "Hard work first, says new boss {manager}"],
		["Patience. This will take time.", {Effect.BOARD: 2, Effect.SQUAD: -1, Effect.PRESS: -1}, "Be patient, {manager} tells {club}"]]],
	"first_past": [About.ANYTHING, "first_day", "People will want to know: what kind of manager are you?", [
		["A fair one. Play well and you stay in the team.", {Effect.SQUAD: 3}, "Form is all that counts for {manager}"],
		["A demanding one. Standards were too low here.", {Effect.SQUAD: -4, Effect.BOARD: 5, Effect.PRESS: 2}, "{manager} blasts low standards at {club}"],
		["An unemployed one until last week. So a grateful one.", {Effect.PRESS: 5, Effect.SQUAD: 1}, "{manager} gets a laugh on day one"]]],
	"home_county": [About.ANYTHING, "home", "You are one of their own. Does that make managing {club} harder?", [
		["Harder. I have to live there if it goes wrong.", {Effect.PRESS: 5}, "\"I have to live there\": {manager} on coming home"],
		["Easier. I know what the jersey means.", {Effect.SQUAD: 4, Effect.BOARD: 2}, "{manager} knows what the {club} jersey means"],
		["It makes no difference.", {Effect.PRESS: -1, Effect.SQUAD: -1}, "Just a job for {manager}"]]],
	"star": [About.ANYTHING, "star", "{player} has been your best player this season. Would you be lost without {surname}?", [
		["We would be a different team.", {Effect.PLAYER: 8, Effect.SQUAD: -1, Effect.PRESS: 1}, "{club} lost without {surname}: {manager}"],
		["Nobody is bigger than {club}.", {Effect.PLAYER: -5, Effect.BOARD: 3, Effect.SQUAD: 1}, "No stars at {club}, says {manager}"],
		["{surname} would be the first to tell you it's about the team.", {Effect.PLAYER: 4, Effect.SQUAD: 2}, "{surname} is all about the team"]]],
	"youngster": [About.ANYTHING, "youngster", "There is talk about young {player}. Is {surname} ready?", [
		["Good enough is old enough.", {Effect.PLAYER: 12, Effect.PRESS: 2}, "{surname} is ready now, says {manager}"],
		["Let us not put pressure on a young player.", {Effect.PLAYER: 2, Effect.BOARD: 1}, "Go easy on {surname}, asks {manager}"],
		["Not yet. There is a lot to learn.", {Effect.PLAYER: -7, Effect.PRESS: 1}, "{surname} not ready: {manager}"]]],
	"left_out": [About.ANYTHING, "left_out", "{player} hasn't been starting. Has there been a falling out?", [
		["Not at all. {surname} will play a big part this season.", {Effect.PLAYER: 9, Effect.PRESS: 1}, "{surname} has a big part to play"],
		["{surname} knows what is needed to get back in.", {Effect.PLAYER: -2, Effect.SQUAD: 1, Effect.BOARD: 1}, "The door is open for {surname}"],
		["I pick the team on training, and that is all I'll say.", {Effect.PLAYER: -9, Effect.PRESS: 4, Effect.BOARD: 2}, "{manager} hints at trouble with {surname}"]]],
	"out_of_form": [About.ANYTHING, "out_of_form", "{player} is going through a bad patch. Will you stick by {surname}?", [
		["Every day of the week. Form comes and goes.", {Effect.PLAYER: 10, Effect.SQUAD: 1}, "{manager} stands by {surname}"],
		["{surname} is under pressure for the jersey, like everyone.", {Effect.PLAYER: -4, Effect.BOARD: 2}, "{surname} is feeling the heat"],
		["I only see training. You see the highlights.", {Effect.PLAYER: 3, Effect.PRESS: -3}, "{manager} snaps at critics of {surname}"]]],
	"injury": [About.ANYTHING, "injury", "How big a loss is {player}?", [
		["Huge. You don't replace that.", {Effect.PLAYER: 7, Effect.SQUAD: -2}, "{surname} is a huge loss, admits {manager}"],
		["It is a chance for somebody else.", {Effect.SQUAD: 3, Effect.PLAYER: -2}, "Chance for somebody else at {club}"],
		["We'll cope. That is what a panel is for.", {Effect.BOARD: 1, Effect.SQUAD: 1}, "{club} will cope without {surname}"]]],
	"top": [About.ANYTHING, "top", "You are top of the table. Is the title yours to lose?", [
		["It is. And we won't lose it.", {Effect.SQUAD: 4, Effect.BOARD: 2, Effect.OPPONENT: 4, Effect.PRESS: 3}, "The title is ours, says {manager}"],
		["Nobody remembers who was top this week.", {Effect.BOARD: 1, Effect.PRESS: 1}, "{manager} plays down title talk"],
		["I haven't looked at the table.", {Effect.PRESS: -2, Effect.SQUAD: 1}, "Table? What table? asks {manager}"]]],
	"bottom": [About.ANYTHING, "bottom", "You are in trouble at the bottom. Will {club} stay up?", [
		["We will. I have never been relegated.", {Effect.SQUAD: 4, Effect.PRESS: 2, Effect.BOARD: 1}, "We will stay up, insists {manager}"],
		["It will go to the last day.", {Effect.SQUAD: -1, Effect.PRESS: 2}, "It will go to the wire: {manager}"],
		["Not playing like this, we won't.", {Effect.SQUAD: -4, Effect.BOARD: 2, Effect.PRESS: 3}, "{club} are going down like this: {manager}"]]],
	"board": [About.ANYTHING, "board_worried", "There are whispers that the board is losing patience. Do you feel their support?", [
		["I speak to them every week. They know the plan.", {Effect.BOARD: 4}, "The board knows the plan, says {manager}"],
		["You would have to ask them.", {Effect.BOARD: -4, Effect.PRESS: 4}, "All is not well at {club}"],
		["Results will answer that.", {Effect.PLEDGE: 1, Effect.SQUAD: 2, Effect.BOARD: 1}, "Results will do my talking: {manager}"]]],
	"window": [About.ANYTHING, "window", "The transfer window is open. Will there be new faces?", [
		["I'm happy with what I have.", {Effect.SQUAD: 4, Effect.BOARD: 1}, "No new faces needed at {club}"],
		["If the board opens the purse, I'll spend it.", {Effect.BOARD: -3, Effect.SQUAD: -1, Effect.PRESS: 4}, "{manager} asks the board to open the purse"],
		["There is always somebody you'd like.", {Effect.SQUAD: -1, Effect.PRESS: 2}, "{manager} has a shopping list"]]],
	"style": [About.ANYTHING, "any", "Some say the modern game is all hand passing. Where do you stand?", [
		["Kick it long and compete. It's a simple game.", {Effect.PRESS: 4}, "Kick it long! {manager} speaks up for the old ways"],
		["Keep the ball. The other crowd can't score without it.", {Effect.PRESS: 1, Effect.SQUAD: 1}, "Mind the ball, says {manager}"],
		["Win. Then you can call it whatever style you like.", {Effect.BOARD: 2}, "Winning is the only style for {manager}"]]],
	"supporters": [About.ANYTHING, "any", "The supporters travel in great numbers. Have you a message for them?", [
		["They are worth a couple of points to us every day.", {Effect.PRESS: 3, Effect.SQUAD: 2}, "{manager} thanks the {club} faithful"],
		["Bring your voices, and leave the advice at home.", {Effect.PRESS: 4, Effect.BOARD: -1}, "Leave the advice at home, {manager} tells fans"],
		["Keep coming. It'll get better.", {Effect.PRESS: 1, Effect.SQUAD: -1}, "It will get better, {manager} tells fans"]]],
	"routine": [About.ANYTHING, "any", "What does the week of a match look like for you?", [
		["Video, training, more video. My family has stopped asking.", {Effect.BOARD: 2, Effect.PRESS: 1}, "Inside the week of {manager}"],
		["I leave most of it to the players. They are adults.", {Effect.SQUAD: 3, Effect.BOARD: -1}, "{manager} trusts the players"],
		["Tea, mainly.", {Effect.PRESS: 5}, "Powered by tea: a week with {manager}"]]],
	"rules": [About.ANYTHING, "any", "If you could change one rule, what would it be?", [
		["Whichever one we were caught by last.", {Effect.PRESS: 4, Effect.SQUAD: 1}, "{manager} would change the rules, naturally"],
		["None. Leave the game alone.", {Effect.PRESS: 1, Effect.BOARD: 1}, "Leave the game alone, says {manager}"],
		["No interviews on a Thursday.", {Effect.PRESS: -3, Effect.SQUAD: 2}, "{manager} wants fewer interviews"]]],
	"captain": [About.ANYTHING, "veteran", "{player} is still going strong. What does {surname} bring to the group?", [
		["Everything. I would follow {surname} anywhere.", {Effect.PLAYER: 9, Effect.SQUAD: 2}, "{manager} would follow {surname} anywhere"],
		["Experience. You can't coach it.", {Effect.PLAYER: 4, Effect.BOARD: 1}, "You can't coach what {surname} has"],
		["Stories, mostly. The same four.", {Effect.PLAYER: 2, Effect.SQUAD: 2, Effect.PRESS: 3}, "{surname} and those four stories"]]],
}


## The keys of the questions that can be asked in a career.
static func for_career(_career: Career) -> Array:
	return ALL.keys()


static func row(key: String) -> Array:
	return ALL[key]
