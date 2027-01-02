class_name Difficulty
extends RefCounted
## Difficulty — how sharply the AI plays in a match with people in it.
##
## It changes only decisions and reactions: how soon defenders press, how closely they mark,
## how fast they line up a tackle on a person, how soon an AI on the ball sees a tackler
## coming, how long it holds on under pressure, how careless its kicks are, how quickly it breaks a tackle or reads a pass,
## how well players time a catch under a high ball, how often they go for a block, how fast keepers react, and how
## often they go for goal and how near the post they pick their spot.
## Nobody runs faster, kicks straighter or gets luckier rolls.
##
## It is for the other side. With people on one team only, their own team-mates play at Normal
## (MatchConfig.level_of): when they shared it, they won All-Ireland matches for a person and slept through Easy ones.
##
## NORMAL leaves the tuning in TacticsData, TackleRules and Goalkeeping as it is, so tune the
## game there and these levels follow. Simulated matches (MatchRunner) don't use it.

enum Level { EASY, NORMAL, HARD, ALL_IRELAND }

const NAMES: Array[String] = ["Easy", "Normal", "Hard", "All-Ireland"]
const DESCRIPTIONS: Array[String] = [
	"The other side is slow to tackle, warns you early, and gives the ball away.",
	"The game as it is meant to be played.",
	"Defenders press sooner, mark tighter and block more kicks. The other side passes sooner.",
	"No time on the ball, and hardly any warning of a tackle.",
]

var level := Level.NORMAL
## Times the seconds before a defender closes a new carrier down.
var patience := 1.0
## Times how far off defenders stand, from the carrier and from their own man.
var space := 1.0
## Times the seconds an AI holds the ball under pressure, which is the chance to tackle it.
var composure := 1.0
## Times how near an opponent comes before an AI on the ball feels pressure and looks to pass.
## Kicks take time to charge, so seeing the tackler sooner is what gets the ball away.
var awareness := 1.0
## Times the seconds an AI takes to settle on a ball it has just won before it can release it.
var settle := 1.0
## Times the seconds an AI needs to line up a tackle on a person, and to go for it then.
var tackle_time := 1.0
## Times the warning a person gets before that tackle lands.
var tackle_warning := 1.0
## Times the seconds an AI on the ball takes to see a person's tackle coming and dash clear.
var break_time := 1.0
## Times the seconds an AI needs to read a pass before going to cut it out, and those it
## expects of opponents when choosing its own, so a lower number is also a more careful passer.
var pass_reading := 1.0
## Times how near a tackler has to be to make an AI kick a pass that can be cut out, having seen
## that as it was about to kick. Lower is a calmer passer, who is caught with the ball more often:
## at 0.75 All-Ireland teams lost it to two tackles for each interception. Higher throws the ball away: at 3 they
## lost over a third of their kicks.
var haste := 1.0
## Times the seconds before a keeper moves for a shot.
var keeper_reaction := 1.0
## Times how far off an AI's timing is when it goes for a high ball (see HighBall).
var catch_timing := 1.0
## Times how often an AI in front of a kick goes for a block.
var block_rate := 1.0
## Times how far from the post an AI puts it when it goes for goal. Lower is a cooler finisher.
var placing := 1.0

## Times how often an AI clean through goes for goal, rather than taking the point.
var ambition := 1.0


static func of(wanted: Level) -> Difficulty:
	var d := Difficulty.new()
	d.level = wanted
	match wanted:
		Level.EASY:        d._set_all(1.0, 1.0, 1.0, 1.0, 2.0, 2.0, 1.45, 1.6, 4.0, 8.0, 1.6, 1.7, 0.5, 1.2, 0.6)
		Level.HARD:        d._set_all(0.6, 0.9, 0.9, 1.0, 0.9, 0.75, 0.87, 0.85, 0.9, 1.0, 0.8, 0.8, 1.3, 1.0, 1.15)
		Level.ALL_IRELAND: d._set_all(0.0, 0.6, 0.5, 1.3, 0.4, 0.4, 0.65, 0.5, 0.7, 1.0, 0.6, 0.45, 1.7, 0.75, 1.75)
	return d


func _set_all(p_patience: float, p_space: float, p_composure: float, p_awareness: float,
		p_settle: float, p_tackle_time: float, p_tackle_warning: float, p_break_time: float,
		p_pass_reading: float, p_haste: float, p_keeper_reaction: float, p_catch_timing: float, p_block_rate: float,
		p_placing: float, p_ambition: float) -> void:
	patience        = p_patience
	space           = p_space
	composure       = p_composure
	awareness       = p_awareness
	settle          = p_settle
	tackle_time     = p_tackle_time
	tackle_warning  = p_tackle_warning
	break_time      = p_break_time
	pass_reading    = p_pass_reading
	haste           = p_haste
	keeper_reaction = p_keeper_reaction
	catch_timing    = p_catch_timing
	block_rate      = p_block_rate
	placing         = p_placing
	ambition        = p_ambition


## A copy of a team's tactics as they play them at this level. The original belongs to the
## club and may be saved, so it is never changed.
func adjusted(tactics: TacticsData) -> TacticsData:
	var out := tactics.duplicate() as TacticsData
	out.press_patience     *= patience
	out.contain_distance   *= space
	out.mark_goalside_far  = maxf(out.mark_goalside_far * space, out.mark_goalside)
	out.composure          *= composure
	out.press_trigger_distance *= awareness
	return out
