extends SceneTree

var failures: Array[String] = []
var assertions := 0
var engine
var rules
var adjudicator


func _init() -> void:
	engine = load("res://src/core/chess_engine.gd").new()
	rules = load("res://src/core/dungeon_rules.gd").new()
	adjudicator = load("res://src/core/two_floor_adjudicator.gd").new()
	_test_check_state_and_cross_floor_gating()
	_test_legal_continuations()
	_test_terminal_outcomes_and_deferral()
	_test_combined_identity()
	_test_sheltered_kings_and_combined_repetition()
	_test_timeout_mating_material()
	_test_occupied_ascent_verdicts()
	_test_input_immutability()
	_finish()


func _test_check_state_and_cross_floor_gating() -> void:
	var surface_checked := _position(
		"4k3/8/8/8/8/4r3/8/4K3 w - - 0 1",
		_dungeon({})
	)
	var surface_result: Dictionary = adjudicator.adjudicate(surface_checked, _context())
	_true(surface_result.checks.w.surface, "surface check is reported for white")
	_true(not surface_result.checks.w.dungeon, "surface-only fixture has no dungeon check")
	_true(surface_result.checks.w.combined, "surface check contributes to combined check")
	_true(surface_result.permitted_move_floors.surface, "surface moves remain permitted to answer a surface check")
	_true(not surface_result.permitted_move_floors.dungeon, "dungeon moves cannot answer a surface check")
	_true(not surface_result.checks.b.combined, "per-color check state includes the safe opponent")

	var dungeon_checked := _position(
		"4k3/8/8/8/8/8/8/8 w - - 0 1",
		_dungeon({"e1": "wK", "e8": "bR"}),
		{"w": true, "b": false}
	)
	var dungeon_result: Dictionary = adjudicator.adjudicate(dungeon_checked, _context())
	_true(not dungeon_result.checks.w.surface, "sheltered dungeon king is not checked on surface")
	_true(dungeon_result.checks.w.dungeon, "dungeon check is reported for white")
	_true(dungeon_result.checks.w.combined, "dungeon check contributes to combined check")
	_true(dungeon_result.permitted_move_floors.surface == false, "surface moves cannot answer a dungeon check")
	_true(dungeon_result.permitted_move_floors.dungeon, "dungeon moves remain permitted during dungeon check")

	var clear := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({}))
	var clear_result: Dictionary = adjudicator.adjudicate(clear, _context())
	_true(clear_result.permitted_move_floors.surface, "surface moves are permitted with no cross-floor check")
	_true(clear_result.permitted_move_floors.dungeon, "dungeon moves are permitted with no cross-floor check")


