class_name DungeonRules
extends RefCounted

const WHITE := "w"
const BLACK := "b"
const PIECE_KINDS := ["P", "N", "B", "R", "Q", "K"]
const ChessEngineScript = preload("res://src/core/chess_engine.gd")
const FogVisibilityScript = preload("res://src/core/fog_visibility.gd")

var _engine = ChessEngineScript.new()
var _fog = FogVisibilityScript.new()


func new_state() -> Dictionary:
	var board: Array[String] = []
	board.resize(64)
	board.fill("")
	return {
		"open": false,
		"board": board,
		"en_passant": -1,
		"move_history": [],
	}


func descend(dungeon: Dictionary, surface_board: Dictionary, color: String, square: int) -> Dictionary:
	if not _valid_action_inputs(dungeon, surface_board, color):
		return _rejected()
	if square < 0 or square >= 64:
		return _rejected()
	if not str(dungeon.board[square]).is_empty():
		return _rejected()
	var piece: String = surface_board.board[square]
	if not _valid_piece(piece) or piece[0] != color:
		return _rejected()

	var counts := _piece_counts(dungeon.board)
	var other := _opposite(color)
	if not _counts_are_balanced(counts) or int(counts[color]) > int(counts[other]):
		return _rejected()
	var consumes_turn := int(counts[color]) == int(counts[other])

	var next_state: Dictionary = dungeon.duplicate(true)
	next_state.open = true
	next_state.board[square] = piece
	next_state.en_passant = -1 if consumes_turn else int(dungeon.en_passant)
	if is_in_check(next_state, color):
		return _rejected()
	var event := {
		"type": "descend",
		"action": "descend",
		"floor": "dungeon",
		"color": color,
		"piece": piece,
		"from": square,
		"to": square,
	}
	next_state.move_history.append(event.duplicate(true))

	var next_board: Dictionary = surface_board.duplicate(true)
	next_board.board[square] = ""
	next_board.en_passant = -1 if consumes_turn else int(surface_board.en_passant)
	if piece[1] == "K":
		next_board.castling[color + "K"] = false
		next_board.castling[color + "Q"] = false
		var sheltered := _surface_shelter(next_board)
		sheltered[color] = true
		next_board.sheltered_kings = sheltered
	elif piece[1] == "R":
		_disable_rook_right(next_board.castling, square)

	return {
		"ok": true,
		"state": next_state,
		"board": next_board,
		"event": event,
		"consumes_turn": consumes_turn,
	}


func move_piece(dungeon: Dictionary, color: String, requested: Variant, to_square: int = -1) -> Dictionary:
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return _rejected()
	var request: Dictionary
	if requested is Dictionary:
		request = requested.duplicate(true)
	elif requested is int:
		request = {"from": int(requested), "to": to_square}
	else:
		return _rejected()
	var from_square := int(request.get("from", -1))
	if from_square < 0 or from_square >= 64:
		return _rejected()
	var piece: String = dungeon.board[from_square]
	if piece.is_empty() or piece[0] != color:
		return _rejected()

	var transient := _transient_state(dungeon, color)
	var applied: Dictionary = _engine.apply_move(transient, request)
	if (
		not bool(applied.get("ok", false))
		or str(applied.get("event", {}).get("captured", "")).ends_with("K")
		or not _board_counts_are_balanced(applied.state.board)
	):
		return _rejected()

	var event: Dictionary = applied.event.duplicate(true)
	event.type = "dungeon_move"
	event.action = "dungeon_move"
	event.floor = "dungeon"
	var next_state: Dictionary = dungeon.duplicate(true)
	next_state.board = applied.state.board.duplicate(true)
	next_state.en_passant = int(applied.state.en_passant)
	next_state.move_history.append(event.duplicate(true))
	return {
		"ok": true,
		"state": next_state,
		"event": event,
		"consumes_turn": true,
	}


func ascend(dungeon: Dictionary, surface_board: Dictionary, color: String, to_square: int) -> Dictionary:
	if not _valid_action_inputs(dungeon, surface_board, color):
		return _rejected()
	if not _eligible_ascent_square(dungeon, color, to_square):
		return _rejected()

	var counts := _piece_counts(dungeon.board)
	counts[color] = int(counts[color]) - 1
	if not _counts_are_balanced(counts):
		return _rejected()
	var piece: String = dungeon.board[to_square]
	var surface_piece: String = surface_board.board[to_square]
	if not surface_piece.is_empty() and surface_piece[0] == color:
		return _rejected()
	var next_state: Dictionary = dungeon.duplicate(true)
	next_state.board[to_square] = ""
	next_state.en_passant = -1
	if is_in_check(next_state, color):
		return _rejected()
	if not surface_piece.is_empty():
		return {
			"ok": false,
			"error": "Dungeon action rejected",
			"code": "deathmatch_required",
			"contenders": {"dungeon": piece, "surface": surface_piece, "square": to_square},
			"consumes_turn": false,
		}

	var event := {
		"type": "ascend",
		"action": "ascend",
		"floor": "surface",
		"color": color,
		"piece": piece,
		"from": to_square,
		"to": to_square,
	}
	var next_board: Dictionary = surface_board.duplicate(true)
	next_board.board[to_square] = piece
	next_board.en_passant = -1
	if piece[1] == "K":
		var sheltered := _surface_shelter(next_board)
		sheltered[color] = false
		next_board.sheltered_kings = sheltered
	if _engine.is_in_check(next_board, color):
		return _rejected()
	next_state.move_history.append(event.duplicate(true))
	return {
		"ok": true,
		"state": next_state,
		"board": next_board,
		"event": event,
		"consumes_turn": true,
	}


