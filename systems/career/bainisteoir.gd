class_name Bainisteoir
extends RefCounted
## Bainisteoir — who a manager is and what they are good at. The person playing creates one, and earns
## points at the end of each season to get better at the job.
##
## Everything here goes through the functions of a club's manager, which give the ordinary value for
## clubs the computer runs and for managers without a profile. So a skill of 0 changes nothing.

enum Skill { COACHING, YOUTH, MOTIVATION, FITNESS, MEDIA }

const MOST := 5
## Name, and what each level does.
const SKILLS: Array[Array] = [
	["Coaching", "Players improve %d%% faster in training.", 4],
	["Youth", "Players of 21 and under improve %d%% faster still.", 6],
	["Motivation", "You lift everyone's morale in %d of every five weeks.", 1],
	["Fitness", "%d%% fewer injuries, and players get their energy back sooner.", 6],
	["Media", "The good of your interviews counts %d%% more, and the bad that much less.", 10],
]
const YOUNG := 21
const _RECOVERY := 0.01      ## of lost energy, more each week for each level of Fitness

## Name, what it means, and the skill levels to begin with. All add up to the same.
const BACKGROUNDS := {
	"star": ["Former star", "You won it all as a player, and the dressing room hangs on your every word.", [1, 0, 3, 0, 2]],
	"stalwart": ["Club stalwart", "Thirty years with the juveniles. You have taught half the parish to kick a ball.", [2, 3, 1, 0, 0]],
	"selector": ["Career coach", "You were a selector under five managers, and took notes on all of them.", [3, 1, 1, 1, 0]],
	"scientist": ["Sports scientist", "You know what everyone had for breakfast, and what they should have had.", [1, 1, 0, 4, 0]],
	"teacher": ["Schoolteacher", "Teenagers don't frighten you. After a wet Friday with third years, nothing does.", [1, 3, 2, 0, 0]],
	"player": ["Former player", "The dressing room is where you grew up. Now you are the one they go quiet for.", [1, 0, 3, 1, 1]],
	"pundit": ["TV pundit", "You have told managers what to do for years. Now it is your turn.", [1, 0, 1, 0, 4]],
}
## Name, and the tops, trim and bottoms. A null colour is one of the club's own.
const OUTFITS: Array[Array] = [
	["Club tracksuit", null, null, Appearance.BLACK],
	["Bainisteoir bib", Appearance.GOLD, Appearance.BLACK, Appearance.BLACK],
	["Big coat", Appearance.NAVY, Appearance.BLACK, Appearance.NAVY],
	["Shirt and tie", Appearance.WHITE, Appearance.BLACK, Appearance.BLACK],
]
## Where somebody can be from, besides the counties.
const _ABROAD: Array[String] = ["Britain", "North America", "Australia", "Europe"]


static func homes() -> Array[String]:
	var out: Array[String] = []
	for row in CountyWorld.COUNTIES:
		out.append(row[0])
	out.sort()
	return out + _ABROAD


## The key in PlayerFactory.NAMES for names from a place.
static func country_of(home: String) -> String:
	return home if home in _ABROAD else "Ireland"


## Fill in the profile of the manager whose turn it is. What they did before can't be changed later.
## Returns false, having changed nothing, if that can't be done.
static func set_profile(career: Career, form: ManagerForm) -> bool:
	var manager := career.managers[career.seat]
	if form == null or manager.player != null \
			or (manager.profile != null and manager.profile.background != form.background):
		return false
	if manager.profile == null:
		manager.profile = ManagerProfile.new()
		manager.profile.background = form.background
		manager.profile.skills.assign(BACKGROUNDS[form.background][2])
	manager.profile.look = form.look()
	manager.profile.home = form.home
	manager.profile.age = form.age
	manager.profile.outfit = form.outfit
	Managers.rename(career, career.seat, form.manager_name)
	return true


## Spend a point on a skill.
static func learn(career: Career, skill: int) -> bool:
	var profile := career.managers[career.seat].profile
	if profile == null or skill not in range(SKILLS.size()) or profile.points <= 0 \
			or profile.skills[skill] >= MOST:
		return false
	profile.points -= 1
	profile.skills[skill] += 1
	return true


## What a level of a skill does, in words.
static func effect_text(skill: int, level: int) -> String:
	return SKILLS[skill][1] % (SKILLS[skill][2] * level) if level > 0 else "No effect yet."


static func kit(profile: ManagerProfile, club: ClubData) -> KitData:
	return outfit_kit(profile.outfit, club)


## What a manager wears, in the colours of a club, or in blue without one.
static func outfit_kit(outfit: int, club: ClubData = null) -> KitData:
	var row := OUTFITS[outfit]
	var own := Appearance.home_kit_of(club) if club != null else null
	var top: Color = row[1] if row[1] != null else (own.primary if own != null else Appearance.ROYAL)
	var trim: Color = row[2] if row[2] != null else (own.secondary if own != null else Appearance.WHITE)
	return Appearance.make_kit(KitData.Pattern.PLAIN if outfit != 0 else KitData.Pattern.YOKE,
			top, trim, row[3], row[3])


# ── What the skills do ─────────────────────────────────────────────────────────

## The level a club's manager has in a skill.
static func level(career: Career, club: ClubData, skill: Skill) -> int:
	return level_of(Managers.of(career, club), skill)


static func level_of(manager: ManagerData, skill: Skill) -> int:
	return manager.profile.skills[skill] if manager != null and manager.profile != null else 0


## How fast a player of the club improves, compared with usual.
static func training_rate(manager: ManagerData, p: PlayerData) -> float:
	var rate := 1.0 + 0.04 * level_of(manager, Skill.COACHING)
	return rate + 0.06 * level_of(manager, Skill.YOUTH) if p.age <= YOUNG else rate


static func injury_rate(manager: ManagerData) -> float:
	return 1.0 - 0.06 * level_of(manager, Skill.FITNESS)


static func extra_recovery(manager: ManagerData) -> float:
	return _RECOVERY * level_of(manager, Skill.FITNESS)


## What a manager adds to everyone's morale in a week of the season.
static func extra_morale(manager: ManagerData, week: int) -> int:
	return int(week % MOST < level_of(manager, Skill.MOTIVATION))


# ── Results ────────────────────────────────────────────────────────────────────

## Count the week's match in the record of the manager whose turn it is.
static func after_week(career: Career) -> void:
	var club := career.managed_club
	var f := LeagueRules.club_fixture(career, club, career.current_round)
	if f == null or not f.played:
		return
	var outcome := LeagueRules.outcome(f, club)
	var manager := career.managers[career.seat]
	manager.won += int(outcome > 0)
	manager.drawn += int(outcome == 0)
	manager.lost += int(outcome < 0)


## Points for a finished season: one for the experience, one for each of the board's targets met and
## one for winning anything.
static func judge_season(career: Career, honours_won: int) -> void:
	var manager := career.managers[career.seat]
	if manager.profile == null:
		return
	var club := career.managed_club
	var earned := 1 + int(LeagueRules.position_of(career, club) <= club.aim_position) + int(honours_won > 0)
	if club.is_county:
		earned += int(CountyBoard.reached(career, club) >= club.aim_championship)
	manager.profile.points += earned
	manager.profile.age += 1
	Inbox.post(career, Inbox.NEWS, "What %d taught you" % career.season,
			"You are a better manager for the season you have had. You have %s to spend on your skills. Go to Bainisteoir to choose what to work on." \
			% ("a point" if manager.profile.points == 1 else "%d points" % manager.profile.points), People.ASSISTANT)
