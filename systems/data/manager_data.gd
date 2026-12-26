extends Resource
class_name ManagerData
## One person managing a club in a career, and everything that is theirs rather than the
## club's. A career has one of these for each person (see Managers).

## What the others call them. "" in a career with one manager.
@export var manager_name: String = ""
## The club they run. Its line-up, tactics and scouts' notes are on the club itself.
@export var club: ClubData = null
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