func projection(dungeon: Dictionary, surface_board: Dictionary, color: String) -> Dictionary:
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return _empty_projection()
	var visible_map: Dictionary = _fog.visible_squares({"board": dungeon.board}, color)
	var visible_squares: Array[int] = []
	for square in visible_map:
		visible_squares.append(int(square))
	visible_squares.sort()

	var pieces: Array[Dictionary] = []
	for square in range(64):
		var piece: String = dungeon.board[square]
		if piece.is_empty():
			continue
		if piece[0] == color or visible_map.has(square):
			pieces.append({"square": square, "code": piece})

	var counts := _piece_counts(dungeon.board)
	var can_descend := _projected_can_descend(dungeon, surface_board, color, counts)
	var ascend_squares := _projected_ascend_squares(dungeon, surface_board, color)
	return {
		"open": bool(dungeon.open),
		"can_descend": can_descend,
		"descent_consumes_turn": can_descend and int(counts[color]) == int(counts[_opposite(color)]),
		"own_count": int(counts[color]),
		"active_floor": "dungeon" if int(counts[color]) > 0 else "surface",
		"visible_squares": visible_squares,
		"pieces": pieces,
		"can_ascend_squares": ascend_squares,
		"can_ascend": not ascend_squares.is_empty(),
	}


func is_in_check(dungeon: Dictionary, color: String) -> bool:
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return false
	return _engine.is_in_check(_transient_state(dungeon, color), color)


