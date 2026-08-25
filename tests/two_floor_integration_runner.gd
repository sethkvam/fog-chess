extends SceneTree

var failures: Array[String] = []
var assertions := 0
var engine


func _init() -> void:
	engine = load("res://src/core/chess_engine.gd").new()
	_test_non_king_deathmatch_outcomes()
	_test_deathmatch_king_losses()
	_test_deferred_outcomes_and_combined_repetition()
	_test_rejected_candidate_atomicity()
	_finish()


func _test_non_king_deathmatch_outcomes() -> void:
	var cancelled = _non_king_duel()
	var cancelled_key := _start_duel(cancelled)
	cancelled.tick(15000.0)
	_equal(cancelled.deathmatch_state.result, {"status": "cancelled", "reason": "timeout"}, "timeout cancellation records the fixed cancellation result")
	_equal(cancelled.board_state.board[engine.square("e5")], "bR", "cancelled duel preserves the surface defender")
	_equal(cancelled.dungeon_state.board[engine.square("e5")], "wQ", "cancelled duel preserves the dungeon attacker")
	_equal(str(cancelled.board_state.position_history.back()), cancelled_key, "cancelled duel retains the consumed turn's canonical history key")

	var attacker_win = _non_king_duel()
	var attacker_pending_key := _start_duel(attacker_win)
	_force_resolution(attacker_win, "attacker")
	_equal(attacker_win.board_state.board[engine.square("e5")], "wQ", "attacker win surfaces the dungeon contender")
	_equal(attacker_win.dungeon_state.board[engine.square("e5")], "", "attacker win removes the contender from the dungeon")
	_assert_replaced_history_key(attacker_win, attacker_pending_key, "attacker win")

	var defender_win = _non_king_duel()
	var defender_pending_key := _start_duel(defender_win)
	_force_resolution(defender_win, "defender")
	_equal(defender_win.board_state.board[engine.square("e5")], "bR", "defender win retains the surface contender")
	_equal(defender_win.dungeon_state.board[engine.square("e5")], "", "defender win removes the defeated dungeon contender")
	_assert_replaced_history_key(defender_win, defender_pending_key, "defender win")

	var tied = _non_king_duel()
	var tied_key := _start_duel(tied)
	tied.deathmatch_state = tied.deathmatch_rules.cancel(tied.deathmatch_state, "tie")
	tied._resolve_deathmatch()
	_equal(tied.deathmatch_state.result, {"status": "cancelled", "reason": "tie"}, "tied duel records cancellation without a survivor")
	_equal(tied.board_state.board[engine.square("e5")], "bR", "tied duel preserves the surface contender")
	_equal(tied.dungeon_state.board[engine.square("e5")], "wQ", "tied duel preserves the dungeon contender")
	_equal(str(tied.board_state.position_history.back()), tied_key, "tied duel leaves the unresolved position identity unchanged")


func _test_deathmatch_king_losses() -> void:
	var attacker_king = _start_match()
	attacker_king.board_state = engine.from_fen("4k3/8/8/4r3/8/8/8/8 w - - 0 1")
	attacker_king.board_state.sheltered_kings.w = true
	attacker_king.dungeon_state = attacker_king.dungeon_rules.new_state()
	attacker_king.dungeon_state.open = true
	attacker_king.dungeon_state.board[engine.square("e5")] = "wK"
	attacker_king.dungeon_state.board[engine.square("a8")] = "bP"
	var attacker_king_pending_key := _start_duel(attacker_king)
	_force_resolution(attacker_king, "defender")
	_equal(attacker_king.result, {"type": "win", "winner": "b", "reason": "deathmatch"}, "defender win over the attacking king ends the match")
	_equal(attacker_king.dungeon_state.board[engine.square("e5")], "", "defeated attacking king is removed from the dungeon")
	_true(not bool(attacker_king.board_state.sheltered_kings.w), "attacking king loss clears surface shelter")
	_assert_replaced_history_key(attacker_king, attacker_king_pending_key, "attacking king loss")

	var defender_king = _start_match()
	defender_king.board_state = engine.from_fen("8/8/8/4k3/8/8/8/K7 w - - 0 1")
	defender_king.dungeon_state = defender_king.dungeon_rules.new_state()
	defender_king.dungeon_state.open = true
	defender_king.dungeon_state.board[engine.square("e5")] = "wQ"
	defender_king.dungeon_state.board[engine.square("a8")] = "bP"
	var defender_king_pending_key := _start_duel(defender_king)
	_force_resolution(defender_king, "attacker")
	_equal(defender_king.result, {"type": "win", "winner": "w", "reason": "deathmatch"}, "attacker win over the defending king ends the match")
	_equal(defender_king.board_state.board[engine.square("e5")], "wQ", "winning attacker replaces the defeated surface king")
	_assert_replaced_history_key(defender_king, defender_king_pending_key, "defending king loss")


