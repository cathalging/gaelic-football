extends Node2D
## Goals — both goals, cut into parts that are depth-sorted with the players and the ball, so
## each part hides what is behind it and is hidden by what is in front. See GoalArt.
##
## Depth in the broadcast view is the flat y alone: the camera looks across the pitch from
## the near touchline. So every part is a node at its own y, and the match's y-sort does the
## rest. Keep them, the players, the referee and the ball at the same z_index.


func _ready() -> void:
	y_sort_enabled = true
	for end_x: float in [-PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_LENGTH]:
		for side: float in [-1.0, 1.0]:
			_add_part(side * GoalArt.POST_DEPTH, GoalArt.upright_area(end_x, side),
					GoalArt.paint_upright.bind(end_x, side))
		for i in GoalArt.SLICES:
			_add_part(GoalArt.slice_depth(i), GoalArt.slice_area(end_x, i),
					GoalArt.paint_slice.bind(end_x, i))


func _add_part(depth: float, area: Rect2, paint: Callable) -> void:
	var part := Node2D.new()
	part.position.y = depth
	var art := PixelLayer.new(area, paint)
	art.position.y = -depth   # it paints in canvas coordinates
	part.add_child(art)
	add_child(part)
