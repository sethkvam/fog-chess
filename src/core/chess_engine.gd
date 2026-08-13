class_name ChessEngine
extends RefCounted

const WHITE := "w"
const BLACK := "b"
const PROMOTIONS := ["Q", "R", "B", "N"]
const KNIGHT_STEPS := [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2)]
const KING_STEPS := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
const ORTHOGONAL := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONAL := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


func new_game() -> Dictionary:
	var board: Array[String] = []
	board.resize(64)
	board.fill("")
	var back := ["R", "N", "B", "Q", "K", "B", "N", "R"]
	for file in range(8):
		board[file] = "w" + back[file]
		board[8 + file] = "wP"
		board[48 + file] = "bP"
		board[56 + file] = "b" + back[file]
	var state := _empty_state(board)
	state.position_history.append(position_key(state))
	return state


func from_fen(fen: String) -> Dictionary:
	var fields := fen.strip_edges().split(" ")
	if fields.size() < 4:
		return {}
	var board: Array[String] = []
	board.resize(64)
	board.fill("")
	var ranks := fields[0].split("/")
	if ranks.size() != 8:
		return {}
	for fen_rank in range(8):
		var file := 0
		for character in ranks[fen_rank]:
			if character.is_valid_int():
				file += int(character)
			else:
				if file >= 8:
					return {}
				var color := "w" if character == character.to_upper() else "b"
				board[(7 - fen_rank) * 8 + file] = color + character.to_upper()
				file += 1
		if file != 8:
			return {}
	var state := _empty_state(board)
	state.turn = fields[1]
	state.castling = {
		"wK": fields[2].contains("K"), "wQ": fields[2].contains("Q"),
		"bK": fields[2].contains("k"), "bQ": fields[2].contains("q")
	}
	state.en_passant = -1 if fields[3] == "-" else square(fields[3])
	state.halfmove = int(fields[4]) if fields.size() > 4 else 0
	state.fullmove = int(fields[5]) if fields.size() > 5 else 1
	state.position_history.append(position_key(state))
	return state


func to_fen(state: Dictionary) -> String:
	var ranks: Array[String] = []
	for rank in range(7, -1, -1):
		var encoded := ""
		var empty := 0
		for file in range(8):
			var piece: String = state.board[rank * 8 + file]
			if piece.is_empty():
				empty += 1
				continue
			if empty > 0:
				encoded += str(empty)
				empty = 0
			var letter := piece[1]
			encoded += letter if piece[0] == "w" else letter.to_lower()
		if empty > 0:
			encoded += str(empty)
		ranks.append(encoded)
	var rights := ""
	rights += "K" if state.castling.wK else ""
	rights += "Q" if state.castling.wQ else ""
	rights += "k" if state.castling.bK else ""
	rights += "q" if state.castling.bQ else ""
	if rights.is_empty():
		rights = "-"
	var ep := "-" if state.en_passant < 0 else square_name(state.en_passant)
	return "%s %s %s %s %d %d" % ["/".join(ranks), state.turn, rights, ep, state.halfmove, state.fullmove]


func square(algebraic: String) -> int:
	if algebraic.length() != 2:
		return -1
	var file := algebraic.to_lower().unicode_at(0) - "a".unicode_at(0)
	var rank := int(algebraic.substr(1, 1)) - 1
	return rank * 8 + file if _inside(file, rank) else -1


func square_name(index: int) -> String:
	if index < 0 or index >= 64:
		return "-"
	return String.chr("a".unicode_at(0) + index % 8) + str(index / 8 + 1)


func opposite(color: String) -> String:
	return BLACK if color == WHITE else WHITE


