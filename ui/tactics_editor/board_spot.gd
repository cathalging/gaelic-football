class_name BoardSpot
extends RefCounted
## BoardSpot — one thing on a PitchBoard that can be picked up: a player, or the end of a run.

var place := Vector2.ZERO        # in match pitch px, attacking to the right
var caption := ""
var figure: PlayerFigure = null  # null for the end of a run
var from := -1                   # the spot an arrow comes from, or -1
var is_fixed := false


static func player(at: Vector2, name: String, look: LookData, kit: KitData) -> BoardSpot:
	var spot := BoardSpot.new()
	spot.place = at
	spot.caption = name
	spot.figure = PlayerFigure.new(look, kit)
	return spot


static func run_end(at: Vector2, runner: int) -> BoardSpot:
	var spot := BoardSpot.new()
	spot.place = at
	spot.from = runner
	return spot
