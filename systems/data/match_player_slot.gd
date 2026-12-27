extends Resource
class_name MatchPlayerSlot
## One human player's seat at a match: which input device drives it and which
## team it plays for. Pure data — the match scene turns each slot into a live
## PlayerInput on spawn. Kept as typed fields (not a loose Dictionary) so it
## serialises cleanly and a future network lobby can replicate it as-is.

## Joypad device id this slot reads (ignored when is_keyboard is true). Godot
## numbers connected pads 0,1,2,… — captured when the player joins the lobby.
@export var device_id: int = 0

## True if this slot is the keyboard + mouse player. Only one keyboard slot is
## allowed per machine (there is one mouse). Distinguishes a keyboard slot from
## joypad device 0, which can share the same numeric id.
@export var is_keyboard: bool = false

## 0 = home (attacks +x).  1 = away (attacks −x).
@export var team: int = 0

## Which computer they are at, in a match between several (see MatchLine). 0 = the one that runs it.
@export var peer: int = 0

## Their name, where it is known.
@export var person: String = ""

## The only person at their computer, who can use any device.
@export var any_device: bool = false

## In a Player Career, PlayerData.id of the one player this seat controls, and nobody else. They
## may be on the bench or not in the squad at all. 0 = whoever on the team is on the ball.
@export var player_id: int = 0
## What they are to do in the match: a MatchTargets.Kind, and how much of it.
@export var target: int = -1
@export var target_amount: int = 0
