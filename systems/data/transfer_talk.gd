extends Resource
class_name TransferTalk
## How far the manager has got in signing one player, or in giving one of their own a new
## contract. Kept until the transfer window closes.

@export var player_id: int = 0
## Fee the other club has agreed to. -1 = none yet.
@export var fee: int = -1
## Bids and contract offers turned down so far.
@export var refusals: int = 0
## They have had enough, and won't talk again until the next window.
@export var is_over: bool = false
## It ended with the player joining.
@export var is_signing: bool = false
## What was said last.
@export var answer: String = ""
