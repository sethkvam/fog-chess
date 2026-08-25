class_name TwoFloorAdjudicator
extends RefCounted

const _CHESS_ENGINE_SCRIPT = preload("res://src/core/chess_engine.gd")
const _DUNGEON_RULES_SCRIPT = preload("res://src/core/dungeon_rules.gd")
const _COLORS := ["w", "b"]
const _PIECE_KINDS := ["P", "N", "B", "R", "Q", "K"]

var _engine = _CHESS_ENGINE_SCRIPT.new()
var _dungeon_rules = _DUNGEON_RULES_SCRIPT.new()


func adjudicate(position: Dictionary, context: Dictionary) -> Dictionary:
	_assert_position(position)
	_assert_context(context)

	var surface: Dictionary = position.surface
	var dungeon: Dictionary = position.dungeon
	var checks := {}
	for color in _COLORS:
		var surface_check := _engine.is_in_check(surface, color)
		var dungeon_check := _dungeon_rules.is_in_check(dungeon, color)
		checks[color] = {
			"surface": surface_check,
			"dungeon": dungeon_check,
			"combined": surface_check or dungeon_check,
		}

	var current_color: String = surface.turn
	var deferred: bool = context.unresolved_deathmatch
	var position_key := _combined_position_key(position)
	var has_legal_continuation := _has_legal_continuation(position, current_color, checks[current_color], deferred)
	return {
		"checks": checks,
		"permitted_move_floors": {
			"surface": not bool(checks[current_color].dungeon),
			"dungeon": not bool(checks[current_color].surface),
		},
		"has_legal_continuation": has_legal_continuation,
		"outcome": _outcome(position, context, position_key, has_legal_continuation, bool(checks[current_color].combined)),
		"position_key": position_key,
		"mating_material": {
			"w": _has_mating_material(position, "w"),
			"b": _has_mating_material(position, "b"),
		},
		"deferred": deferred,
	}


func assess_occupied_ascent(position: Dictionary, candidate: Dictionary) -> Dictionary:
	_assert_position(position)
	_assert_occupied_ascent_candidate(position, candidate)

	var color: String = candidate.color
	if _is_color_in_check(position, color):
		return {"allowed": false, "reason": "color_in_check"}

	var attacker_piece: String = candidate.contenders.dungeon
	if not attacker_piece.ends_with("K"):
		return {"allowed": true, "reason": "allowed"}

	var surfaced_king: Dictionary = position.surface.duplicate(true)
	var square: int = candidate.square
	surfaced_king.board[square] = attacker_piece
	surfaced_king.sheltered_kings[color] = false
	if _engine.is_in_check(surfaced_king, color):
		return {"allowed": false, "reason": "king_would_be_in_check"}
	return {"allowed": true, "reason": "allowed"}


func _has_legal_continuation(position: Dictionary, color: String, current_checks: Dictionary, deferred: bool) -> bool:
	if deferred:
		return true

	var surface: Dictionary = position.surface
	var dungeon: Dictionary = position.dungeon
	if not bool(current_checks.dungeon) and not _engine.legal_moves(surface).is_empty():
		return true
	if not bool(current_checks.surface) and not _dungeon_rules.legal_moves(dungeon, color).is_empty():
		return true

	for square in range(64):
		var surface_piece: String = surface.board[square]
		if surface_piece.is_empty() or surface_piece[0] != color:
			continue
		var descended: Dictionary = _dungeon_rules.descend(dungeon, surface, color, square)
		if not bool(descended.get("ok", false)):
			continue
		assert(descended.has_all(["board", "state"]), "TwoFloorAdjudicator invariant: successful descent must contain board and state")
		if not _is_color_in_check({"surface": descended.board, "dungeon": descended.state}, color):
			return true

	for square in range(64):
		var dungeon_piece: String = dungeon.board[square]
		if dungeon_piece.is_empty() or dungeon_piece[0] != color:
			continue
		var ascended: Dictionary = _dungeon_rules.ascend(dungeon, surface, color, square)
		if bool(ascended.get("ok", false)):
			assert(ascended.has_all(["board", "state"]), "TwoFloorAdjudicator invariant: successful ascent must contain board and state")
			if not _is_color_in_check({"surface": ascended.board, "dungeon": ascended.state}, color):
				return true
			continue
		if str(ascended.get("code", "")) != "deathmatch_required":
			continue
		var contenders: Dictionary = ascended.get("contenders", {})
		assert(contenders.has_all(["dungeon", "surface"]), "TwoFloorAdjudicator invariant: occupied ascent must contain dungeon and surface contenders")
		var verdict := assess_occupied_ascent(position, {
			"color": color,
			"square": square,
			"contenders": {
				"dungeon": contenders.dungeon,
				"surface": contenders.surface,
			},
		})
		if bool(verdict.allowed):
			return true
	return false


