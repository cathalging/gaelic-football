extends Resource
class_name ManagerData
## One person in a career, and everything that is theirs rather than the club's. They manage a
## club, or in a Player Career are one of its players. A career has one of these for each person (see Managers).

## What the others call them. "" in a career with one manager.
@export var manager_name: String = ""
## Who they are and what they are good at (see Bainisteoir). null until they have said.
@export var profile: ManagerProfile = null
## In a Player Career, their own player and what is kept about them. null for a manager.
@export var player: PlayerData = null
@export var life: PlayerLifeData = null
## The club they run, or play for. Its line-up, tactics and scouts' notes are on the club itself.
@export var club: ClubData = null
## Their county, while they are in charge of one of its clubs for the autumn (see AutumnClub). `club`
## is that club then. null the rest of the time.
@export var county: ClubData = null
## ClubData.id of the last club they had for an autumn. 0 = none.
@export var autumn_club: int = 0
## Messages to them, newest first.
@export var inbox: Array[InboxMessage] = []
## Their dealings this window.
@export var talks: Array[TransferTalk] = []
## How highly they are thought of (see JobRules). 0 = as highly as the club.
@export var standing: int = 0
## Whether the board may sack them, and that it has. A sacked manager has to pick a new club
## before the next match.
@export var can_be_sacked: bool = true
@export var is_sacked: bool = false
## They have finished with this week. The week is played once everyone has.
@export var is_ready: bool = false
## What they have won, oldest first, e.g. "2027 Ireland Premier Division".
@export var honours: Array[String] = []
## Their matches, at every club.
@export var won: int = 0
@export var drawn: int = 0
@export var lost: int = 0

## Jobs they leave to their assistant, each a Delegation.Task.
@export var left_to_assistant: Array[int] = []

# What they can look back on (see CareerHistory).
@export var seasons: Array[ManagerSeason] = []
## By CareerHistory.Record.
@export var records: Array[MatchMemory] = []
@export var servants: Array[Servant] = []
## Won, drawn and lost against rivals (see Derbies). Empty before the first.
@export var derbies: Array[int] = []
## Where the paper said the team would finish this season (see SeasonPreview). 0 = it hasn't said.
@export var tipped: int = 0

# The press (see Press).
## An interview they have been asked for and haven't finished. null = none.
@export var interview: PressInterview = null
## What the press thinks of them (0–100).
@export var press: int = 50
## They have said they will win the next match.
@export var has_pledged: bool = false
## Headlines about them, and the questions asked lately, newest first.
@export var cuttings: Array[String] = []
@export var asked: Array[String] = []
## What the team was told before this week's match, a place in ManManagement.TEAM_TALKS, and what it did in
## percent. -1 = nothing yet.
@export var team_talk: int = -1
@export var team_talk_did: int = 0
