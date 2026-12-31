class_name CareerGuide
extends RefCounted
## CareerGuide — what a career tells somebody new to it, and when: what each page of a hub is for, and
## what is worth a look in the first weeks. Only words: nothing in a career depends on it.
##
## Pages are known by the name of the hub button that opens them. Which ones somebody has seen is
## kept by GameSettings, as it is the person who learns and not the career.

## The last of the first weeks.
const FIRST_WEEKS := 4

## Hub button → what the page is for. Two lines at most.
const MANAGER_PAGES: Dictionary[String, String] = {
	"OverviewButton": "Each week: get ready if you want to, then play, watch or simulate the match. The small buttons under those are jobs that would help. None of them has to be done, and your team keeps its line-up, tactics and training until you change them.",
	"InboxButton": "Messages marked ! have a question for you, and some only wait a week or two for an answer. The rest are just to read. Before each match your assistant writes about how the other team plays.",
	"PressButton": "Before some matches a reporter wants a word. An answer changes the mood of your players, the board or the next opposition, and you see what it did straight after.",
	"PlayersButton": "Everyone on your team. Open a player to have a word with them or choose what they work on in training. +/- is how much their rating has changed this season.",
	"SquadButton": "Press a player and then another to swap them. Each swap shows what it would do to the team first. If you would rather not choose, the button on the right picks the best team for this week.",
	"TacticsButton": "The usual tactics are fine to start with. Each choice shows what it gains and costs, measured over many matches. Most are worth a point or two a match, so good players matter more.",
	"TrainingButton": "One plan for the whole squad, which stays until you change it. Harder training improves players faster, but it costs energy for the match and more of them get hurt.",
	"TeamTalkButton": "One talk before each match, for that match only. Pick what suits the moment: which team is stronger, how the players feel, and how the last match went.",
	"DressingRoomButton": "What your players are like, and who the others look up to. Pick a captain once and it keeps working. Up to three young players can learn from older ones. If anybody falls out, with you or each other, you can see it here.",
	"TableButton": "A win is worth two points and a draw one. For teams on the same points, the difference between scores for and against decides.",
	"FixturesButton": "Your season on one side, and everybody's matches in one round on the other. For how your players did in a match, see Match reports under Stats.",
	"StatsButton": "How your players are doing this season and who is best in the league. Match reports say how each of your matches was won or lost, and whether your tactics worked.",
	"OppositionButton": "Who you play next: their team, how they play, and where they are stronger or weaker than you. Weak forwards let you attack more, and weak backs are worth running at.",
	"HistoryButton": "Your seasons one by one, the best team of each week, who won the awards, and the matches and players to remember. A team of the season is picked when the matches are over.",
	"ManagersButton": "For playing with friends: each takes a club in this same career, at this computer or their own. On your own, there is nothing you need here.",
	"BainisteoirButton": "You as a manager. Skills work by themselves all the time. At the end of each season you get points to improve them with.",
	"ClubButton": "The club's money, what the board thinks of you, and what you can build or ask for. Keep near the board's aim: a board that loses patience can sack you, unless you turn that off here.",
	"TransfersButton": "Pick a player to bid for them. First you agree a fee with their club, then a wage with the player. Ratings are a guess until you send a scout. Most teams do fine without buying anybody.",
	"BackroomButton": "People who work away by themselves once you hire them. Each has levels, and each level costs money every week. A coach is a good first one. Weekly jobs you don't enjoy can go to your assistant, at the bottom.",
}
## Pages that are different when managing a county.
const COUNTY_PAGES: Dictionary[String, String] = {
	"ClubButton": "What the county board asks for, how it feels about you, and what you can ask of it. A board that loses patience can sack you, unless you turn that off here.",
	"TransfersButton": "Your players come from these clubs. Call up anybody who would improve your panel, at any time and for nothing. Nobody is bought or sold in a county career.",
	"BackroomButton": "People who work away by themselves once you give them levels. The board pays for a few levels, and a coach is a good first one. Weekly jobs you don't enjoy can go to your assistant, at the bottom.",
}
const PLAYER_PAGES: Dictionary[String, String] = {
	"HomeButton": "Each week: read what the manager wants from you, then play or simulate the match. You control only your own player. Good matches win you a place, and raise how good you can become.",
	"InboxButton": "Messages marked ! have a question for you, and some only wait a week or two for an answer. Offers from other clubs come here too.",
	"WeekButton": "How you spend every week until you change it. Working on one thing improves it faster and the rest slower. Extra sessions and little rest leave you tired for the match.",
	"MeButton": "What you are good at, and what the manager thinks of you. If you aren't getting games you can ask for more, or to go on loan to a smaller club. Under Trademarks you pick what you are known for.",
	"LifeButton": "What your manager likes, your friend at the club, the rival for your place, and what money can buy. Everything you buy helps a little every week, for good.",
	"HistoryButton": "What you are going for this season, the records at your club, and everything you have won. Your first match and your hundredth are kept in Your story.",
	"TeamButton": "The team the manager has picked for the next match, with you in green. The manager looks at rating, energy, form and trust.",
	"TableButton": "A win is worth two points and a draw one. For teams on the same points, the difference between scores for and against decides.",
	"FixturesButton": "Your club's season on one side, and everybody's matches in one round on the other. For how you did in a match, see Match reports under Stats.",
	"StatsButton": "How you and your team-mates are doing this season, who is best in the league, and a report of each match.",
	"PeopleButton": "For playing with friends: each has a player of their own in this same career, at this computer or their own. On your own, there is nothing you need here.",
}


