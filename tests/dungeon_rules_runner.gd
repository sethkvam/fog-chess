extends SceneTree

var DungeonRulesScript = preload("res://src/core/dungeon_rules.gd")
var failures: Array[String] = []
var assertions := 0
var rules
var engine


func _init() -> void:
	rules = DungeonRulesScript.new()
	engine = load("res://src/core/chess_engine.gd").new()
	_test_new_state_and_copy_boundaries()
	_test_balanced_repeating_descent_costs()
	_test_descent_rejections_and_surface_effects()
	_test_orthodox_dungeon_movement()
	_test_dungeon_capture_balance_and_king_safety()
	_test_ascend_rules_and_deathmatch_seam()
	_test_projection_uses_normal_fog_without_leaks()
	_test_combined_action_queries()
	_finish()


func _test_new_state_and_copy_boundaries() -> void:
	var first: Dictionary = rules.new_state()
	var second: Dictionary = rules.new_state()
	_equal(first.open, false, "new dungeon starts closed")
	_equal(first.en_passant, -1, "new dungeon has no en passant target")
	_equal(first.board.size(), 64, "new dungeon has sixty-four aligned squares")
	_equal(first.board.count(""), 64, "new dungeon board starts empty")
	_equal(first.move_history, [], "new dungeon history starts empty")
	first.board[0] = "wR"
	_check(second.board[0].is_empty(), "new states do not share their board arrays")


func _test_balanced_repeating_descent_costs() -> void:
	var dungeon: Dictionary = rules.new_state()
	var board: Dictionary = engine.new_game()
	dungeon.en_passant = engine.square("c3")
	board.en_passant = engine.square("e3")
	var white_first: Dictionary = rules.descend(dungeon, board, "w", engine.square("e2"))
	_check(white_first.ok and white_first.consumes_turn, "first balanced descent succeeds and costs a turn")
	_equal(white_first.state.en_passant, -1, "paid descent clears dungeon en passant")
	_equal(white_first.board.en_passant, -1, "paid descent clears surface en passant")
	_equal(_counts(white_first.state), {"w": 1, "b": 0}, "first descent puts one white piece below")
	_equal(white_first.state.open, true, "first descent opens dungeon")

	var white_leading: Dictionary = rules.descend(white_first.state, white_first.board, "w", engine.square("d2"))
	_equal(white_leading, _rejected(), "player already leading by one cannot descend")
	var free_dungeon: Dictionary = white_first.state.duplicate(true)
	var free_surface: Dictionary = white_first.board.duplicate(true)
	free_dungeon.en_passant = engine.square("c6")
	free_surface.en_passant = engine.square("e6")
	var black_first: Dictionary = rules.descend(free_dungeon, free_surface, "b", engine.square("e7"))
	_check(black_first.ok and not black_first.consumes_turn, "trailing player descends free")
	_equal(black_first.state.en_passant, engine.square("c6"), "free descent preserves dungeon en passant")
	_equal(black_first.board.en_passant, engine.square("e6"), "free descent preserves surface en passant")
	_equal(_counts(black_first.state), {"w": 1, "b": 1}, "free response restores equal counts")

	var white_second: Dictionary = rules.descend(black_first.state, black_first.board, "w", engine.square("d2"))
	_check(white_second.ok and white_second.consumes_turn, "next equal-count descent costs a turn")
	var black_second: Dictionary = rules.descend(white_second.state, white_second.board, "b", engine.square("d7"))
	_check(black_second.ok and not black_second.consumes_turn, "second trailing response is also free")
	_equal(_counts(black_second.state), {"w": 2, "b": 2}, "descent alternation repeats beyond one entry each")


