class_name MedalIcon
extends Control
## MedalIcon — a medal in pixel art, or the empty place for one. It takes the size it is given in whole pixels of the
## picture, so it stays crisp.

## r ribbon, w its stripe, o outline, m metal, l light, s shade.
const _ART: Array[String] = [
	".orrwwwrro.",
	".orrwwwrro.",
	".orrwwwrro.",
	"..orrwrro..",
	"...ooooo...",
	"..olllmmo..",
	".olmmmmmso.",
	"olmmslmmmso",
	"olmsmmlmmso",
	"ommslllmmso",
	"ommmssmmmso",
	".ommmmmsso.",
	"..ommssso..",
	"...ooooo...",
]
const _COLUMNS := 11
const _METALS: Array[Array] = [
	[],
	[Color8(196, 120, 66), Color8(238, 176, 120), Color8(142, 78, 44)],
	[Color8(190, 200, 216), Color8(248, 250, 255), Color8(128, 140, 166)],
	[Color8(250, 200, 50), Color8(255, 244, 170), Color8(196, 134, 24)],
]
const _EMPTY := Color(1, 1, 1, 0.14)

@export var medal: Finish.Medal = Finish.Medal.NONE:
	set(value):
		medal = value
		queue_redraw()


static func make(kind: Finish.Medal, height: float) -> MedalIcon:
	var icon := MedalIcon.new()
	icon.medal = kind
	icon.custom_minimum_size = Vector2(ceilf(height * _COLUMNS / _ART.size()), height)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _draw() -> void:
	var pixel := maxf(1.0, floorf(minf(size.x / _COLUMNS, size.y / _ART.size())))
	var from := ((size - Vector2(_COLUMNS, _ART.size()) * pixel) * 0.5).floor()
	for y in _ART.size():
		for x in _COLUMNS:
			var colour := _colour(_ART[y][x])
			if colour.a > 0.0:
				draw_rect(Rect2(from + Vector2(x, y) * pixel, Vector2.ONE * pixel), colour)


func _colour(dot: String) -> Color:
	if dot == ".":
		return Color.TRANSPARENT
	if medal == Finish.Medal.NONE:
		return _EMPTY
	match dot:
		"r": return Color8(52, 92, 190)
		"w": return Color8(236, 240, 250)
		"m": return _METALS[medal][0]
		"l": return _METALS[medal][1]
		"s": return _METALS[medal][2]
	return MatchSprites.OUTLINE