func _test_legal_continuations() -> void:
	# The lower rook attacks e1, so descending the only surface piece is illegal;
	# no white lower piece exists to move or ascend.
	var surface_only := _position(
		"4k3/8/8/8/8/8/8/4K3 w - - 0 1",
		_dungeon({"e8": "bR"})
	)
	var surface_result: Dictionary = adjudicator.adjudicate(surface_only, _context())
	_true(not engine.legal_moves(surface_only.surface).is_empty(), "surface-only fixture retains an orthodox surface move")
	_true(rules.legal_moves(surface_only.dungeon, "w").is_empty(), "surface-only fixture has no white dungeon move")
	_true(not rules.descend(surface_only.dungeon, surface_only.surface, "w", engine.square("e1")).ok, "surface-only fixture rejects its only possible descent")
	_true(surface_result.has_legal_continuation, "surface move is the sole legal continuation")
	_true(surface_result.outcome.type == "active", "surface-only continuation prevents a terminal outcome")

	# Surface white is stalemated; a rook attacks a1 below to prevent descent;
	# the knight on e4 is on its own half and cannot ascend.
	var dungeon_only := _position(
		"8/8/8/8/8/1qk5/8/K7 w - - 0 1",
		_dungeon({"e4": "wN", "a8": "bR"})
	)
	var dungeon_result: Dictionary = adjudicator.adjudicate(dungeon_only, _context())
	_true(engine.legal_moves(dungeon_only.surface).is_empty(), "dungeon-only fixture has no surface move")
	_true(not rules.legal_moves(dungeon_only.dungeon, "w").is_empty(), "dungeon-only fixture retains a lower-floor move")
	_true(not rules.descend(dungeon_only.dungeon, dungeon_only.surface, "w", engine.square("a1")).ok, "dungeon-only fixture rejects descent into the checking rook")
	_true(not rules.ascend(dungeon_only.dungeon, dungeon_only.surface, "w", engine.square("e4")).ok, "dungeon-only fixture rejects own-half ascent")
	_true(dungeon_result.has_legal_continuation, "dungeon move is the sole legal continuation")
	_true(dungeon_result.outcome.type == "active", "dungeon-only continuation prevents a terminal outcome")

	# The surface king is stalemated, but the lower rook on h8 leaves a1 safe;
	# there are no white lower pieces that could move or ascend.
	var descent := _position(
		"8/8/8/8/8/1qk5/8/K7 w - - 0 1",
		_dungeon({"h8": "bR"})
	)
	var descent_result: Dictionary = adjudicator.adjudicate(descent, _context())
	_true(engine.legal_moves(descent.surface).is_empty(), "descent-only fixture has no surface move")
	_true(rules.legal_moves(descent.dungeon, "w").is_empty(), "descent-only fixture has no white dungeon move")
	_true(rules.descend(descent.dungeon, descent.surface, "w", engine.square("a1")).ok, "descent-only fixture retains the safe descent")
	_true(descent_result.has_legal_continuation, "descent is the sole legal continuation")
	_true(descent_result.outcome.type == "active", "descent-only continuation prevents a terminal outcome")

	# White is sheltered entirely below. The pawn cannot move through the black
	# knight on e6, cannot capture, and has no surface piece to descend. Removing
	# it through an empty ascent leaves the permitted one-versus-zero lower count.
	var empty_ascent := _position(
		"4k3/8/8/8/8/8/8/8 w - - 0 1",
		_dungeon({"e5": "wP", "e6": "bN"}),
		{"w": true, "b": false}
	)
	var empty_ascent_result: Dictionary = adjudicator.adjudicate(empty_ascent, _context())
	_true(engine.legal_moves(empty_ascent.surface).is_empty(), "empty-ascent-only fixture has no surface move")
	_true(rules.legal_moves(empty_ascent.dungeon, "w").is_empty(), "empty-ascent-only fixture has no dungeon move")
	_true(rules.ascend(empty_ascent.dungeon, empty_ascent.surface, "w", engine.square("e5")).ok, "empty-ascent-only fixture retains an empty ascent")
	_true(empty_ascent_result.has_legal_continuation, "empty ascent is the sole legal continuation")
	_true(empty_ascent_result.outcome.type == "active", "empty-ascent-only continuation prevents a terminal outcome")

	# This is the same blocked lower pawn, except an enemy now occupies its ascent
	# square. No ordinary move, descent, or empty ascent remains, leaving only the
	# admissible occupied-ascent deathmatch start.
	var occupied_ascent := _position(
		"4k3/8/8/4q3/8/8/8/8 w - - 0 1",
		_dungeon({"e5": "wP", "e6": "bN"}),
		{"w": true, "b": false}
	)
	var occupied_ascent_result: Dictionary = adjudicator.adjudicate(occupied_ascent, _context())
	var occupied_transition: Dictionary = rules.ascend(occupied_ascent.dungeon, occupied_ascent.surface, "w", engine.square("e5"))
	_true(engine.legal_moves(occupied_ascent.surface).is_empty(), "occupied-ascent-only fixture has no surface move")
	_true(rules.legal_moves(occupied_ascent.dungeon, "w").is_empty(), "occupied-ascent-only fixture has no dungeon move")
	_equal(occupied_transition.code, "deathmatch_required", "occupied-ascent-only fixture reaches the deathmatch seam")
	_equal(adjudicator.assess_occupied_ascent(occupied_ascent, _candidate("w", "e5", "wP", "bQ")), {"allowed": true, "reason": "allowed"}, "occupied-ascent-only fixture has an allowed adjudicator verdict")
	_true(occupied_ascent_result.has_legal_continuation, "occupied ascent is the sole legal continuation")
	_true(occupied_ascent_result.outcome.type == "active", "occupied-ascent-only continuation prevents a terminal outcome")