func _test_deferred_outcomes_and_combined_repetition() -> void:
	var repeated = _non_king_duel()
	var repeated_key := _start_duel(repeated)
	repeated.board_state.position_history = [repeated_key, repeated_key, repeated_key]
	_equal(repeated.phase, "active", "threefold repetition remains deferred while the duel is unresolved")
	repeated.tick(15000.0)
	_equal(repeated.result, {"type": "draw", "winner": "", "reason": "threefold_repetition"}, "deathmatch cancellation re-adjudicates deferred repetition")

	var deferred_mate = _terminal_duel("k7/1Q6/2K5/8/8/8/8/8 w - - 0 1")
	_start_duel(deferred_mate, "a8")
	_equal(deferred_mate.phase, "active", "combined checkmate remains deferred while the duel is unresolved")
	deferred_mate.tick(15000.0)
	_equal(deferred_mate.result, {"type": "checkmate", "winner": "w", "reason": "checkmate"}, "deathmatch cancellation re-adjudicates deferred checkmate")

	var deferred_stalemate = _terminal_duel("k7/2Q5/2K5/8/8/8/8/8 w - - 0 1")
	_start_duel(deferred_stalemate, "a8")
	_equal(deferred_stalemate.phase, "active", "combined stalemate remains deferred while the duel is unresolved")
	_force_resolution(deferred_stalemate, "defender")
	_equal(deferred_stalemate.result, {"type": "draw", "winner": "", "reason": "stalemate"}, "defender resolution re-adjudicates deferred stalemate")

	var repetition = _start_match()
	repetition.board_state = engine.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	repetition.dungeon_state = repetition.dungeon_rules.new_state()
	repetition.dungeon_state.open = true
	repetition.dungeon_state.board[engine.square("b1")] = "wN"
	repetition.dungeon_state.board[engine.square("g8")] = "bN"
	var initial_key := _canonical_key(repetition)
	repetition.board_state.position_history = [initial_key]
	var actions := [
		["host", 2, "b1", "a3"],
		["guest", 2, "g8", "h6"],
		["host", 3, "a3", "b1"],
		["guest", 3, "h6", "g8"],
		["host", 4, "b1", "a3"],
		["guest", 4, "g8", "h6"],
		["host", 5, "a3", "b1"],
		["guest", 5, "h6", "g8"],
	]
	for action in actions:
		var response: Dictionary = repetition.handle_action(
			str(action[0]),
			_action("dungeon_move", int(action[1]), {"from": engine.square(action[2]), "to": engine.square(action[3])}, repetition.match_id)
		)
		_true(bool(response.ok), "repetition cycle accepts %s %s-%s" % [action[0], action[2], action[3]])
	_equal(repetition.result, {"type": "draw", "winner": "", "reason": "threefold_repetition"}, "actual dungeon move cycles trigger combined threefold repetition")
	_equal(_count_key(repetition.board_state.position_history, initial_key), 3, "controller history stores the third combined occurrence")


