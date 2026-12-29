extends Resource
class_name InboxMessage
## One message to the manager, and what they can answer. Pure data: Inbox says what the
## answers do.

@export var id: int = 0
## One of the kinds in Inbox.
@export var kind: String = ""
@export var season: int = 0
@export var week: int = 0
## Day of the season it came, or -1 in a message from before days were kept.
@export var day: int = -1
@export var title: String = ""
@export var text: String = ""
@export var is_read: bool = false
## What the manager can answer. Empty for a message that only tells them something.
@export var choices: Array[String] = []
## The answer given, as a place in `choices`. -1 = none yet.
@export var chosen: int = -1
## Weeks left to answer in. After that nothing can be chosen.
@export var weeks_left: int = 0
## Who and what the message is about, for carrying out the answer.
@export var player_id: int = 0
@export var club_id: int = 0
## The clubs offering a job, in the order of `choices`.
@export var club_ids: Array[int] = []
@export var amount: int = 0
## The last season of a contract on offer, and which PlayerEvents event this is.
@export var until: int = 0
@export var event: String = ""

## What each choice stands for, as numbers, for the kinds that need it.
@export var offers: Array[int] = []

@export_group("Who sent it")
## Their name and their job. Empty for messages from before people signed them, and for those nobody in
## particular sent.
@export var sender: String = ""
@export var sender_job: String = ""
## Whose colours they wear: a club's id, or 0 for somebody outside the clubs.
@export var sender_club: int = 0
## The player who wrote it, or 0.
@export var sender_player: int = 0