func _test_descent_rejections_and_surface_effects() -> void:
	var dungeon: Dictionary = rules.new_state()
	var board: Dictionary = engine.from_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq a3 0 1")
	board.variant_key = "fog-dungeon-v1"
	var dungeon_before := dungeon.duplicate(true)
	var board_before := board.duplicate(true)
	var king_entry: Dictionary = rules.descend(dungeon, board, "w", engine.square("e1"))
	_check(king_entry.ok, "king may descend at the rules seam")
	_equal(king_entry.board.board[engine.square("e1")], "", "descent removes piece from aligned surface square")
	_equal(king_entry.state.board[engine.square("e1")], "wK", "descent places piece on aligned dungeon square")
	_equal(king_entry.board.castling, {"wK": false, "wQ": false, "bK": true, "bQ": true}, "descending king disables both own castling rights")
	_equal(king_entry.board.en_passant, -1, "descent clears surface en passant")
	_equal(king_entry.board.sheltered_kings, {"w": true, "b": false}, "descending king marks surface shelter state")
	_equal(king_entry.board.variant_key, "fog-dungeon-v1", "descent preserves surface variant metadata")
	_equal(king_entry.event.action, "descend", "descent event identifies action")
	_equal(king_entry.event.floor, "dungeon", "descent event identifies destination floor")
	_equal(dungeon, dungeon_before, "successful descent does not mutate dungeon input")
	_equal(board, board_before, "successful descent does not mutate surface input")
	king_entry.state.board[engine.square("e1")] = ""
	king_entry.board.board[engine.square("a1")] = ""
	_equal(dungeon, dungeon_before, "returned dungeon has no input aliases")
	_equal(board, board_before, "returned surface board has no input aliases")

	var occupied: Dictionary = rules.new_state()
	occupied.board[engine.square("a1")] = "bN"
	var occupied_before: Dictionary = occupied.duplicate(true)
	var rejected: Dictionary = rules.descend(occupied, board, "w", engine.square("a1"))
	_equal(rejected, _rejected(), "descent requires empty aligned dungeon square")
	_equal(occupied, occupied_before, "failed descent does not mutate dungeon input")
	_equal(rules.descend(rules.new_state(), board, "w", engine.square("e8")), _rejected(), "opponent surface piece cannot descend")
	_equal(rules.descend(rules.new_state(), board, "x", 0), _rejected(), "invalid color is rejected generically")

	var rook_cases := [
		{"square": "a1", "color": "w", "disabled": "wQ", "preserved": "wK"},
		{"square": "h1", "color": "w", "disabled": "wK", "preserved": "wQ"},
		{"square": "a8", "color": "b", "disabled": "bQ", "preserved": "bK"},
		{"square": "h8", "color": "b", "disabled": "bK", "preserved": "bQ"},
	]
	for rook_case in rook_cases:
		var rook_entry: Dictionary = rules.descend(rules.new_state(), board, rook_case.color, engine.square(rook_case.square))
		_check(rook_entry.ok, "%s corner rook can descend" % rook_case.square)
		_equal(rook_entry.board.castling[rook_case.disabled], false, "%s rook disables matching castling right" % rook_case.square)
		_equal(rook_entry.board.castling[rook_case.preserved], true, "%s rook preserves opposite castling right" % rook_case.square)

	var checked := _dungeon({"e1": "wK", "e8": "bR"})
	var blocking_surface: Dictionary = engine.from_fen("4k3/8/8/8/8/8/4B3/8 w - - 0 1")
	blocking_surface.sheltered_kings.w = true
	var blocking_descent: Dictionary = rules.descend(checked, blocking_surface, "w", engine.square("e2"))
	_check(blocking_descent.ok, "descent may resolve dungeon check by blocking its line")
	_check(not rules.is_in_check(blocking_descent.state, "w"), "blocking descent leaves dungeon king safe")


