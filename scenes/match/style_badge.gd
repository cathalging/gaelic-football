class_name StyleBadge
extends RefCounted
## StyleBadge — the small picture that says what a player is known for (see PlayerStyle), for over their
## head in a match and beside words about them.

## Pixels on the pitch for each pixel of a picture.
const PIXEL := 1.6
const SIZE := 7
const C_PLATE := Color(0.05, 0.08, 0.15, 0.85)

const COLORS: Array[Color] = [
	Color.TRANSPARENT, Color(0.45, 0.90, 1.00), Color(1.00, 0.55, 0.20), Color(1.00, 0.88, 0.25),
	Color(0.55, 0.95, 0.50), Color(0.55, 0.70, 1.00), Color(1.00, 0.60, 0.80), Color(1.00, 1.00, 1.00),
]
## Two arrowheads, a dumbbell, a target, a pass, a shield, a bolt and an arrow up.
const PICTURES: Array[Array] = [
	[],
	["#..#...", ".#..#..", "..#..#.", "...#..#", "..#..#.", ".#..#..", "#..#..."],
	[".......", ".#...#.", "##...##", "#######", "##...##", ".#...#.", "......."],
	["..###..", ".#...#.", "#..#..#", "#.###.#", "#..#..#", ".#...#.", "..###.."],
	["...####", ".....##", "....#.#", "...#..#", "##.#...", "###....", "##....."],
	["#######", "#######", "#######", "#######", ".#####.", "..###..", "...#..."],
	["...##..", "..##...", ".##....", ".#####.", "...##..", "..##...", ".##...."],
	["...#...", "..###..", ".#####.", "#######", "..###..", "..###..", "..###.."],
]


## Draw a badge on `item` with its middle at `centre`.
static func draw(item: CanvasItem, kind: PlayerStyle.Kind, centre: Vector2, pixel := PIXEL) -> void:
	if kind == PlayerStyle.Kind.NONE:
		return
	var corner := centre - Vector2.ONE * SIZE * pixel * 0.5
	item.draw_rect(Rect2(corner, Vector2.ONE * SIZE * pixel).grow(pixel * 1.5), C_PLATE)
	for y in SIZE:
		var row: String = PICTURES[kind][y]
		var x := 0
		while x < SIZE:   # a run at a time
			var to := x
			while to < SIZE and row[to] == "#":
				to += 1
			if to > x:
				item.draw_rect(Rect2(corner + Vector2(x, y) * pixel, Vector2(to - x, 1.0) * pixel), COLORS[kind])
			x = to + 1