func _test_terminal_outcomes_and_deferral() -> void:
	var checkmate := _position(
		"8/8/8/8/8/2k5/1q6/K7 w - - 0 1",
		_dungeon({"a8": "bR"})
	)
	var mate_result: Dictionary = adjudicator.adjudicate(checkmate, _context())
	_equal(mate_result.outcome, {"type": "checkmate", "winner": "b", "reason": "checkmate"}, "combined checkmate preserves the outcome shape")
	_true(not mate_result.has_legal_continuation, "combined checkmate has no legal continuation")

	var stalemate := _position(
		"8/8/8/8/8/1qk5/8/K7 w - - 0 1",
		_dungeon({"a8": "bR"})
	)
	var stale_result: Dictionary = adjudicator.adjudicate(stalemate, _context())
	_equal(stale_result.outcome, {"type": "draw", "winner": "", "reason": "stalemate"}, "combined stalemate preserves the outcome shape")
	_true(not stale_result.has_legal_continuation, "combined stalemate has no legal continuation")

	var fifty := _position("4k3/8/8/8/8/8/8/4K3 w - - 100 1", _dungeon({}))
	_equal(adjudicator.adjudicate(fifty, _context()).outcome.reason, "fifty_move", "fifty-move draw survives combined adjudication")

	var repetition_position := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({}))
	var repetition_probe: Dictionary = adjudicator.adjudicate(repetition_position, _context())
	var repetition_context := _context([repetition_probe.position_key, repetition_probe.position_key, repetition_probe.position_key])
	_equal(adjudicator.adjudicate(repetition_position, repetition_context).outcome.reason, "threefold_repetition", "combined canonical key drives threefold repetition")

	var bare_kings := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({}))
	_equal(adjudicator.adjudicate(bare_kings, _context()).outcome.type, "active", "combined insufficient-material draw remains disabled")

	var deferred_context := _context([], true)
	var deferred_result: Dictionary = adjudicator.adjudicate(checkmate, deferred_context)
	_true(deferred_result.deferred, "unresolved deathmatch is explicit in adjudication")
	_true(deferred_result.has_legal_continuation, "unresolved deathmatch defers legal-continuation failure")
	_equal(deferred_result.outcome, {"type": "active", "winner": "", "reason": ""}, "unresolved deathmatch defers terminal outcomes")