func _test_orthodox_dungeon_movement() -> void:
	var rook_state := _dungeon({"d4": "wR", "d6": "bP"})
	_equal(rules.move_piece(rook_state, "w", {"from": engine.square("d4"), "to": engine.square("e5")}), _rejected(), "rook rejects diagonal dungeon move")
	var rook_capture: Dictionary = rules.move_piece(rook_state, "w", {"from": engine.square("d4"), "to": engine.square("d6")})
	_check(rook_capture.ok and rook_capture.consumes_turn, "rook uses orthodox ray capture below ground")
	_equal(rook_capture.state.board[engine.square("d6")], "wR", "dungeon capture places rook on target")
	_equal(rook_capture.event.captured, "bP", "dungeon move event records capture")
	_equal(rook_capture.event.action, "dungeon_move", "dungeon move event identifies action")
	_equal(rook_capture.event.floor, "dungeon", "dungeon move event identifies floor")

	var blocked := _dungeon({"c1": "wB", "d2": "wP", "h8": "bR"})
	_equal(rules.move_piece(blocked, "w", {"from": engine.square("c1"), "to": engine.square("e3")}), _rejected(), "friendly blocker stops bishop ray")
	var knight_state := _dungeon({"d4": "wN", "h8": "bR"})
	_check(rules.move_piece(knight_state, "w", {"from": engine.square("d4"), "to": engine.square("f5")}).ok, "knight keeps orthodox jump geometry")

	var pawns := _dungeon({"e2": "wP", "d4": "bP"})
	var double_step: Dictionary = rules.move_piece(pawns, "w", {"from": engine.square("e2"), "to": engine.square("e4")})
	_check(double_step.ok, "dungeon pawn may double-step from home rank")
	_equal(double_step.state.en_passant, engine.square("e3"), "dungeon double-step records en passant target")
	var en_passant: Dictionary = rules.move_piece(double_step.state, "b", {"from": engine.square("d4"), "to": engine.square("e3")})
	_check(en_passant.ok and en_passant.event.en_passant, "dungeon pawn supports en passant")
	_equal(en_passant.state.board[engine.square("e4")], "", "en passant removes bypassed dungeon pawn")
	_equal(rules.canonical_en_passant(double_step.state, "b"), engine.square("e3"), "repetition identity retains a legally capturable dungeon en passant target")
	var inert_double: Dictionary = rules.move_piece(_dungeon({"e2": "wP", "a8": "bR"}), "w", {"from": engine.square("e2"), "to": engine.square("e4")})
	_equal(rules.canonical_en_passant(inert_double.state, "b"), -1, "repetition identity drops an inert dungeon en passant target")

	var promotion_state := _dungeon({"a7": "wP", "h8": "bR"})
	var promoted: Dictionary = rules.move_piece(promotion_state, "w", {"from": engine.square("a7"), "to": engine.square("a8"), "promotion": "N"})
	_check(promoted.ok, "dungeon pawn promotion succeeds")
	_equal(promoted.state.board[engine.square("a8")], "wN", "requested dungeon promotion is honored")


func _test_dungeon_capture_balance_and_king_safety() -> void:
	var leading := _dungeon({"a1": "wR", "h1": "wN", "a8": "bR"})
	var leading_before := leading.duplicate(true)
	_equal(rules.move_piece(leading, "w", {"from": engine.square("a1"), "to": engine.square("a8")}), _rejected(), "capture that creates two-piece lead is rejected")
	_equal(leading, leading_before, "rejected capture leaves dungeon input unchanged")

	var trailing := _dungeon({"a1": "wR", "h1": "wN", "a8": "bR"})
	var balancing_capture: Dictionary = rules.move_piece(trailing, "b", {"from": engine.square("a8"), "to": engine.square("a1")})
	_check(balancing_capture.ok, "trailing player may capture to restore equal counts")
	_equal(_counts(balancing_capture.state), {"w": 1, "b": 1}, "legal capture preserves balance invariant")

	var pinned := _dungeon({"e1": "wK", "e2": "wR", "e8": "bR"})
	_check(rules.is_in_check(pinned, "w") == false, "blocking dungeon rook shelters its king")
	_equal(rules.move_piece(pinned, "w", {"from": engine.square("e2"), "to": engine.square("d2")}), _rejected(), "dungeon move may not expose own king")
	var checked := _dungeon({"e1": "wK", "e8": "bR"})
	_check(rules.is_in_check(checked, "w"), "dungeon king uses orthodox check geometry")
	var king_target := _dungeon({"e1": "wR", "e8": "bK"})
	_equal(rules.move_piece(king_target, "w", {"from": engine.square("e1"), "to": engine.square("e8")}), _rejected(), "dungeon pieces check rather than capture an enemy king")
	_check(not _has_move(rules.legal_moves(king_target, "w"), engine.square("e1"), engine.square("e8")), "public dungeon moves omit enemy-king capture")


