class_name CommentaryLines
extends RefCounted
## CommentaryLines — everything the commentator can say, for Commentary. Data only.
##
## Commentary fills in {who} (the player it is about), {other} (whoever set it up), {team} (their team),
## {rival} (the other one), {gap} ("a point", "two points"), {count} ("three"), {nth} ("third") and
## {left} (the minutes to go). Teams take a plural: "{team} lead". A line must be true every time its
## moment comes up, never call anybody he or she, and fit on one line of the screen: under 80 letters.

const LINES: Dictionary[StringName, Array] = {
	# ── The start of each half ──
	&"start_final": [
		"This is it. {team} against {rival}, and only one gets the cup.",
		"Final day. All the training, all the travelling, for this.",
		"{team} and {rival}. By tonight one of them will be champions.",
	],
	&"start_derby": [
		"Derby day. {team} and {rival} know each other far too well.",
		"Neighbours for the rest of the year. Not today.",
		"{team} against {rival}. This one gets talked about all year.",
	],
	&"start": [
		"The ball is in, and {team} against {rival} is under way.",
		"Up it goes, and we're off.",
		"{team} and {rival}, sixty minutes to settle it.",
		"Here we go, then. {team} against {rival}.",
	],
	&"second_level": [
		"All square. Whoever wants it more from here.",
		"Level at the break, so it all starts again.",
	],
	&"second_close": [
		"Only {gap} between them. There's plenty left in this.",
		"{team} lead by {gap}, and that's nothing at all.",
	],
	&"second_led": [
		"{team} lead by {gap}. {rival} need something, and soon.",
		"A big half ahead for {rival}, who are {gap} behind.",
	],
	&"extra": [
		"Tired legs now. It's as much in the head as anywhere.",
		"More football. Nobody here is complaining.",
	],

	# ── Cards and injuries ──
	&"yellow": [
		"{who} goes into the book.",
		"A yellow card for {who}, who can't afford another.",
		"The referee has seen enough. Yellow for {who}.",
		"No arguments from {who}. That is a yellow all day.",
	],
	&"black": [
		"A black card! {who} is gone for ten minutes.",
		"That's as cynical as they come. {who} is off to the sin bin.",
		"{team} are a player short for ten minutes, and {rival} know it.",
	],
	&"red": [
		"A red card! {who} is gone, and {team} are a player short for good.",
		"Straight red. {who} can have no complaints.",
	],
	&"red_second": [
		"A second card for {who}, and that means red!",
		"{who} was warned already. Off for good this time.",
	],
	&"back_on": [
		"{who} has served the ten minutes and is back in.",
		"Back comes {who} from the sin bin.",
	],
	&"hurt": [
		"{who} has pulled up. That doesn't look good.",
		"{who} is in trouble here, and hobbling.",
		"Worry for {team}. {who} is hurt.",
	],

	# ── Goals ──
	&"goal": [
		"{who}! That's in the net, and {rival} are rocking.",
		"What a finish from {who}!",
		"{who} saw the gap and didn't have to be asked twice.",
		"The keeper hadn't a hope. {who} with the goal.",
		"{who} goes for the net and gets it!",
		"That's the score {team} were looking for.",
	],
	&"goal_set_up": [
		"{other} does the hard work and {who} does the rest!",
		"A lovely ball from {other}, and {who} buries it!",
		"{other} to {who}, and into the net!",
	],
	&"goal_turns": [
		"{who}! That turns this match on its head!",
		"Would you believe it? {who} has changed everything!",
		"A goal, now, of all times! {who}!",
	],
	&"goal_back_in": [
		"{who} drags {team} back into this!",
		"Don't write {team} off yet. A goal changes everything.",
		"Game on again! Only {gap} in it.",
	],
	&"goal_seals": [
		"{who} finds a way through, and that could be that.",
		"That might be the end of {rival}. {team} lead by {gap}.",
		"{team} are out of sight now.",
	],
	&"goal_again": [
		"{who} again! That's {count} goals now!",
		"Will somebody pick up {who}? {count} goals!",
	],
	&"goal_penalty": [
		"{who} buries the penalty!",
		"No nerves from {who}. Straight into the net.",
	],
	&"goal_odd": [
		"In it goes, and nobody is sure how. {team} won't care.",
		"A disaster for {rival}! They've put it in their own net.",
	],

	# ── Points that change the match ──
	&"late_level": [
		"{who} levels it! Who'd be a manager?",
		"All square again! Hold on to your hats.",
		"{who} with ice in the veins. Level!",
	],
	&"late_lead": [
		"{who} puts {team} in front! What a time to do it!",
		"{team} lead, and the clock is on their side.",
		"Could that be the winner? {who} thinks so!",
	],
	&"late_gap": [
		"Down to {gap}. {rival} are feeling this now.",
		"{team} are coming. Only {gap} in it.",
		"{who} keeps {team} alive. {gap} between them.",
	],
	&"first": [
		"{who} gets the first score of the day.",
		"First blood to {team}, through {who}.",
		"{who} opens the scoring, and {team} are up and running.",
	],
	&"off_the_mark": [
		"{who} gets {team} off the mark at last.",
		"{team} finally have something on the board.",
	],
	&"level": [
		"{who} levels it.",
		"All square again, thanks to {who}.",
		"Nothing between them now.",
	],
	&"level_again": [
		"Level for the {nth} time. You couldn't separate them.",
		"All square again. That's {count} times now.",
	],
	&"lead": [
		"{who} puts {team} in front.",
		"{team} take the lead.",
		"Now {rival} have to chase it.",
	],

	# ── Runs, tallies and gaps ──
	&"run": [
		"That's {count} scores in a row for {team}. They're flying.",
		"{count} without reply. {rival} need to stop this.",
		"{team} can't miss. {count} on the trot.",
		"{rival} haven't had a sniff. {count} in a row for {team}.",
	],
	&"drought_over": [
		"{who} ends the wait. {team} needed that badly.",
		"At last. {team} had forgotten what a score looks like.",
	],
	&"tally": [
		"{who} again. That's {count} scores now.",
		"Give {who} an inch and you're in trouble. {count} scores.",
		"{count} scores for {who}. Some day's work.",
		"Somebody needs to get closer to {who}. {count} scores.",
	],
	&"sub": [
		"{who} came off the bench for exactly this.",
		"Fresh legs, and a score from {who}.",
		"What a change that was. {who} makes a mark.",
	],
	&"clear": [
		"{team} are pulling away. {gap} in it now.",
		"{gap} the gap. {rival} are in bother.",
	],
	&"closer": [
		"{team} are chipping away. Down to {gap}.",
		"Only {gap} in it now.",
		"{rival} can hear {team} coming. {gap} in it.",
	],
	&"two": [
		"{who} from way out! That's worth two.",
		"From outside the arc, and never in doubt. Two for {who}.",
		"{who} had no right to try that. Two points!",
		"What a strike. {who} makes it count double.",
	],
	&"two_free": [
		"From there? {who} lands it for two.",
		"A monster of a free. Two points for {who}.",
	],

	# ── Ordinary points ──
	&"set_up": [
		"{other} finds {who}, who does the rest.",
		"Good hands from {other}, good finish from {who}.",
		"{other} sees it, {who} kicks it.",
		"Lovely link-up. {other} to {who}, and over.",
		"{who} won't forget who gave that pass. Well done, {other}.",
	],
	&"point": [
		"{who} makes it look easy.",
		"Over it goes. {who} with the score.",
		"Straight between the posts from {who}.",
		"Tidy from {who}.",
		"{who} had one look and that was enough.",
		"You can't give {who} that much room.",
		"{who} takes the point on offer.",
		"Good football from {team}, and a good score.",
	],
	&"free": [
		"{who} makes no mistake from the free.",
		"{rival} pay for the foul. {who} taps it over.",
		"Give away frees and {who} will punish you.",
	],
	&"forty_five": [
		"The 45 sails over from {who}.",
		"{who} nails the 45.",
	],

	# ── Wides, saves and blocks ──
	&"wide_close": [
		"Inches! {team} thought that was in.",
		"Oh, so close.",
		"That shaved the post on the way by.",
		"A coat of paint in it.",
		"Another foot and that's over.",
		"{who} had the hands half up to celebrate.",
		"So near. {who} can only look at it.",
	],
	&"wide": [
		"{who} will want that one back.",
		"Never looked like it.",
		"That one's in the car park.",
		"The wrong option from {who}.",
		"Pulled it. Badly.",
	],
	&"wides": [
		"Wide again. That's {count} for {team} today.",
		"{count} wides for {team}. You can't live like that.",
		"{team} are kicking this away. {count} wides.",
	],
	&"wide_late": [
		"Oh no! {who} will see that one tonight in bed.",
		"Wide! And {team} may not get another chance.",
		"The moment was there for {who}, and it's gone.",
	],
	&"penalty_missed": [
		"{who} has missed the penalty! Unbelievable!",
		"The penalty is gone! {rival} are off the hook!",
	],
	&"save": [
		"Good hands from {who}.",
		"{who} was right behind it.",
		"Safe as houses, {who}.",
	],
	&"save_great": [
		"What a save by {who}!",
		"{who} at full stretch! How did that stay out?",
		"That was going in until {who} got there.",
		"{who} has no business saving that!",
		"{who} says no! Brilliant goalkeeping!",
		"Fingertips! {who} keeps it out!",
	],
	&"save_again": [
		"{who} again! That's {count} saves.",
		"They can't get past {who}. {count} saves now.",
		"{who} is having some day. {count} saves.",
		"It's {who} against {rival} at this stage. {count} saves.",
	],
	&"save_late": [
		"{who} saves the day! What a time for it!",
		"{who}! That save could win the match!",
	],
	&"save_penalty": [
		"{who} saves the penalty! Would you look at that!",
		"The penalty is stopped! {who} is the hero!",
	],
	&"block": [
		"{who} puts everything in front of that.",
		"Brave from {who}. That was goal-bound or over.",
		"{who} times the block to perfection.",
		"Bodies on the line for {team}.",
	],

	# ── Winning the ball ──
	&"cleared": [
		"{who} gets in where it hurts and wins it back.",
		"Great defending. {who} saw the danger.",
		"{team} were in trouble there until {who} arrived.",
		"{who} reads it like a book.",
		"No way through. {who} made sure of that.",
		"{rival} had ideas there. {who} had other ones.",
		"Not today, says {who}.",
		"Strong from {who}, right when it was needed.",
		"{who} smelled that one coming.",
	],
	&"won_late": [
		"Huge from {who}. Every ball counts now.",
		"{who} wins it, and {team} go again.",
		"What a time to win a ball. {who}!",
	],

	# ── Penalties ──
	&"penalty": [
		"Penalty to {team}! This is a big moment.",
		"The referee points to the spot. A chance of a goal for {team}!",
	],
	&"shootout": [
		"Penalties. Nobody wants to be the one who misses.",
		"It comes down to this. One kick at a time.",
	],
	&"shootout_goal": [
		"{who} makes it look simple.",
		"Never in doubt from {who}.",
		"{who} buries it.",
		"Nerves? What nerves?",
	],
	&"shootout_saved": [
		"Saved! {who} guessed right!",
		"{who} gets a hand to it!",
	],
	&"shootout_missed": [
		"{who} can't believe it.",
		"Oh, {who}. You'd have to feel for anybody there.",
	],

	# ── The clock ──
	&"time_level": [
		"{left} minutes left, and nothing between them.",
		"{left} to go. Next score could be the one that matters.",
	],
	&"time_close": [
		"{left} minutes left, {gap} in it. Nobody's leaving early.",
		"{left} to go, and {rival} need {gap} to level.",
	],
	&"time_over": [
		"{team} are home and hosed here.",
		"{rival} are playing for pride now.",
	],
	&"drought": [
		"No score in {count} minutes. The backs are on top.",
		"The scores have dried up. {count} minutes since the last.",
	],

	# ── The last word, on the board at full time ──
	&"end_draw": [
		"Nobody deserved to lose that",
		"Honours even, and they'll have to do it again some day",
	],
	&"end_point": [
		"A single point in it. They'll be talking about that one for years",
		"By the skin of their teeth",
	],
	&"end_comeback": [
		"They were {count} points down at one stage. Never give up",
		"What a comeback, from {count} points behind",
	],
	&"end_close": [
		"It was there for either of them right to the end",
		"{team} hold on. {rival} gave it everything",
	],
	&"end_rout": [
		"One-way traffic, and plenty of it",
		"{team} were in a different league today",
	],
	&"end": [
		"{team} were the better side when it counted",
		"A good day's work from {team}",
	],
}
