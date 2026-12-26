extends Node2D
## Goal fronts — the camera-side upright of each goal, shown ABOVE the ball and players so
## a shot threaded inside the near post is hidden by it and reads as going in. The rest of
## the goal is behind play, in pitch.gd. See GoalArt. Sits at z_index 6 (above the ball at
## 5) — see MatchScene.tscn.


func _ready() -> void:
	for end_x: float in [-PitchGeometry.HALF_LENGTH, PitchGeometry.HALF_LENGTH]:
		add_child(PixelLayer.new(GoalArt.area(end_x), GoalArt.paint_front.bind(end_x)))