func _test_ascend_rules_and_deathmatch_seam() -> void:
	var surface: Dictionary = engine.from_fen("4k3/8/8/8/8/8/8/8 w - a3 0 1")
	surface.sheltered_kings.w = true
	var white_state := _dungeon({"e5": "wK", "a8": "bR"})
	var white_before := white_state.duplicate(true)
	var surface_before := surface.duplicate(true)
	var white_up: Dictionary = rules.ascend(white_state, surface, "w", engine.square("e5"))
	_check(white_up.ok and white_up.consumes_turn, "white ascends empty aligned square on black half")
	_equal(white_up.state.board[engine.square("e5")], "", "successful ascent removes dungeon piece")
	_equal(white_up.board.board[engine.square("e5")], "wK", "successful ascent restores piece to surface")
	_equal(white_up.board.sheltered_kings.w, false, "ascending king clears surface shelter marker")
	_equal(white_up.board.en_passant, -1, "ascent clears surface en passant")
	_equal(white_up.event.action, "ascend", "ascent event identifies action")
	_equal(white_up.event.floor, "surface", "ascent event identifies destination floor")
	_equal(white_state, white_before, "successful ascent does not mutate dungeon input")
	_equal(surface, surface_before, "successful ascent does not mutate surface input")

	var black_state := _dungeon({"d4": "bN", "h1": "wR"})
	_check(rules.ascend(black_state, surface, "b", engine.square("d4")).ok, "black ascends empty aligned square on white half")
	_equal(rules.ascend(_dungeon({"e4": "wN"}), surface, "w", engine.square("e4")), _rejected(), "white cannot ascend from own half")
	_equal(rules.ascend(_dungeon({"e5": "wN"}), surface, "w", engine.square("f5")), _rejected(), "ascent target must align with dungeon piece")

	var friendly_surface := surface.duplicate(true)
	friendly_surface.board[engine.square("e5")] = "wP"
	_equal(rules.ascend(_dungeon({"e5": "wN", "a8": "bR"}), friendly_surface, "w", engine.square("e5")), _rejected(), "friendly occupied surface ascent is rejected")

	var enemy_surface := surface.duplicate(true)
	enemy_surface.board[engine.square("e5")] = "bQ"
	var collision_state := _dungeon({"e5": "wN", "a8": "bR"})
	var collision_before := collision_state.duplicate(true)
	var enemy_before := enemy_surface.duplicate(true)
	var collision: Dictionary = rules.ascend(collision_state, enemy_surface, "w", engine.square("e5"))
	_equal(collision.ok, false, "enemy surface ascent remains unresolved")
	_equal(collision.code, "deathmatch_required", "enemy surface ascent enters deathmatch seam")
	_equal(collision.error, "Dungeon action rejected", "unresolved ascent remains generic to remote caller")
	_equal(collision.contenders, {"dungeon": "wN", "surface": "bQ", "square": engine.square("e5")}, "deathmatch returns server-only contenders")
	_equal(collision.consumes_turn, false, "unresolved deathmatch does not consume turn")
	_equal(collision_state, collision_before, "deathmatch seam does not mutate dungeon input")
	_equal(enemy_surface, enemy_before, "deathmatch seam does not mutate surface input")

	var trailing := _dungeon({"e5": "wN", "a8": "bR", "h8": "bN"})
	_equal(rules.ascend(trailing, surface, "w", engine.square("e5")), _rejected(), "ascent cannot leave actor trailing by two")

	var checked_king := _dungeon({"e5": "wK", "e8": "bR"})
	_check(rules.is_in_check(checked_king, "w"), "king is checked before resolving ascent")
	_check(rules.ascend(checked_king, surface, "w", engine.square("e5")).ok, "dungeon king may ascend out of dungeon check")
	var attacked_surface: Dictionary = surface.duplicate(true)
	attacked_surface.board[engine.square("a5")] = "bR"
	_equal(rules.ascend(checked_king, attacked_surface, "w", engine.square("e5")), _rejected(), "ascending king must be safe on destination surface")