func _test_rejected_candidate_atomicity() -> void:
	var surface = _start_match(1000, 100)
	surface.board_state = engine.from_fen("4k3/8/8/8/8/8/8/1N6 w - - 0 1")
	surface.board_state.sheltered_kings.w = true
	surface.dungeon_state = surface.dungeon_rules.new_state()
	surface.dungeon_state.open = true
	surface.dungeon_state.board[engine.square("e1")] = "wK"
	surface.dungeon_state.board[engine.square("e8")] = "bR"
	_decorate_atomic_fixture(surface)
	_assert_rejected_unchanged(
		surface,
		_action("move", 2, {"from": engine.square("b1"), "to": engine.square("a3")}, surface.match_id),
		"surface move rejected by dungeon check"
	)

	var dungeon = _start_match(1000, 100)
	dungeon.board_state = engine.from_fen("4k3/8/8/8/8/4r3/8/4K3 w - - 0 1")
	dungeon.dungeon_state = dungeon.dungeon_rules.new_state()
	dungeon.dungeon_state.open = true
	dungeon.dungeon_state.board[engine.square("e4")] = "wN"
	dungeon.dungeon_state.board[engine.square("a8")] = "bR"
	_decorate_atomic_fixture(dungeon)
	_assert_rejected_unchanged(
		dungeon,
		_action("dungeon_move", 2, {"from": engine.square("e4"), "to": engine.square("f6")}, dungeon.match_id),
		"dungeon move rejected by surface check"
	)

	var descent = _start_match(1000, 100)
	descent.board_state = engine.from_fen("4r2k/8/8/8/8/8/P7/4K3 w - - 0 1")
	descent.dungeon_state = descent.dungeon_rules.new_state()
	_decorate_atomic_fixture(descent)
	_assert_rejected_unchanged(
		descent,
		_action("descend", 2, {"from": engine.square("a2")}, descent.match_id),
		"descent candidate that leaves combined check"
	)

	var ascent = _start_match(1000, 100)
	ascent.board_state = engine.from_fen("4k3/8/8/4q3/8/4r3/8/4K3 w - - 0 1")
	ascent.dungeon_state = ascent.dungeon_rules.new_state()
	ascent.dungeon_state.open = true
	ascent.dungeon_state.board[engine.square("e5")] = "wN"
	ascent.dungeon_state.board[engine.square("a8")] = "bP"
	_decorate_atomic_fixture(ascent)
	_assert_rejected_unchanged(
		ascent,
		_action("ascend", 2, {"to": engine.square("e5")}, ascent.match_id),
		"occupied-ascent candidate while the color is checked"
	)


func _non_king_duel():
	var match_controller = _start_match()
	match_controller.board_state = engine.from_fen("4k3/8/8/4r3/8/8/8/K7 w - - 0 1")
	match_controller.dungeon_state = match_controller.dungeon_rules.new_state()
	match_controller.dungeon_state.open = true
	match_controller.dungeon_state.board[engine.square("e5")] = "wQ"
	match_controller.dungeon_state.board[engine.square("a8")] = "bP"
	return match_controller


func _terminal_duel(surface_fen: String):
	var match_controller = _start_match()
	match_controller.board_state = engine.from_fen(surface_fen)
	match_controller.dungeon_state = match_controller.dungeon_rules.new_state()
	match_controller.dungeon_state.open = true
	match_controller.dungeon_state.board[engine.square("a8")] = "wN"
	match_controller.dungeon_state.board[engine.square("b7")] = "wQ"
	match_controller.dungeon_state.board[engine.square("b8")] = "bP"
	return match_controller


func _start_duel(match_controller, square_name := "e5") -> String:
	var response: Dictionary = match_controller.handle_action(
		"host",
		_action("ascend", 2, {"to": engine.square(square_name)}, match_controller.match_id)
	)
	_true(bool(response.ok), "occupied ascent starts the deterministic duel fixture")
	_true(bool(match_controller.deathmatch_state.active), "started duel remains unresolved")
	return str(match_controller.board_state.position_history.back())