## Something to say on the front page for a week, and pages worth opening.
class Week:
	extends RefCounted
	var title := ""
	var text := ""
	## [name of the hub button, what to call it here]
	var steps: Array[Array] = []

	func _init(its_title: String, its_text: String, its_steps: Array[Array]) -> void:
		title = its_title
		text = its_text
		steps = its_steps


## What a page is for, or "".
static func page_text(career: Career, button: String) -> String:
	if career.is_player_career():
		return PLAYER_PAGES.get(button, "")
	if career.world == Career.COUNTY and COUNTY_PAGES.has(button):
		return COUNTY_PAGES[button]
	return MANAGER_PAGES.get(button, "")


## The page's name among the pages somebody has seen. The same button can open different pages.
static func page_key(career: Career, button: String) -> String:
	if career.is_player_career():
		return "player/" + button
	return ("county/" if career.world == Career.COUNTY and COUNTY_PAGES.has(button) else "manager/") + button


## What to say on the front page this week, or null for nothing. In the first weeks, pages already
## seen are left out, so somebody who knows their way around is told nothing.
static func week(career: Career, seen: Array[String]) -> Week:
	if not career.history.is_empty() or career.is_sacked or LeagueRules.is_season_over(career):
		return null
	var out := _first_weeks(career)
	if out != null:
		out.steps = out.steps.filter(func(step: Array) -> bool: return page_key(career, step[0]) not in seen)
		return out if not out.steps.is_empty() else null
	return _later(career)


static func _first_weeks(career: Career) -> Week:
	if career.current_round > FIRST_WEEKS:
		return null
	if career.is_player_career():
		return _players_first_weeks(career)
	var is_county := career.world == Career.COUNTY
	match career.current_round:
		1:
			return Week.new("Your first week", "Your team is picked and ready, so you can go straight to the match. If you would like to look around first, start with these.",
					[["PlayersButton", "Meet the players"], ["SquadButton", "See the team"]])
		2:
			return Week.new("Your second week", "You can call up better players from the clubs in your county at any time. Tactics are there when you want them." if is_county \
					else "Clubs can only buy and sell until this week's match, and then not until round %d. You don't have to buy anybody." % TransferRules.WINDOWS[1][0],
					[["TransfersButton", "See the clubs" if is_county else "Look at transfers"], ["TacticsButton", "See the tactics"]])
		3:
			return Week.new("Your third week", "Two things that keep working by themselves once you have set them up.",
					[["DressingRoomButton", "Pick a captain"], ["TrainingButton", "Set the training"]])
	return Week.new("Your fourth week", "The board judges you on its target. Any weekly job that is no fun can be left to your assistant.",
			[["ClubButton", "See the board"], ["BackroomButton", "Get some help"]])


static func _players_first_weeks(career: Career) -> Week:
	match career.current_round:
		1:
			return Week.new("Your first week", "You can go straight to the match. You also choose how to train and rest, and it stays that way every week until you change it.",
					[["WeekButton", "Plan your week"]])
		2:
			return Week.new("Your second week", "Trust is what the manager thinks of you. Good matches and met targets raise it, and it helps you into the team.",
					[["TeamButton", "See who is ahead"], ["MeButton", "See how you stand"]])
		3:
			return Week.new("Your third week", "You earn a wage every week. It can pay for people who help you, and for things that make life easier.",
					[["LifeButton", "See what money buys"]])
	return null


## Later in the first season, when something comes up that hasn't before.
static func _later(career: Career) -> Week:
	var now := career.current_round
	if career.world == Career.COUNTY:
		if now == ChampionshipRules.week_of(career, 0):
			return Week.new("The championship", "From here it is knock-out. If you lose in your province, you still play in the All-Ireland series or the Tailteann Cup.",
					[["ClubButton", "See the board"]])
		return null
	var window: Array = TransferRules.WINDOWS[1]
	if now == window[0]:
		if career.is_player_career():
			return Week.new("Transfers are open", "Other clubs can bid for you until round %d is played. If one does, it comes to your inbox, and you decide." % window[1],
					[["MeButton", "See how you stand"]])
		return Week.new("Transfers are open again", "This is the last chance to buy and sell this season. It closes once round %d is played." % window[1],
				[["TransfersButton", "Look at transfers"]])
	if now == window[1] + 1 and not career.is_player_career():
		return Week.new("Contracts", "Players in their last year can now agree to join another club for nothing. Offer new contracts to those you want.",
				[["PlayersButton", "Look at contracts"]])
	return null