func _test_projection_uses_normal_fog_without_leaks() -> void:
	var dungeon := _dungeon({"a1": "wR", "c1": "wB", "h1": "wN", "a4": "bP", "h8": "bQ"})
	dungeon.en_passant = engine.square("h6")
	var surface: Dictionary = engine.new_game()
	var view: Dictionary = rules.projection(dungeon, surface, "w")
	_equal(view.open, true, "projection reports dungeon open")
	_equal(view.own_count, 3, "projection reports only own live count")
	_check(not view.has("en_passant"), "projection does not leak an authoritative dungeon en passant target")
	_equal(view.active_floor, "dungeon", "own underground pieces activate dungeon floor")
	_check(view.visible_squares.has(engine.square("a4")), "rook fog sees through to first dungeon blocker")
	_check(_view_has_piece(view, "wR", engine.square("a1")) and _view_has_piece(view, "wB", engine.square("c1")) and _view_has_piece(view, "wN", engine.square("h1")), "projection includes all friendly dungeon pieces")
	_check(_view_has_piece(view, "bP", engine.square("a4")), "visible enemy dungeon piece is disclosed")
	_check(not _view_has_piece(view, "bQ", engine.square("h8")), "hidden enemy dungeon piece and location do not leak")
	_check(not view.has("board") and not view.has("move_history"), "projection omits authoritative dungeon board and history")
	_check(not view.has("opponent_count") and not view.has("origins") and not view.has("contenders"), "projection omits opponent-only counts and history details")
	_equal(view.can_descend, false, "leading player cannot descend")
	var hidden_pin := _dungeon({"a5": "wK", "b5": "wN", "h5": "bR"})
	var hidden_pin_view: Dictionary = rules.projection(hidden_pin, surface, "w")
	_check(not _view_has_piece(hidden_pin_view, "bR", engine.square("h5")), "hidden dungeon pinning rook stays absent from projection")
	_check(hidden_pin_view.can_ascend_squares.has(engine.square("b5")), "projected ascent geometry does not reveal a hidden lower-floor pin")
	var hidden_entry_attack := _dungeon({"e8": "bR"})
	var king_surface: Dictionary = engine.from_fen("k7/8/8/8/8/8/8/4K3 w - - 0 1")
	var hidden_entry_view: Dictionary = rules.projection(hidden_entry_attack, king_surface, "w")
	_check(not _view_has_piece(hidden_entry_view, "bR", engine.square("e8")), "hidden lower-floor entry attacker stays absent from projection")
	_check(hidden_entry_view.can_descend, "projected descent availability does not reveal a hidden lower-floor attack")

	var balanced := _dungeon({"e5": "wN", "h8": "bR"})
	var balanced_view: Dictionary = rules.projection(balanced, surface, "w")
	_check(balanced_view.can_descend and balanced_view.descent_consumes_turn, "balanced player with aligned vacancy can descend for a turn")
	_check(balanced_view.can_ascend and balanced_view.can_ascend_squares.has(engine.square("e5")), "projection exposes eligible own ascent square")
	var trailing := _dungeon({"e5": "wN", "a8": "bR", "h8": "bN"})
	var trailing_view: Dictionary = rules.projection(trailing, surface, "w")
	_check(trailing_view.can_descend and not trailing_view.descent_consumes_turn, "trailing player projection exposes free balancing descent")
	var before := balanced.duplicate(true)
	balanced_view.pieces.clear()
	balanced_view.visible_squares.clear()
	_equal(balanced, before, "projection arrays do not alias authoritative state")


func _test_combined_action_queries() -> void:
	var surface: Dictionary = engine.new_game()
	var checked := _dungeon({"e1": "wK", "e8": "bR"})
	_check(rules.has_legal_action(checked, surface, "w"), "checked dungeon king has legal resolving moves")
	var immobile := _dungeon({"a1": "wK", "a2": "bR", "b2": "bQ"})
	_check(not rules.has_legal_action(immobile, {}, "w"), "combined query reports no legal action without resolution or surface option")
	var leading := _dungeon({"a1": "wR", "h1": "wN", "a8": "bR"})
	var moves: Array[Dictionary] = rules.legal_moves(leading, "w")
	_check(not _has_move(moves, engine.square("a1"), engine.square("a8")), "public legal moves filters captures that violate count balance")
	_check(_has_move(moves, engine.square("a1"), engine.square("a2")), "public legal moves retains balanced orthodox moves")


func _dungeon(pieces: Dictionary) -> Dictionary:
	var state: Dictionary = rules.new_state()
	state.open = true
	for square_name in pieces:
		state.board[engine.square(square_name)] = pieces[square_name]
	return state


func _counts(state: Dictionary) -> Dictionary:
	var result := {"w": 0, "b": 0}
	for piece in state.board:
		if not piece.is_empty():
			result[piece[0]] += 1
	return result


func _view_has_piece(view: Dictionary, code: String, square: int) -> bool:
	for piece in view.pieces:
		if piece.code == code and piece.square == square:
			return true
	return false


func _has_move(moves: Array[Dictionary], from_square: int, to_square: int) -> bool:
	for move in moves:
		if int(move.from) == from_square and int(move.to) == to_square:
			return true
	return false


func _rejected() -> Dictionary:
	return {"ok": false, "error": "Dungeon action rejected"}


func _finish() -> void:
	if failures.is_empty():
		print("DUNGEON_RULES_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("DUNGEON_RULES_FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