func legal_moves(state: Dictionary, from_square: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if state.is_empty() or not state.has("board"):
		return result
	var color: String = state.turn
	for origin in range(64):
		if from_square >= 0 and origin != from_square:
			continue
		var piece: String = state.board[origin]
		if piece.is_empty() or piece[0] != color:
			continue
		for move in pseudo_moves(state, origin):
			var next := _apply_unchecked(state, move)
			if not is_in_check(next, color):
				result.append(move)
	return result


func pseudo_moves(state: Dictionary, from_square: int) -> Array[Dictionary]:
	var moves: Array[Dictionary] = []
	if from_square < 0 or from_square >= 64:
		return moves
	var piece: String = state.board[from_square]
	if piece.is_empty():
		return moves
	var color := piece[0]
	var kind := piece[1]
	var file := from_square % 8
	var rank := from_square / 8
	match kind:
		"P":
			var direction := 1 if color == WHITE else -1
			var home_rank := 1 if color == WHITE else 6
			var promotion_rank := 7 if color == WHITE else 0
			var one_rank := rank + direction
			if _inside(file, one_rank):
				var one := one_rank * 8 + file
				if state.board[one].is_empty():
					_append_pawn_move(moves, from_square, one, promotion_rank)
					var two_rank := rank + direction * 2
					var two := two_rank * 8 + file
					if rank == home_rank and state.board[two].is_empty():
						moves.append(_move(from_square, two, {"double_pawn": true}))
			for dx in [-1, 1]:
				var target_file: int = file + dx
				var target_rank: int = rank + direction
				if not _inside(target_file, target_rank):
					continue
				var target: int = target_rank * 8 + target_file
				var target_piece: String = state.board[target]
				if (not target_piece.is_empty() and target_piece[0] != color) or target == state.en_passant:
					var extra := {"en_passant": target == state.en_passant and target_piece.is_empty()}
					_append_pawn_move(moves, from_square, target, promotion_rank, extra)
		"N":
			_add_steps(state, moves, from_square, KNIGHT_STEPS, color)
		"B":
			_add_rays(state, moves, from_square, DIAGONAL, color)
		"R":
			_add_rays(state, moves, from_square, ORTHOGONAL, color)
		"Q":
			_add_rays(state, moves, from_square, ORTHOGONAL + DIAGONAL, color)
		"K":
			_add_steps(state, moves, from_square, KING_STEPS, color)
			_add_castling(state, moves, color, from_square)
	return moves


func apply_move(state: Dictionary, requested: Dictionary) -> Dictionary:
	var from_square := int(requested.get("from", -1))
	var to_square := int(requested.get("to", -1))
	var promotion := str(requested.get("promotion", "Q")).to_upper()
	var selected: Dictionary = {}
	for legal in legal_moves(state, from_square):
		if legal.to != to_square:
			continue
		var legal_promotion := str(legal.get("promotion", ""))
		if legal_promotion.is_empty() or legal_promotion == promotion:
			selected = legal
			break
	if selected.is_empty():
		return {"ok": false, "error": "Move rejected"}

	var before := state
	var next := _apply_unchecked(state, selected)
	var event := {
		"color": before.turn,
		"piece": before.board[selected.from],
		"from": selected.from,
		"to": selected.to,
		"captured": _captured_piece(before, selected),
		"promotion": selected.get("promotion", ""),
		"castle": selected.get("castle", ""),
		"en_passant": selected.get("en_passant", false)
	}
	next.move_history.append(event)
	next.position_history.append(position_key(next))
	next.result = outcome(next)
	return {"ok": true, "state": next, "event": event, "outcome": next.result}


func is_in_check(state: Dictionary, color: String) -> bool:
	var king_square := -1
	for index in range(64):
		if state.board[index] == color + "K":
			king_square = index
			break
	if king_square < 0:
		# Variant layers may deliberately move a king to another board. Missing
		# kings remain illegal unless the authoritative layer explicitly marks
		# that color as sheltered off this board.
		return not bool(state.get("sheltered_kings", {}).get(color, false))
	return is_square_attacked(state, king_square, opposite(color))


func is_square_attacked(state: Dictionary, target: int, by_color: String) -> bool:
	var target_file := target % 8
	var target_rank := target / 8
	var pawn_rank := target_rank - (1 if by_color == WHITE else -1)
	for dx in [-1, 1]:
		var pawn_file: int = target_file - dx
		if _inside(pawn_file, pawn_rank) and state.board[pawn_rank * 8 + pawn_file] == by_color + "P":
			return true
	for step in KNIGHT_STEPS:
		var file: int = target_file - step.x
		var rank: int = target_rank - step.y
		if _inside(file, rank) and state.board[rank * 8 + file] == by_color + "N":
			return true
	for step in KING_STEPS:
		var file: int = target_file + step.x
		var rank: int = target_rank + step.y
		if _inside(file, rank) and state.board[rank * 8 + file] == by_color + "K":
			return true
	if _ray_attacked(state, target_file, target_rank, by_color, ORTHOGONAL, ["R", "Q"]):
		return true
	return _ray_attacked(state, target_file, target_rank, by_color, DIAGONAL, ["B", "Q"])


func outcome(state: Dictionary) -> Dictionary:
	var moves := legal_moves(state)
	if moves.is_empty():
		if is_in_check(state, state.turn):
			return {"type": "checkmate", "winner": opposite(state.turn), "reason": "checkmate"}
		return {"type": "draw", "winner": "", "reason": "stalemate"}
	if state.halfmove >= 100:
		return {"type": "draw", "winner": "", "reason": "fifty_move"}
	var current_key := position_key(state)
	var repetitions := 0
	for key in state.position_history:
		if key == current_key:
			repetitions += 1
	if repetitions >= 3:
		return {"type": "draw", "winner": "", "reason": "threefold_repetition"}
	if has_insufficient_material(state):
		return {"type": "draw", "winner": "", "reason": "insufficient_material"}
	return {"type": "active", "winner": "", "reason": ""}


func has_insufficient_material(state: Dictionary) -> bool:
	var minors: Array[Dictionary] = []
	for index in range(64):
		var piece: String = state.board[index]
		if piece.is_empty() or piece[1] == "K":
			continue
		if piece[1] in ["P", "R", "Q"]:
			return false
		minors.append({"piece": piece, "square_color": (index % 8 + index / 8) % 2})
	if minors.size() <= 1:
		return true
	var all_bishops := true
	var bishop_color: int = minors[0].square_color
	for minor in minors:
		if minor.piece[1] != "B" or minor.square_color != bishop_color:
			all_bishops = false
			break
	return all_bishops


func has_mating_material(state: Dictionary, color: String) -> bool:
	var minors: Array[Dictionary] = []
	for index in range(64):
		var piece: String = state.board[index]
		if piece.is_empty() or piece[0] != color or piece[1] == "K":
			continue
		if piece[1] in ["P", "R", "Q"]:
			return true
		minors.append({"piece": piece, "square_color": (index % 8 + index / 8) % 2})
	# The practical timeout rule treats king, one minor, and bishops confined to
	# one square color as unable to mate; any other material can mate.
	if minors.size() <= 1:
		return false
	var bishop_color: int = minors[0].square_color
	for minor in minors:
		if minor.piece[1] != "B" or minor.square_color != bishop_color:
			return true
	return false


func position_key(state: Dictionary) -> String:
	var fields := to_fen(state).split(" ")
	# Orthodox repetition identity includes an en-passant target only when the
	# side to move has a fully legal capture; a pinned pawn does not qualify.
	if state.en_passant >= 0 and not _has_legal_en_passant_capture(state):
		fields[3] = "-"
	var key := " ".join(fields.slice(0, 4))
	var variant_key := str(state.get("variant_key", ""))
	return key if variant_key.is_empty() else key + "|" + variant_key


func _has_legal_en_passant_capture(state: Dictionary) -> bool:
	var target := int(state.en_passant)
	if target < 0 or target >= 64 or not state.board[target].is_empty():
		return false
	var color: String = state.turn
	var direction := 1 if color == WHITE else -1
	var captured_square := target - direction * 8
	if captured_square < 0 or captured_square >= 64 or state.board[captured_square] != opposite(color) + "P":
		return false
	var origin_rank := target / 8 - direction
	for file_offset in [-1, 1]:
		var origin_file: int = target % 8 + file_offset
		if not _inside(origin_file, origin_rank):
			continue
		var origin := origin_rank * 8 + origin_file
		if state.board[origin] != color + "P":
			continue
		for move in legal_moves(state, origin):
			if move.to == target and move.get("en_passant", false):
				return true
	return false


func _empty_state(board: Array[String]) -> Dictionary:
	return {
		"board": board,
		"turn": WHITE,
		"castling": {"wK": true, "wQ": true, "bK": true, "bQ": true},
		"en_passant": -1,
		"halfmove": 0,
		"fullmove": 1,
		"position_history": [],
		"move_history": [],
		"sheltered_kings": {"w": false, "b": false},
		"variant_key": "",
		"result": {"type": "active", "winner": "", "reason": ""}
	}


func _move(from_square: int, to_square: int, extra: Dictionary = {}) -> Dictionary:
	var result := {"from": from_square, "to": to_square}
	result.merge(extra, true)
	return result


func _append_pawn_move(moves: Array[Dictionary], from_square: int, to_square: int, promotion_rank: int, extra: Dictionary = {}) -> void:
	if to_square / 8 == promotion_rank:
		for promotion in PROMOTIONS:
			var options := extra.duplicate(true)
			options.promotion = promotion
			moves.append(_move(from_square, to_square, options))
	else:
		moves.append(_move(from_square, to_square, extra))


func _add_steps(state: Dictionary, moves: Array[Dictionary], from_square: int, steps: Array, color: String) -> void:
	var file := from_square % 8
	var rank := from_square / 8
	for step in steps:
		var target_file: int = file + step.x
		var target_rank: int = rank + step.y
		if not _inside(target_file, target_rank):
			continue
		var target := target_rank * 8 + target_file
		var occupant: String = state.board[target]
		if occupant.is_empty() or occupant[0] != color:
			moves.append(_move(from_square, target))


func _add_rays(state: Dictionary, moves: Array[Dictionary], from_square: int, directions: Array, color: String) -> void:
	var origin_file := from_square % 8
	var origin_rank := from_square / 8
	for direction in directions:
		var file: int = origin_file + direction.x
		var rank: int = origin_rank + direction.y
		while _inside(file, rank):
			var target := rank * 8 + file
			var occupant: String = state.board[target]
			if occupant.is_empty():
				moves.append(_move(from_square, target))
			else:
				if occupant[0] != color:
					moves.append(_move(from_square, target))
				break
			file += direction.x
			rank += direction.y


func _add_castling(state: Dictionary, moves: Array[Dictionary], color: String, from_square: int) -> void:
	var home := 4 if color == WHITE else 60
	if from_square != home or is_in_check(state, color):
		return
	var enemy := opposite(color)
	var king_right := color + "K"
	var queen_right := color + "Q"
	if state.castling[king_right] and state.board[home + 1].is_empty() and state.board[home + 2].is_empty() and state.board[home + 3] == color + "R":
		if not is_square_attacked(state, home + 1, enemy) and not is_square_attacked(state, home + 2, enemy):
			moves.append(_move(home, home + 2, {"castle": "king"}))
	if state.castling[queen_right] and state.board[home - 1].is_empty() and state.board[home - 2].is_empty() and state.board[home - 3].is_empty() and state.board[home - 4] == color + "R":
		if not is_square_attacked(state, home - 1, enemy) and not is_square_attacked(state, home - 2, enemy):
			moves.append(_move(home, home - 2, {"castle": "queen"}))


func _apply_unchecked(state: Dictionary, move: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var from_square: int = move.from
	var to_square: int = move.to
	var piece: String = next.board[from_square]
	var captured := _captured_piece(state, move)
	next.board[from_square] = ""
	if move.get("en_passant", false):
		var captured_square := to_square - (8 if piece[0] == WHITE else -8)
		next.board[captured_square] = ""
	next.board[to_square] = piece[0] + str(move.promotion) if move.has("promotion") else piece
	if move.get("castle", "") == "king":
		next.board[from_square + 1] = next.board[from_square + 3]
		next.board[from_square + 3] = ""
	elif move.get("castle", "") == "queen":
		next.board[from_square - 1] = next.board[from_square - 4]
		next.board[from_square - 4] = ""

	if piece[1] == "K":
		next.castling[piece[0] + "K"] = false
		next.castling[piece[0] + "Q"] = false
	if piece[1] == "R":
		_disable_rook_right(next.castling, from_square)
	if not captured.is_empty():
		_disable_rook_right(next.castling, to_square)

	next.en_passant = -1
	if piece[1] == "P" and abs(to_square - from_square) == 16:
		next.en_passant = (to_square + from_square) / 2
	next.halfmove = 0 if piece[1] == "P" or not captured.is_empty() else int(state.halfmove) + 1
	if state.turn == BLACK:
		next.fullmove = int(state.fullmove) + 1
	next.turn = opposite(state.turn)
	return next


func _captured_piece(state: Dictionary, move: Dictionary) -> String:
	if move.get("en_passant", false):
		var moving: String = state.board[move.from]
		var captured_square: int = move.to - (8 if moving[0] == WHITE else -8)
		return state.board[captured_square]
	return state.board[move.to]


func _disable_rook_right(rights: Dictionary, rook_square: int) -> void:
	match rook_square:
		0: rights.wQ = false
		7: rights.wK = false
		56: rights.bQ = false
		63: rights.bK = false


func _ray_attacked(state: Dictionary, target_file: int, target_rank: int, color: String, directions: Array, kinds: Array) -> bool:
	for direction in directions:
		var file: int = target_file + direction.x
		var rank: int = target_rank + direction.y
		while _inside(file, rank):
			var piece: String = state.board[rank * 8 + file]
			if not piece.is_empty():
				if piece[0] == color and piece[1] in kinds:
					return true
				break
			file += direction.x
			rank += direction.y
	return false


func _inside(file: int, rank: int) -> bool:
	return file >= 0 and file < 8 and rank >= 0 and rank < 8
