class_name FogVisibility
extends RefCounted

const KNIGHT_STEPS := [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2)]
const KING_STEPS := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
const ORTHOGONAL := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONAL := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


func visible_squares(state: Dictionary, color: String) -> Dictionary:
	var visible := {}
	for origin in range(64):
		var piece: String = state.board[origin]
		if piece.is_empty() or piece[0] != color:
			continue
		visible[origin] = true
		var file := origin % 8
		var rank := origin / 8
		match piece[1]:
			"P":
				var direction := 1 if color == "w" else -1
				var forward_rank := rank + direction
				if _inside(file, forward_rank):
					var forward := forward_rank * 8 + file
					visible[forward] = true
					var home_rank := 1 if color == "w" else 6
					var second_rank := rank + direction * 2
					if rank == home_rank and state.board[forward].is_empty() and _inside(file, second_rank):
						visible[second_rank * 8 + file] = true
				for dx in [-1, 1]:
					if _inside(file + dx, forward_rank):
						visible[forward_rank * 8 + file + dx] = true
			"N":
				_add_steps(visible, file, rank, KNIGHT_STEPS)
			"B":
				_add_rays(state, visible, file, rank, DIAGONAL)
			"R":
				_add_rays(state, visible, file, rank, ORTHOGONAL)
			"Q":
				_add_rays(state, visible, file, rank, ORTHOGONAL + DIAGONAL)
			"K":
				_add_steps(visible, file, rank, KING_STEPS)
	return visible


func _add_steps(visible: Dictionary, file: int, rank: int, steps: Array) -> void:
	for step in steps:
		var target_file: int = file + step.x
		var target_rank: int = rank + step.y
		if _inside(target_file, target_rank):
			visible[target_rank * 8 + target_file] = true


func _add_rays(state: Dictionary, visible: Dictionary, origin_file: int, origin_rank: int, directions: Array) -> void:
	for direction in directions:
		var file: int = origin_file + direction.x
		var rank: int = origin_rank + direction.y
		while _inside(file, rank):
			var target := rank * 8 + file
			visible[target] = true
			if not state.board[target].is_empty():
				break
			file += direction.x
			rank += direction.y


func _inside(file: int, rank: int) -> bool:
	return file >= 0 and file < 8 and rank >= 0 and rank < 8