func _outcome(
	position: Dictionary,
	context: Dictionary,
	position_key: String,
	has_legal_continuation: bool,
	current_color_in_check: bool
) -> Dictionary:
	if bool(context.unresolved_deathmatch):
		return _active_outcome()
	var color: String = position.surface.turn
	if not has_legal_continuation:
		if current_color_in_check:
			return {"type": "checkmate", "winner": _engine.opposite(color), "reason": "checkmate"}
		return {"type": "draw", "winner": "", "reason": "stalemate"}
	if int(position.surface.halfmove) >= 100:
		return {"type": "draw", "winner": "", "reason": "fifty_move"}
	var repetitions := 0
	for stored_key in context.position_history:
		if stored_key == position_key:
			repetitions += 1
	if repetitions >= 3:
		return {"type": "draw", "winner": "", "reason": "threefold_repetition"}
	# Combined insufficient material is intentionally disabled for this variant.
	return _active_outcome()


func _combined_position_key(position: Dictionary) -> String:
	var surface: Dictionary = position.surface
	var dungeon: Dictionary = position.dungeon
	var identity: Dictionary = surface.duplicate(true)
	if bool(dungeon.open):
		var cells: Array[String] = []
		for piece_value in dungeon.board:
			var piece := str(piece_value)
			cells.append(piece if not piece.is_empty() else "--")
		var color: String = surface.turn
		var dungeon_en_passant := -1
		if not _engine.is_in_check(surface, color):
			dungeon_en_passant = _dungeon_rules.canonical_en_passant(dungeon, color)
		identity.variant_key = "d:%s:%d" % [",".join(cells), dungeon_en_passant]
	else:
		identity.variant_key = ""
	if _dungeon_rules.is_in_check(dungeon, surface.turn):
		identity.en_passant = -1
	return _engine.position_key(identity)


func _is_color_in_check(position: Dictionary, color: String) -> bool:
	return _engine.is_in_check(position.surface, color) or _dungeon_rules.is_in_check(position.dungeon, color)


func _has_mating_material(position: Dictionary, color: String) -> bool:
	for floor_board in [position.surface.board, position.dungeon.board]:
		for piece_value in floor_board:
			if str(piece_value) == color + "K":
				return true
	return false


func _active_outcome() -> Dictionary:
	return {"type": "active", "winner": "", "reason": ""}


func _assert_position(position: Dictionary) -> void:
	assert(
		position.size() == 2 and position.has_all(["surface", "dungeon"]),
		"TwoFloorAdjudicator invariant: position must contain only surface and dungeon"
	)
	assert(position.surface is Dictionary, "TwoFloorAdjudicator invariant: position.surface must be a Dictionary")
	assert(position.dungeon is Dictionary, "TwoFloorAdjudicator invariant: position.dungeon must be a Dictionary")
	_assert_surface(position.surface)
	_assert_dungeon(position.dungeon)


func _assert_surface(surface: Dictionary) -> void:
	assert(
		surface.has_all(["board", "turn", "castling", "en_passant", "halfmove", "fullmove", "sheltered_kings"]),
		"TwoFloorAdjudicator invariant: surface is missing a required chess-state field"
	)
	_assert_board(surface.board, "surface.board")
	assert(surface.turn is String and surface.turn in _COLORS, "TwoFloorAdjudicator invariant: surface.turn must be w or b")
	assert(surface.castling is Dictionary, "TwoFloorAdjudicator invariant: surface.castling must be a Dictionary")
	assert(surface.castling.has_all(["wK", "wQ", "bK", "bQ"]), "TwoFloorAdjudicator invariant: surface.castling is missing a required right")
	for right in ["wK", "wQ", "bK", "bQ"]:
		assert(surface.castling[right] is bool, "TwoFloorAdjudicator invariant: surface.castling.%s must be bool" % right)
	_assert_en_passant(surface.en_passant, "surface.en_passant")
	assert(surface.halfmove is int and int(surface.halfmove) >= 0, "TwoFloorAdjudicator invariant: surface.halfmove must be a non-negative int")
	assert(surface.fullmove is int and int(surface.fullmove) >= 1, "TwoFloorAdjudicator invariant: surface.fullmove must be a positive int")
	assert(surface.sheltered_kings is Dictionary, "TwoFloorAdjudicator invariant: surface.sheltered_kings must be a Dictionary")
	assert(surface.sheltered_kings.has_all(_COLORS), "TwoFloorAdjudicator invariant: surface.sheltered_kings must contain w and b")
	for color in _COLORS:
		assert(surface.sheltered_kings[color] is bool, "TwoFloorAdjudicator invariant: surface.sheltered_kings.%s must be bool" % color)


