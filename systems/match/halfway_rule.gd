class_name HalfwayRule
extends RefCounted
## HalfwayRule — a team must keep three outfield players in each half. Pure, and shared by the played
## match and MatchRunner.
##
## Nobody is ever penalised for it. The computer's players keep the rule for their team: the last three
## in a half stay there, and when a person, the carrier or a chaser leaves them short, whoever is
## nearest goes over to make up the number.

const LEAST  := 3
const MARGIN := 15.0   # px past halfway that a player who has to be there keeps


## Who has to be where, for a team in jersey order with the keeper first. `progress` is how far up the
## pitch each is, from the middle; `is_busy` is 1 for those who go where they like. Returns 1 for the
## other side's half, -1 for their own and 0 for anywhere.
static func orders(progress: PackedFloat32Array, is_busy: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(progress.size())
	for half: int in [1, -1]:
		var there := 0
		for i in range(1, progress.size()):
			there += int(progress[i] * half > 0.0)
		if there > LEAST:
			continue
		for i in range(1, progress.size()):
			if progress[i] * half > 0.0 and is_busy[i] == 0:
				out[i] = half
		for _missing in LEAST - there:
			var nearest := -1
			for i in range(1, progress.size()):
				if progress[i] * half <= 0.0 and is_busy[i] == 0 and out[i] == 0 \
						and (nearest == -1 or progress[i] * half > progress[nearest] * half):
					nearest = i
			if nearest != -1:
				out[nearest] = half
	return out


## `target` as somebody with `order` may go to it. `way` is the sign of x their team attacks.
static func keep(target: Vector2, order: int, way: float) -> Vector2:
	if order != 0 and target.x * way * order < MARGIN:
		target.x = way * order * MARGIN
	return target