func legal_moves(dungeon: Dictionary, color: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return result
	var transient := _transient_state(dungeon, color)
	for move in _engine.legal_moves(transient):
		var applied: Dictionary = _engine.apply_move(transient, move)
		if (
			bool(applied.get("ok", false))
			and not str(applied.get("event", {}).get("captured", "")).ends_with("K")
			and _board_counts_are_balanced(applied.state.board)
		):
			result.append(move.duplicate(true))
	return result


func canonical_en_passant(dungeon: Dictionary, color: String) -> int:
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return -1
	var target := int(dungeon.en_passant)
	if target < 0 or target >= 64:
		return -1
	for move in legal_moves(dungeon, color):
		if int(move.get("to", -1)) == target and bool(move.get("en_passant", false)):
			return target
	return -1


func has_legal_action(dungeon: Dictionary, surface_board: Dictionary, color: String) -> bool:
	if not _valid_color(color) or not _valid_dungeon(dungeon):
		return false
	if not legal_moves(dungeon, color).is_empty():
		return true
	var counts := _piece_counts(dungeon.board)
	return _can_descend(dungeon, surface_board, color, counts) or not _ascend_squares(dungeon, surface_board, color, counts).is_empty()


func _can_descend(dungeon: Dictionary, surface_board: Dictionary, color: String, counts: Dictionary) -> bool:
	if not _valid_surface_board(surface_board):
		return false
	var other := _opposite(color)
	if not _counts_are_balanced(counts) or int(counts[color]) > int(counts[other]):
		return false
	for square in range(64):
		var piece: String = surface_board.board[square]
		if not piece.is_empty() and piece[0] == color and str(dungeon.board[square]).is_empty():
			var candidate: Dictionary = dungeon.duplicate(true)
			candidate.board[square] = piece
			if not is_in_check(candidate, color):
				return true
	return false


func _projected_can_descend(dungeon: Dictionary, surface_board: Dictionary, color: String, counts: Dictionary) -> bool:
	if not _valid_surface_board(surface_board):
		return false
	var other := _opposite(color)
	if not _counts_are_balanced(counts) or int(counts[color]) > int(counts[other]):
		return false
	for square in range(64):
		var surface_piece: String = surface_board.board[square]
		if surface_piece.is_empty() or surface_piece[0] != color:
			continue
		var lower_piece: String = dungeon.board[square]
		# Friendly lower pieces are always known. Enemy occupancy and attacks may
		# be hidden, so they remain generic authority-time rejection causes.
		if lower_piece.is_empty() or lower_piece[0] != color:
			return true
	return false


func _ascend_squares(dungeon: Dictionary, surface_board: Dictionary, color: String, counts: Dictionary) -> Array[int]:
	var result: Array[int] = []
	if not _valid_surface_board(surface_board):
		return result
	var after := counts.duplicate(true)
	after[color] = int(after[color]) - 1
	if not _counts_are_balanced(after):
		return result
	for square in range(64):
		var piece: String = dungeon.board[square]
		if piece.is_empty() or piece[0] != color or not _on_opponent_half(color, square):
			continue
		var surface_piece: String = surface_board.board[square]
		if not surface_piece.is_empty() and surface_piece[0] == color:
			continue
		var candidate: Dictionary = dungeon.duplicate(true)
		candidate.board[square] = ""
		if not is_in_check(candidate, color):
			result.append(square)
	return result


func _projected_ascend_squares(dungeon: Dictionary, surface_board: Dictionary, color: String) -> Array[int]:
	var result: Array[int] = []
	if not _valid_surface_board(surface_board):
		return result
	for square in range(64):
		var piece: String = dungeon.board[square]
		if piece.is_empty() or piece[0] != color or not _on_opponent_half(color, square):
			continue
		var surface_piece: String = surface_board.board[square]
		if surface_piece.is_empty() or surface_piece[0] != color:
			result.append(square)
	return result


func _eligible_ascent_square(dungeon: Dictionary, color: String, square: int) -> bool:
	if square < 0 or square >= 64 or not _on_opponent_half(color, square):
		return false
	var piece: String = dungeon.board[square]
	return not piece.is_empty() and piece[0] == color


func _on_opponent_half(color: String, square: int) -> bool:
	var rank := square / 8
	return rank >= 4 if color == WHITE else rank <= 3


func _transient_state(dungeon: Dictionary, color: String) -> Dictionary:
	return {
		"board": dungeon.board.duplicate(true),
		"turn": color,
		"castling": {"wK": false, "wQ": false, "bK": false, "bQ": false},
		"en_passant": int(dungeon.en_passant),
		"halfmove": 0,
		"fullmove": 1,
		"position_history": [],
		"move_history": [],
		"sheltered_kings": {WHITE: true, BLACK: true},
		"variant_key": "dungeon",
		"result": {"type": "active", "winner": "", "reason": ""},
	}


func _surface_shelter(surface_board: Dictionary) -> Dictionary:
	var sheltered := {WHITE: false, BLACK: false}
	if surface_board.has("sheltered_kings") and surface_board.sheltered_kings is Dictionary:
		for color in [WHITE, BLACK]:
			sheltered[color] = bool(surface_board.sheltered_kings.get(color, false))
	return sheltered


func _piece_counts(board: Array) -> Dictionary:
	var counts := {WHITE: 0, BLACK: 0}
	for piece_value in board:
		var piece := str(piece_value)
		if not piece.is_empty() and _valid_piece(piece):
			counts[piece[0]] += 1
	return counts


func _board_counts_are_balanced(board: Array) -> bool:
	return _counts_are_balanced(_piece_counts(board))


func _counts_are_balanced(counts: Dictionary) -> bool:
	return abs(int(counts.get(WHITE, 0)) - int(counts.get(BLACK, 0))) <= 1


func _valid_action_inputs(dungeon: Dictionary, surface_board: Dictionary, color: String) -> bool:
	return _valid_color(color) and _valid_dungeon(dungeon) and _valid_surface_board(surface_board)


func _valid_dungeon(dungeon: Dictionary) -> bool:
	if not dungeon.has_all(["open", "board", "en_passant", "move_history"]):
		return false
	if not (dungeon.board is Array and dungeon.board.size() == 64 and dungeon.move_history is Array):
		return false
	for piece_value in dungeon.board:
		var piece := str(piece_value)
		if not piece.is_empty() and not _valid_piece(piece):
			return false
	return _board_counts_are_balanced(dungeon.board)


func _valid_surface_board(surface_board: Dictionary) -> bool:
	if not surface_board.has_all(["board", "castling", "en_passant"]):
		return false
	return surface_board.board is Array and surface_board.board.size() == 64 and surface_board.castling is Dictionary


func _valid_piece(piece: String) -> bool:
	return piece.length() == 2 and _valid_color(piece[0]) and piece[1] in PIECE_KINDS


func _valid_color(color: String) -> bool:
	return color == WHITE or color == BLACK


func _opposite(color: String) -> String:
	return BLACK if color == WHITE else WHITE


func _disable_rook_right(rights: Dictionary, rook_square: int) -> void:
	match rook_square:
		0: rights.wQ = false
		7: rights.wK = false
		56: rights.bQ = false
		63: rights.bK = false


func _empty_projection() -> Dictionary:
	return {
		"open": false,
		"can_descend": false,
		"descent_consumes_turn": false,
		"own_count": 0,
		"active_floor": "surface",
		"visible_squares": [],
		"pieces": [],
		"can_ascend_squares": [],
		"can_ascend": false,
	}


func _rejected() -> Dictionary:
	return {"ok": false, "error": "Dungeon action rejected"}