func _test_combined_identity() -> void:
	var surface := "4k3/8/8/8/8/8/8/4K3 w - - 0 1"
	var first: Dictionary = adjudicator.adjudicate(_position(surface, _dungeon({"a1": "wN", "h8": "bR"})), _context())
	var second: Dictionary = adjudicator.adjudicate(_position(surface, _dungeon({"b1": "wN", "h8": "bR"})), _context())
	_true(first.position_key != second.position_key, "dungeon layout differentiates canonical combined identity")

	var checked_surface: Dictionary = engine.from_fen("8/8/8/8/3pP3/8/8/7K b - e3 0 1")
	checked_surface.sheltered_kings.b = true
	var cross_floor_ep := {"surface": checked_surface, "dungeon": _dungeon({"a1": "bK", "a8": "wR"})}
	var ep_result: Dictionary = adjudicator.adjudicate(cross_floor_ep, _context())
	_true(not ep_result.position_key.contains(" e3"), "dungeon check suppresses surface en-passant identity")

	var dungeon_ep := _dungeon({"e4": "wP", "d4": "bP"})
	dungeon_ep.en_passant = engine.square("e3")
	var dungeon_without_ep := dungeon_ep.duplicate(true)
	dungeon_without_ep.en_passant = -1
	var surface_check := "4k3/8/8/8/8/8/8/4R2K b - - 0 1"
	var checked_dungeon_ep: Dictionary = adjudicator.adjudicate(_position(surface_check, dungeon_ep), _context())
	var checked_without_dungeon_ep: Dictionary = adjudicator.adjudicate(_position(surface_check, dungeon_without_ep), _context())
	_equal(checked_dungeon_ep.position_key, checked_without_dungeon_ep.position_key, "surface check suppresses unusable dungeon en-passant identity")
	var clear_surface := "4k3/8/8/8/8/8/8/7K b - - 0 1"
	var clear_dungeon_ep: Dictionary = adjudicator.adjudicate(_position(clear_surface, dungeon_ep), _context())
	var clear_without_dungeon_ep: Dictionary = adjudicator.adjudicate(_position(clear_surface, dungeon_without_ep), _context())
	_true(clear_dungeon_ep.position_key != clear_without_dungeon_ep.position_key, "legally capturable dungeon en passant remains in combined identity")


func _test_sheltered_kings_and_combined_repetition() -> void:
	var both_sheltered := _position(
		"8/8/8/8/8/8/8/8 w - - 0 1",
		_dungeon({"e1": "wK", "e8": "bK"}),
		{"w": true, "b": true}
	)
	var sheltered_result: Dictionary = adjudicator.adjudicate(both_sheltered, _context())
	_true(not sheltered_result.checks.w.surface and not sheltered_result.checks.b.surface, "both sheltered kings are absent from surface check geometry")
	_true(not sheltered_result.checks.w.dungeon and not sheltered_result.checks.b.dungeon, "both lower kings are evaluated on the dungeon floor")

	var closed_dungeon: Dictionary = rules.new_state()
	var surface: Dictionary = engine.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	var closed_position := {"surface": surface, "dungeon": closed_dungeon}
	_equal(adjudicator.adjudicate(closed_position, _context()).position_key, engine.position_key(surface), "closed empty dungeon does not alter combined position identity")

	var first_position := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({"a1": "wN", "h8": "bR"}))
	var changed_position := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({"b1": "wN", "h8": "bR"}))
	var first_key := str(adjudicator.adjudicate(first_position, _context()).position_key)
	var changed_key := str(adjudicator.adjudicate(changed_position, _context()).position_key)
	_true(first_key != changed_key, "combined repetition identity distinguishes dungeon changes")
	_equal(adjudicator.adjudicate(changed_position, _context([first_key, first_key, first_key])).outcome.type, "active", "surface-equivalent history does not repeat after a dungeon change")
	_equal(adjudicator.adjudicate(changed_position, _context([changed_key, changed_key, changed_key])).outcome.reason, "threefold_repetition", "identical two-floor position repeats three times")


func _test_timeout_mating_material() -> void:
	var surface_king := _position("4k3/8/8/8/8/8/8/4K3 w - - 0 1", _dungeon({}))
	_true(adjudicator.adjudicate(surface_king, _context()).mating_material.w, "surface king retains timeout mating material")

	var dungeon_king := _position(
		"4k3/8/8/8/8/8/8/8 w - - 0 1",
		_dungeon({"e1": "wK"}),
		{"w": true, "b": false}
	)
	_true(adjudicator.adjudicate(dungeon_king, _context()).mating_material.w, "dungeon-only king retains timeout mating material")

	var absent_white := _position("4k3/8/8/8/8/8/8/8 w - - 0 1", _dungeon({}), {"w": true, "b": false})
	_true(not adjudicator.adjudicate(absent_white, _context()).mating_material.w, "absent king has no timeout mating material")