func _assert_dungeon(dungeon: Dictionary) -> void:
	assert(dungeon.has_all(["open", "board", "en_passant", "move_history"]), "TwoFloorAdjudicator invariant: dungeon is missing a required state field")
	assert(dungeon.open is bool, "TwoFloorAdjudicator invariant: dungeon.open must be bool")
	_assert_board(dungeon.board, "dungeon.board")
	_assert_en_passant(dungeon.en_passant, "dungeon.en_passant")
	assert(dungeon.move_history is Array, "TwoFloorAdjudicator invariant: dungeon.move_history must be an Array")
	var counts := {"w": 0, "b": 0}
	for piece_value in dungeon.board:
		var piece: String = piece_value
		if not piece.is_empty():
			counts[piece[0]] += 1
	assert(abs(int(counts.w) - int(counts.b)) <= 1, "TwoFloorAdjudicator invariant: dungeon piece counts must remain balanced")


func _assert_context(context: Dictionary) -> void:
	assert(
		context.size() == 2 and context.has_all(["position_history", "unresolved_deathmatch"]),
		"TwoFloorAdjudicator invariant: context must contain only position_history and unresolved_deathmatch"
	)
	assert(context.position_history is Array, "TwoFloorAdjudicator invariant: context.position_history must be an Array")
	for stored_key in context.position_history:
		assert(stored_key is String, "TwoFloorAdjudicator invariant: every context.position_history entry must be a String")
	assert(context.unresolved_deathmatch is bool, "TwoFloorAdjudicator invariant: context.unresolved_deathmatch must be bool")


func _assert_occupied_ascent_candidate(position: Dictionary, candidate: Dictionary) -> void:
	assert(
		candidate.size() == 3 and candidate.has_all(["color", "square", "contenders"]),
		"TwoFloorAdjudicator invariant: occupied-ascent candidate must contain only color, square, and contenders"
	)
	assert(candidate.color is String and candidate.color in _COLORS, "TwoFloorAdjudicator invariant: occupied-ascent color must be w or b")
	assert(candidate.square is int and candidate.square >= 0 and candidate.square < 64, "TwoFloorAdjudicator invariant: occupied-ascent square must be an int from 0 through 63")
	assert(candidate.contenders is Dictionary, "TwoFloorAdjudicator invariant: occupied-ascent contenders must be a Dictionary")
	var contenders: Dictionary = candidate.contenders
	assert(
		contenders.size() == 2 and contenders.has_all(["dungeon", "surface"]),
		"TwoFloorAdjudicator invariant: occupied-ascent contenders must contain only dungeon and surface"
	)
	assert(_is_piece(contenders.dungeon), "TwoFloorAdjudicator invariant: occupied-ascent dungeon contender must be a piece code")
	assert(_is_piece(contenders.surface), "TwoFloorAdjudicator invariant: occupied-ascent surface contender must be a piece code")
	var color: String = candidate.color
	assert(contenders.dungeon[0] == color, "TwoFloorAdjudicator invariant: occupied-ascent dungeon contender must match candidate color")
	assert(contenders.surface[0] == _engine.opposite(color), "TwoFloorAdjudicator invariant: occupied-ascent surface contender must be an opponent")
	var square: int = candidate.square
	assert(color == position.surface.turn, "TwoFloorAdjudicator invariant: occupied-ascent color must be the side to move")
	assert(position.dungeon.board[square] == contenders.dungeon, "TwoFloorAdjudicator invariant: occupied-ascent dungeon contender must match the position")
	assert(position.surface.board[square] == contenders.surface, "TwoFloorAdjudicator invariant: occupied-ascent surface contender must match the position")


func _assert_board(board_value: Variant, field_name: String) -> void:
	assert(board_value is Array, "TwoFloorAdjudicator invariant: %s must be an Array" % field_name)
	var board: Array = board_value
	assert(board.size() == 64, "TwoFloorAdjudicator invariant: %s must contain 64 squares" % field_name)
	for piece_value in board:
		assert(piece_value is String, "TwoFloorAdjudicator invariant: every %s square must be a String" % field_name)
		assert(str(piece_value).is_empty() or _is_piece(piece_value), "TwoFloorAdjudicator invariant: %s contains an invalid piece code" % field_name)


func _assert_en_passant(value: Variant, field_name: String) -> void:
	assert(value is int and int(value) >= -1 and int(value) < 64, "TwoFloorAdjudicator invariant: %s must be an int from -1 through 63" % field_name)


func _is_piece(value: Variant) -> bool:
	if not value is String:
		return false
	var piece: String = value
	return piece.length() == 2 and piece[0] in _COLORS and piece[1] in _PIECE_KINDS
