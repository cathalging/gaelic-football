class_name MenuBackdrop
extends Control
## MenuBackdrop — the stadium behind every menu, with a few players warming up. Add
## menu_backdrop.tscn as the first child of a full-screen menu.
##
## It shows the match's own Pitch and Crowd, so the menus always match the game. The view
## drifts slowly, and carries on from where it was when the next menu opens.

## How dark the scene behind the controls is. Raise it for screens full of text.
@export_range(0.0, 1.0, 0.05) var dim := 0.45

const ZOOM   := 3.0                     # canvas px per match canvas px
const CENTRE := Vector2(690.0, -215.0)  # flat pitch point in the middle of the view
const DRIFT  := Vector2(130.0, 14.0)    # how far the view wanders either side of it
const DRIFT_TIME := 70.0                # seconds for one drift there and back

@onready var _world: Node2D = %World
@onready var _shade: ColorRect = %Shade


func _ready() -> void:
	_shade.color.a = dim
	# The same two sides that WarmUp shows.
	$World/Crowd.dress(Appearance.exhibition_club(0).home_kit, Appearance.exhibition_club(1).home_kit)
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	# From the running time, not a counter, so that changing screen doesn't jump the view.
	var turn := Time.get_ticks_msec() / 1000.0 / DRIFT_TIME * TAU
	var view := PitchProjection.ground(CENTRE) + DRIFT * Vector2(sin(turn), sin(turn * 2.0))
	_world.scale = Vector2.ONE * ZOOM
	_world.position = size * 0.5 - view * ZOOM