func _test_occupied_ascent_verdicts() -> void:
	var non_king := _position(
		"4k3/8/8/4q3/8/8/8/7K w - - 0 1",
		_dungeon({"e5": "wN", "a8": "bR"})
	)
	var knight_candidate := _candidate("w", "e5", "wN", "bQ")
	_equal(adjudicator.assess_occupied_ascent(non_king, knight_candidate), {"allowed": true, "reason": "allowed"}, "non-king occupied ascent is allowed when color is safe")

	var current_check := _position(
		"4k3/8/8/q7/8/8/8/8 w - - 0 1",
		_dungeon({"e1": "wK", "a5": "wN", "e8": "bR"}),
		{"w": true, "b": false}
	)
	_equal(adjudicator.assess_occupied_ascent(current_check, _candidate("w", "a5", "wN", "bQ")).reason, "color_in_check", "occupied ascent rejects an already checked color")

	var king_safe := _position(
		"4k3/8/8/4q3/8/8/8/8 w - - 0 1",
		_dungeon({"e5": "wK", "a8": "bR"}),
		{"w": true, "b": false}
	)
	_equal(adjudicator.assess_occupied_ascent(king_safe, _candidate("w", "e5", "wK", "bQ")), {"allowed": true, "reason": "allowed"}, "safe king occupied ascent is allowed")

	var king_unsafe := _position(
		"4k3/8/8/r3q3/8/8/8/8 w - - 0 1",
		_dungeon({"e5": "wK", "a8": "bR"}),
		{"w": true, "b": false}
	)
	_equal(adjudicator.assess_occupied_ascent(king_unsafe, _candidate("w", "e5", "wK", "bQ")).reason, "king_would_be_in_check", "king occupied ascent rejects an attacked destination")


func _test_input_immutability() -> void:
	var position := _position(
		"4k3/8/8/4q3/8/8/8/7K w - - 0 1",
		_dungeon({"e5": "wN", "a8": "bR"})
	)
	var context := _context(["earlier-key"], true)
	var candidate := _candidate("w", "e5", "wN", "bQ")
	var position_before := position.duplicate(true)
	var context_before := context.duplicate(true)
	var candidate_before := candidate.duplicate(true)
	adjudicator.adjudicate(position, context)
	adjudicator.assess_occupied_ascent(position, candidate)
	_equal(position, position_before, "adjudication and occupied-ascent assessment do not mutate position input")
	_equal(context, context_before, "adjudication does not mutate context input")
	_equal(candidate, candidate_before, "occupied-ascent assessment does not mutate candidate input")


func _position(surface_fen: String, dungeon: Dictionary, sheltered: Dictionary = {"w": false, "b": false}) -> Dictionary:
	var surface: Dictionary = engine.from_fen(surface_fen)
	surface.sheltered_kings = sheltered.duplicate(true)
	return {"surface": surface, "dungeon": dungeon}


func _dungeon(pieces: Dictionary) -> Dictionary:
	var dungeon: Dictionary = rules.new_state()
	dungeon.open = true
	for square_name in pieces:
		dungeon.board[engine.square(square_name)] = pieces[square_name]
	return dungeon


func _context(position_history: Array = [], unresolved_deathmatch: bool = false) -> Dictionary:
	return {
		"position_history": position_history.duplicate(true),
		"unresolved_deathmatch": unresolved_deathmatch,
	}


func _candidate(color: String, square_name: String, dungeon_piece: String, surface_piece: String) -> Dictionary:
	return {
		"color": color,
		"square": engine.square(square_name),
		"contenders": {"dungeon": dungeon_piece, "surface": surface_piece},
	}


func _finish() -> void:
	if failures.is_empty():
		print("TWO_FLOOR_ADJUDICATOR_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("TWO_FLOOR_ADJUDICATOR_FAIL: " + failure)
		quit(1)


func _true(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_true(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