func _force_resolution(match_controller, winner_role: String) -> void:
	var terminal: Dictionary = match_controller.deathmatch_state.duplicate(true)
	terminal.active = false
	terminal.current_color = ""
	terminal.result = {
		"status": "resolved",
		"winner_role": winner_role,
		"winner_color": terminal.attacker_color if winner_role == "attacker" else terminal.defender_color,
	}
	match_controller.deathmatch_state = terminal
	match_controller._resolve_deathmatch()


func _assert_replaced_history_key(match_controller, pending_key: String, label: String) -> void:
	var stored_key := str(match_controller.board_state.position_history.back())
	_true(stored_key != pending_key, "%s replaces the unresolved combined history key" % label)
	_equal(stored_key, _canonical_key(match_controller), "%s stores the resolved canonical combined key" % label)


func _canonical_key(match_controller) -> String:
	return str(match_controller.adjudicator.adjudicate(
		{"surface": match_controller.board_state, "dungeon": match_controller.dungeon_state},
		{"position_history": match_controller.board_state.position_history, "unresolved_deathmatch": false}
	).position_key)


func _decorate_atomic_fixture(match_controller) -> void:
	match_controller.draw_offer = "guest"
	match_controller._pending_free_zeroing.w = true
	match_controller.events.append({"action": "atomicity_fixture"})
	match_controller._deathmatch_fraction_ms = 0.5


func _assert_rejected_unchanged(match_controller, action: Dictionary, label: String) -> void:
	var before := _gameplay_snapshot(match_controller)
	var response: Dictionary = match_controller.handle_action("host", action)
	_true(not bool(response.ok), "%s is rejected" % label)
	_equal(str(response.error), "Move rejected", "%s preserves the generic caller error" % label)
	_equal(_gameplay_snapshot(match_controller), before, "%s preserves complete authoritative gameplay state" % label)


func _gameplay_snapshot(match_controller) -> Dictionary:
	return {
		"board_state": match_controller.board_state.duplicate(true),
		"dungeon_state": match_controller.dungeon_state.duplicate(true),
		"deathmatch_state": match_controller.deathmatch_state.duplicate(true),
		"clocks": match_controller.clocks.duplicate(true),
		"clock_remaining": match_controller._clock_remaining_ms.duplicate(true),
		"events": match_controller.events.duplicate(true),
		"draw_offer": match_controller.draw_offer,
		"pending_free_zeroing": match_controller._pending_free_zeroing.duplicate(true),
		"deathmatch_fraction_ms": match_controller._deathmatch_fraction_ms,
		"phase": match_controller.phase,
		"result": match_controller.result.duplicate(true),
		"players": match_controller.players.duplicate(true),
		"disconnected_remaining": match_controller.disconnected_remaining.duplicate(true),
		"rematch_requests": match_controller.rematch_requests.duplicate(true),
	}


func _count_key(history: Array, expected: String) -> int:
	var count := 0
	for key in history:
		if key == expected:
			count += 1
	return count


func _action(type: String, sequence: int, payload: Dictionary = {}, match_id := "") -> Dictionary:
	return {
		"v": 3,
		"match_id": match_id,
		"sequence": sequence,
		"action_id": "%s-%d" % [type, sequence],
		"type": type,
		"payload": payload,
	}


func _start_match(base_ms := 0, increment_ms := 0):
	var match_controller = load("res://src/match/match_controller.gd").new()
	match_controller.configure("host", "guest", {"base_ms": base_ms, "increment_ms": increment_ms})
	match_controller.handle_action("host", _action("ready", 1, {}, match_controller.match_id))
	match_controller.handle_action("guest", _action("ready", 1, {}, match_controller.match_id))
	return match_controller


func _finish() -> void:
	if failures.is_empty():
		print("TWO_FLOOR_INTEGRATION_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("TWO_FLOOR_INTEGRATION_FAIL: " + failure)
		quit(1)


func _true(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_true(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
