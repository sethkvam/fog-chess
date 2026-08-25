extends SceneTree

var failures: Array[String] = []
var assertions := 0
var engine
var fog


func _init() -> void:
	engine = load("res://src/core/chess_engine.gd").new()
	fog = load("res://src/core/fog_visibility.gd").new()
	_test_standard_moves_and_captures()
	_test_piece_geometry()
	_test_known_perft_positions()
	_test_deterministic_game_walks()
	_test_check_and_terminal_positions()
	_test_castling()
	_test_en_passant_and_promotion()
	_test_automatic_draws()
	_test_repetition_en_passant_identity()
	_test_vision_geometry()
	_test_filtered_views()
	_test_match_controller()
	_test_match_cross_floor_gates_and_failure_atomicity()
	_test_spectator_views()
	_test_match_dungeon_turn_economy_and_filtering()
	_test_match_dungeon_ascent_and_king_shelter()
	_test_match_deathmatch_resolution_and_timeout()
	_test_exact_match_clocks()
	_test_timeout_results()
	_test_disconnect_clock_interaction()
	_test_rematch_resets_exact_clocks()
	_test_draw_and_resignation_actions()
	_test_message_protocol()
	_finish()


func _test_standard_moves_and_captures() -> void:
	var state: Dictionary = engine.new_game()
	_equal(engine.legal_moves(state).size(), 20, "initial position has twenty legal moves")
	_true(_has_move(state, "e2", "e4"), "pawn can advance two from home")
	_true(not _has_move(state, "e2", "e5"), "pawn cannot advance three")
	_true(_has_move(state, "b1", "a3") and _has_move(state, "b1", "c3"), "knight has standard jumps")
	state = _play(state, "e2", "e4")
	state = _play(state, "d7", "d5")
	_true(_has_move(state, "e4", "d5"), "pawn can capture diagonally")
	var pinned: Dictionary = engine.from_fen("4k3/8/8/8/8/4r3/4R3/4K3 w - - 0 1")
	_true(not _has_move(pinned, "e2", "d2"), "pinned rook cannot expose its king")
	_true(_has_move(pinned, "e2", "e3"), "pinned rook may capture the pinning piece")


func _test_piece_geometry() -> void:
	var bishop: Dictionary = engine.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	_equal(engine.legal_moves(bishop, engine.square("d4")).size(), 13, "bishop has thirteen center moves")
	var rook: Dictionary = engine.from_fen("4k3/8/8/8/3R4/8/8/4K3 w - - 0 1")
	_equal(engine.legal_moves(rook, engine.square("d4")).size(), 14, "rook has fourteen center moves")
	var queen: Dictionary = engine.from_fen("4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1")
	_equal(engine.legal_moves(queen, engine.square("d4")).size(), 27, "queen combines rook and bishop geometry")
	var king: Dictionary = engine.from_fen("7k/8/8/8/3K4/8/8/8 w - - 0 1")
	_equal(engine.legal_moves(king, engine.square("d4")).size(), 8, "king has eight adjacent center moves")
	var capture: Dictionary = engine.from_fen("4k3/8/8/8/3R1p2/8/8/4K3 w - - 0 1")
	_true(_has_move(capture, "d4", "f4"), "rook can capture first enemy on ray")
	_true(not _has_move(capture, "d4", "g4"), "rook cannot move through captured piece")


func _test_known_perft_positions() -> void:
	var initial: Dictionary = engine.new_game()
	_equal(_perft(initial, 2), 400, "initial perft depth two matches canonical chess total")
	_equal(_perft(initial, 3), 8902, "initial perft depth three matches canonical chess total")
	var kiwipete: Dictionary = engine.from_fen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1")
	_equal(_perft(kiwipete, 1), 48, "Kiwipete position has forty-eight legal root moves")
	_equal(_perft(kiwipete, 2), 2039, "Kiwipete perft depth two matches canonical chess total")
	var en_passant_checks: Dictionary = engine.from_fen("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1")
	_equal(_perft(en_passant_checks, 2), 191, "en-passant and discovered-check perft matches canonical total")
	var promotion_castling: Dictionary = engine.from_fen("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1")
	_equal(_perft(promotion_castling, 2), 264, "promotion and castling perft matches canonical total")
	var tactical: Dictionary = engine.from_fen("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8")
	_equal(_perft(tactical, 2), 1486, "tactical perft position matches canonical total")
	_equal(engine.to_fen(tactical), "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", "FEN round trip preserves complete state")


func _test_deterministic_game_walks() -> void:
	for game_index in range(8):
		var state: Dictionary = engine.new_game()
		for ply in range(80):
			var moves: Array[Dictionary] = engine.legal_moves(state)
			if moves.is_empty():
				_true(engine.outcome(state).type != "active", "no-move position has a terminal outcome")
				break
			var selected_index := (game_index * 19 + ply * 23 + int(state.fullmove) * 7) % moves.size()
			var applied: Dictionary = engine.apply_move(state, moves[selected_index])
			_true(applied.ok, "generated legal move applies during deterministic game walk")
			if not applied.ok:
				break
			state = applied.state
			_equal(_piece_count(state, "wK"), 1, "deterministic game retains one white king")
			_equal(_piece_count(state, "bK"), 1, "deterministic game retains one black king")
			_equal(state.position_history.size(), state.move_history.size() + 1, "position and move history stay aligned")
			if state.result.type != "active":
				break


func _test_check_and_terminal_positions() -> void:
	var state: Dictionary = engine.new_game()
	state = _play(state, "f2", "f3")
	state = _play(state, "e7", "e5")
	state = _play(state, "g2", "g4")
	state = _play(state, "d8", "h4")
	_equal(state.result.type, "checkmate", "fool's mate is checkmate")
	_equal(state.result.winner, "b", "black wins fool's mate")
	var stalemate: Dictionary = engine.from_fen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
	_equal(engine.outcome(stalemate).reason, "stalemate", "known position is stalemate")
	var checked: Dictionary = engine.from_fen("4k3/8/8/8/8/4r3/4r3/4K3 w - - 0 1")
	_true(engine.is_in_check(checked, "w"), "rook gives check")
	_true(not _has_move(checked, "e1", "e2"), "king cannot capture a protected or occupied checking line illegally")


func _test_castling() -> void:
	var open: Dictionary = engine.from_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_true(_has_move(open, "e1", "g1"), "white may castle king side")
	_true(_has_move(open, "e1", "c1"), "white may castle queen side")
	var castled: Dictionary = _play(open, "e1", "g1")
	_equal(castled.board[engine.square("f1")], "wR", "castling moves the rook")
	var attacked_path: Dictionary = engine.from_fen("4kr2/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_true(not _has_move(attacked_path, "e1", "g1"), "king cannot castle through attack")
	_true(_has_move(attacked_path, "e1", "c1"), "unattacked castle side remains legal")


func _test_en_passant_and_promotion() -> void:
	var state: Dictionary = engine.from_fen("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1")
	state = _play(state, "d7", "d5")
	_true(_has_move(state, "e5", "d6"), "en passant is available immediately")
	state = _play(state, "e5", "d6")
	_equal(state.board[engine.square("d5")], "", "en passant removes the bypassed pawn")
	_equal(state.board[engine.square("d6")], "wP", "en passant moves the capturing pawn")
	var promote: Dictionary = engine.from_fen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
	var result: Dictionary = engine.apply_move(promote, {"from": engine.square("a7"), "to": engine.square("a8"), "promotion": "N"})
	_true(result.ok, "promotion move is legal")
	_equal(result.state.board[engine.square("a8")], "wN", "promotion honors piece choice")


func _test_automatic_draws() -> void:
	var repetition: Dictionary = engine.new_game()
	for cycle in range(2):
		repetition = _play(repetition, "g1", "f3")
		repetition = _play(repetition, "g8", "f6")
		repetition = _play(repetition, "f3", "g1")
		repetition = _play(repetition, "f6", "g8")
	_equal(repetition.result.reason, "threefold_repetition", "third occurrence is an automatic draw")
	var fifty: Dictionary = engine.from_fen("4k3/8/8/8/8/8/8/R3K3 w - - 99 50")
	fifty = _play(fifty, "a1", "a2")
	_equal(fifty.result.reason, "fifty_move", "one hundred halfmoves triggers draw")
	var bare_kings: Dictionary = engine.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	_equal(engine.outcome(bare_kings).reason, "insufficient_material", "bare kings are insufficient material")
	var same_bishops: Dictionary = engine.from_fen("4k3/8/8/8/5b2/8/8/2B1K3 w - - 0 1")
	_equal(engine.outcome(same_bishops).reason, "insufficient_material", "same-color bishops are insufficient")


func _test_repetition_en_passant_identity() -> void:
	var no_capture: Dictionary = engine.from_fen("4k1n1/8/8/p7/8/8/8/4K1N1 w - a6 0 2")
	var no_target: Dictionary = engine.from_fen("4k1n1/8/8/p7/8/8/8/4K1N1 w - - 0 2")
	_equal(engine.position_key(no_capture), engine.position_key(no_target), "irrelevant en-passant target is omitted from position identity")
	for cycle in range(2):
		no_capture = _play(no_capture, "g1", "f3")
		no_capture = _play(no_capture, "g8", "f6")
		no_capture = _play(no_capture, "f3", "g1")
		no_capture = _play(no_capture, "f6", "g8")
	_equal(no_capture.result.reason, "threefold_repetition", "irrelevant en-passant target does not delay threefold repetition")

	var legal_capture: Dictionary = engine.from_fen("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
	var legal_without_target: Dictionary = engine.from_fen("4k3/8/8/3pP3/8/8/8/4K3 w - - 0 1")
	_true(engine.position_key(legal_capture) != engine.position_key(legal_without_target), "legal en-passant capture remains part of position identity")
	var pinned_capture: Dictionary = engine.from_fen("k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
	var pinned_without_target: Dictionary = engine.from_fen("k3r3/8/8/3pP3/8/8/8/4K3 w - - 0 1")
	_true(not _has_move(pinned_capture, "e5", "d6"), "pinned pawn has no legal en-passant capture")
	_equal(engine.position_key(pinned_capture), engine.position_key(pinned_without_target), "pseudo-legal pinned en-passant target is omitted from orthodox identity")


func _test_vision_geometry() -> void:
	var initial: Dictionary = engine.new_game()
	var white: Dictionary = fog.visible_squares(initial, "w")
	_true(white.has(engine.square("a3")), "pawn sees one square forward")
	_true(white.has(engine.square("a4")), "home pawn sees second clear square")
	_true(white.has(engine.square("b3")), "pawn sees diagonal capture square")
	_true(not white.has(engine.square("a5")), "initial army cannot see a5")
	var knight: Dictionary = engine.from_fen("4k3/8/8/8/3N4/8/8/4K3 w - - 0 1")
	_equal(_count_targets(fog.visible_squares(knight, "w"), ["b3", "b5", "c2", "c6", "e2", "e6", "f3", "f5"]), 8, "knight sees all eight targets")
	var blocked: Dictionary = engine.from_fen("4k3/8/3p4/8/3Q4/8/8/4K3 w - - 0 1")
	var queen_view: Dictionary = fog.visible_squares(blocked, "w")
	_true(queen_view.has(engine.square("d5")) and queen_view.has(engine.square("d6")), "slider sees through empty squares and blocker")
	_true(not queen_view.has(engine.square("d7")), "slider cannot see beyond first blocker")
	var bishop: Dictionary = engine.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	_equal(_count_targets(fog.visible_squares(bishop, "w"), ["a1", "b2", "c3", "e3", "f2", "g1", "a7", "b6", "c5", "e5", "f6", "g7", "h8"]), 13, "bishop vision follows all diagonals")
	var rook: Dictionary = engine.from_fen("4k3/8/8/8/3R4/8/8/4K3 w - - 0 1")
	_equal(_count_targets(fog.visible_squares(rook, "w"), ["d1", "d2", "d3", "d5", "d6", "d7", "d8", "a4", "b4", "c4", "e4", "f4", "g4", "h4"]), 14, "rook vision follows ranks and files")
	var king: Dictionary = engine.from_fen("7k/8/8/8/3K4/8/8/8 w - - 0 1")
	_equal(_count_targets(fog.visible_squares(king, "w"), ["c3", "d3", "e3", "c4", "e4", "c5", "d5", "e5"]), 8, "king sees every adjacent square")
	var pawn_block: Dictionary = engine.from_fen("4k3/8/8/8/p7/P7/8/4K3 w - - 0 1")
	var pawn_view: Dictionary = fog.visible_squares(pawn_block, "w")
	_true(pawn_view.has(engine.square("a4")), "pawn sees its forward blocker square")
	_true(not pawn_view.has(engine.square("a5")), "blocked pawn does not see a second forward square")


func _test_filtered_views() -> void:
	var filter_script = load("res://src/core/filtered_view.gd")
	_true(filter_script != null, "filtered view module loads")
	if filter_script == null:
		return
	var filtered = filter_script.new()
	var state: Dictionary = engine.from_fen("4k3/8/8/8/8/8/1P6/R3K3 w - - 0 1")
	var view: Dictionary = filtered.for_player(state, "w")
	_true(_view_has_piece(view, "wK") and _view_has_piece(view, "wR"), "view always includes friendly pieces")
	_true(not _view_has_piece(view, "bK"), "hidden enemy is absent, not redacted in place")
	_true(not view.has("board") and not view.has("board_state") and not view.has("fen"), "view omits authoritative board fields")
	var candidates: Array = filtered.presentation_candidates(view, engine.square("a1"))
	_true(candidates.has(engine.square("a8")), "presentation candidates use only filtered blockers")
	var hidden_attack: Dictionary = engine.from_fen("k3r3/8/8/8/8/8/8/4K3 w - - 0 1")
	var checked_view: Dictionary = filtered.for_player(hidden_attack, "w")
	_true(checked_view.in_check and not _view_has_piece(checked_view, "bR"), "check warning does not reveal hidden checking rook")
	var king_candidates: Array = filtered.presentation_candidates(checked_view, engine.square("e1"))
	_true(king_candidates.has(engine.square("e2")), "hidden attack does not leak through candidate highlights")
	var rejected: Dictionary = engine.apply_move(hidden_attack, {"from": engine.square("e1"), "to": engine.square("e2")})
	_equal(rejected.error, "Move rejected", "authority rejects hidden attacked square generically")
	var losing_sight: Dictionary = engine.from_fen("4k3/8/8/8/p7/8/8/R3K3 w - - 0 1")
	_true(_view_has_piece(filtered.for_player(losing_sight, "w"), "bP"), "enemy on a visible blocker square is disclosed")
	var shifted: Dictionary = engine.apply_move(losing_sight, {"from": engine.square("a1"), "to": engine.square("b1")}).state
	_true(not _view_has_piece(filtered.for_player(shifted, "w"), "bP"), "enemy disappears with no last-known record when vision is lost")


func _test_match_controller() -> void:
	var controller_script = load("res://src/match/match_controller.gd")
	_true(controller_script != null, "match controller module loads")
	if controller_script == null:
		return
	var security_match = controller_script.new()
	security_match.configure("host", "guest")
	var empty_match := _action("ready", 1)
	_equal(security_match.handle_action("host", empty_match).code, "match", "empty match ID is rejected")
	var match_controller = controller_script.new()
	match_controller.configure("host", "guest", {"base_ms": 1000, "increment_ms": 100, "disconnect_grace_ms": 500})
	var ready_host := _action("ready", 1, {}, match_controller.match_id)
	var ready_guest := _action("ready", 1, {}, match_controller.match_id)
	_true(match_controller.handle_action("host", ready_host).ok, "host can become ready")
	_true(match_controller.handle_action("guest", ready_guest).ok, "guest can become ready")
	_equal(match_controller.phase, "active", "both ready starts the game")
	var out_of_turn := _action("move", 2, {"from": engine.square("e7"), "to": engine.square("e5")}, match_controller.match_id)
	_equal(match_controller.handle_action("guest", out_of_turn).error, "Move rejected", "out-of-turn error reveals no reason")
	var duplicate: Dictionary = match_controller.handle_action("guest", out_of_turn)
	_equal(duplicate.code, "duplicate", "duplicate sequence is rejected")
	var move := _action("move", 2, {"from": engine.square("e2"), "to": engine.square("e4")}, match_controller.match_id)
	_true(match_controller.handle_action("host", move).ok, "authority accepts legal move")
	match_controller.tick(250)
	_equal(match_controller.clocks.b, 750, "active side clock advances authoritatively")
	var white_view: Dictionary = match_controller.view_for("host")
	var black_view: Dictionary = match_controller.view_for("guest")
	_true(not white_view.has("board_state") and not black_view.has("board_state"), "network views omit complete state")
	_equal(black_view.history[0], "Opponent moved", "hidden move history reveals no origin or destination")
	_true(str(white_view.history[0]).contains("e2-e4"), "mover receives their own observed move detail")
	_true(not _contains_key_recursive(black_view, "position_history"), "snapshot omits repetition internals")
	match_controller.disconnect_player("guest")
	match_controller.tick(200)
	_true(match_controller.reconnect_player("guest"), "player can reconnect during grace")
	match_controller.disconnect_player("guest")
	match_controller.tick(501)
	_equal(match_controller.phase, "ended", "disconnect grace expiry ends match")
	var rematch_host := _action("rematch", 3, {}, match_controller.match_id)
	var rematch_guest := _action("rematch", 3, {}, match_controller.match_id)
	_true(match_controller.handle_action("host", rematch_host).ok, "host can request rematch")
	_true(match_controller.handle_action("guest", rematch_guest).ok, "guest can request rematch")
	_equal(match_controller.phase, "lobby", "two rematch requests return to lobby")


func _test_match_cross_floor_gates_and_failure_atomicity() -> void:
	var dungeon_checked = _start_match(1000, 100)
	dungeon_checked.board_state = engine.from_fen("4k3/8/8/8/8/8/8/1N6 w - - 0 1")
	dungeon_checked.board_state.sheltered_kings.w = true
	dungeon_checked.dungeon_state = dungeon_checked.dungeon_rules.new_state()
	dungeon_checked.dungeon_state.open = true
	dungeon_checked.dungeon_state.board[engine.square("e1")] = "wK"
	dungeon_checked.dungeon_state.board[engine.square("e8")] = "bR"
	var dungeon_checked_before := _authority_snapshot(dungeon_checked)
	var rejected_surface: Dictionary = dungeon_checked.handle_action("host", _action("move", 2, {"from": engine.square("b1"), "to": engine.square("a3")}, dungeon_checked.match_id))
	_true(not rejected_surface.ok, "surface move is rejected while the king is checked below")
	_equal(rejected_surface.error, "Move rejected", "cross-floor surface rejection exposes no hidden reason")
	_equal(_authority_snapshot(dungeon_checked), dungeon_checked_before, "rejected surface move leaves authoritative gameplay state unchanged")

	var surface_checked = _start_match(1000, 100)
	surface_checked.board_state = engine.from_fen("4k3/8/8/8/8/4r3/8/4K3 w - - 0 1")
	surface_checked.dungeon_state = surface_checked.dungeon_rules.new_state()
	surface_checked.dungeon_state.open = true
	surface_checked.dungeon_state.board[engine.square("e4")] = "wN"
	surface_checked.dungeon_state.board[engine.square("a8")] = "bR"
	var surface_checked_before := _authority_snapshot(surface_checked)
	var rejected_dungeon: Dictionary = surface_checked.handle_action("host", _action("dungeon_move", 2, {"from": engine.square("e4"), "to": engine.square("f6")}, surface_checked.match_id))
	_true(not rejected_dungeon.ok, "dungeon move is rejected while the surface king is checked")
	_equal(rejected_dungeon.error, "Move rejected", "cross-floor dungeon rejection exposes no hidden reason")
	_equal(_authority_snapshot(surface_checked), surface_checked_before, "rejected dungeon move leaves authoritative gameplay state unchanged")

	var rejected_candidate = _start_match(1000, 100)
	rejected_candidate.board_state = engine.from_fen("4r2k/8/8/8/8/8/P7/4K3 w - - 0 1")
	rejected_candidate.dungeon_state = rejected_candidate.dungeon_rules.new_state()
	rejected_candidate.draw_offer = "guest"
	rejected_candidate._pending_free_zeroing.w = true
	rejected_candidate.events.append({"action": "fixture"})
	var rejected_candidate_before := _authority_snapshot(rejected_candidate)
	var rejected_descent: Dictionary = rejected_candidate.handle_action("host", _action("descend", 2, {"from": engine.square("a2")}, rejected_candidate.match_id))
	_true(not rejected_descent.ok, "successful floor-rule candidate is rejected when combined check remains")
	_equal(rejected_descent.error, "Move rejected", "post-candidate rejection exposes no hidden reason")
	_equal(_authority_snapshot(rejected_candidate), rejected_candidate_before, "combined rejection preserves boards, history, clocks, events, draw state, turn, and pending counters")


func _test_spectator_views() -> void:
	var match_controller = load("res://src/match/match_controller.gd").new()
	match_controller.configure("black-host", "white-guest", {"white_player": "white-guest"})
	var white_player: String = match_controller.player_for_color("w")
	var black_player: String = match_controller.player_for_color("b")
	_equal(white_player, "white-guest", "spectator white perspective follows color rather than host role")
	_equal(black_player, "black-host", "spectator black perspective follows color rather than guest role")

	var lobby_snapshot: Dictionary = match_controller.spectator_view()
	_assert_spectator_snapshot(match_controller, lobby_snapshot, "lobby spectator")
	_true(_view_has_piece(lobby_snapshot.perspectives.w, "wK") and not _view_has_piece(lobby_snapshot.perspectives.w, "bK"), "white spectator subtree retains white fog omissions")
	_true(_view_has_piece(lobby_snapshot.perspectives.b, "bK") and not _view_has_piece(lobby_snapshot.perspectives.b, "wK"), "black spectator subtree retains black fog omissions")

	_true(match_controller.handle_action(white_player, _action("ready", 1, {}, match_controller.match_id)).ok, "spectator fixture accepts white readiness")
	_true(match_controller.handle_action(black_player, _action("ready", 1, {}, match_controller.match_id)).ok, "spectator fixture accepts black readiness")
	_true(match_controller.handle_action(white_player, _action("move", 2, {"from": engine.square("e2"), "to": engine.square("e4")}, match_controller.match_id)).ok, "spectator fixture accepts representative surface move")
	_true(match_controller.handle_action(black_player, _action("descend", 2, {"from": engine.square("e7")}, match_controller.match_id)).ok, "spectator fixture accepts black dungeon descent")
	_true(match_controller.handle_action(white_player, _action("descend", 3, {"from": engine.square("d2")}, match_controller.match_id)).ok, "spectator fixture accepts white matching descent")
	_true(match_controller.handle_action(white_player, _action("dungeon_move", 4, {"from": engine.square("d2"), "to": engine.square("d4"), "promotion": "Q"}, match_controller.match_id)).ok, "spectator fixture accepts representative dungeon move")

	var active_snapshot: Dictionary = match_controller.spectator_view()
	_assert_spectator_snapshot(match_controller, active_snapshot, "active dungeon spectator")
	_true(_view_has_floor_piece(active_snapshot.perspectives.w.dungeon, "wP", engine.square("d4")), "white spectator subtree includes its friendly dungeon pawn")
	_true(not _view_has_floor_piece(active_snapshot.perspectives.w.dungeon, "bP", engine.square("e7")), "white spectator subtree omits hidden black dungeon pawn")
	_true(_view_has_floor_piece(active_snapshot.perspectives.b.dungeon, "bP", engine.square("e7")), "black spectator subtree includes its friendly dungeon pawn")
	_true(not _view_has_floor_piece(active_snapshot.perspectives.b.dungeon, "wP", engine.square("d4")), "black spectator subtree omits hidden white dungeon pawn")
	_true(not str(active_snapshot.perspectives.w.history).contains("e7"), "white spectator history omits hidden black dungeon origin")
	_true(not str(active_snapshot.perspectives.b.history).contains("d2") and not str(active_snapshot.perspectives.b.history).contains("d4"), "black spectator history omits hidden white dungeon route")

	var expected_white: Dictionary = match_controller.view_for(white_player)
	var expected_black: Dictionary = match_controller.view_for(black_player)
	var untouched_black: Dictionary = active_snapshot.perspectives.b.duplicate(true)
	active_snapshot.result.reason = "tampered"
	active_snapshot.perspectives.w.pieces.clear()
	active_snapshot.perspectives.w.players[white_player].name = "tampered"
	_equal(active_snapshot.perspectives.b, untouched_black, "mutating one spectator perspective leaves its sibling unchanged")
	var fresh_snapshot: Dictionary = match_controller.spectator_view()
	_equal(fresh_snapshot.result, match_controller.result, "spectator result is defensively duplicated from authority")
	_equal(fresh_snapshot.perspectives.w, expected_white, "mutating spectator white data cannot affect a fresh player projection")
	_equal(fresh_snapshot.perspectives.b, expected_black, "mutating spectator data cannot affect the black player projection")


func _assert_spectator_snapshot(match_controller, snapshot: Dictionary, label: String) -> void:
	_true(snapshot.has("role") and snapshot.has("match_id") and snapshot.has("phase") and snapshot.has("turn") and snapshot.has("result") and snapshot.has("perspectives"), "%s exposes the complete spectator schema" % label)
	_equal(snapshot.size(), 6, "%s has no extra top-level authority fields" % label)
	_equal(snapshot.role, "spectator", "%s identifies the observer role" % label)
	_equal(snapshot.match_id, match_controller.match_id, "%s identifies its match" % label)
	_equal(snapshot.phase, match_controller.phase, "%s reflects the public match phase" % label)
	_equal(snapshot.turn, match_controller.view_for(match_controller.player_for_color("w")).turn, "%s reflects the disclosed turn" % label)
	_equal(snapshot.result, match_controller.result, "%s reflects the public result" % label)
	_equal(snapshot.perspectives.size(), 2, "%s contains exactly two color perspectives" % label)
	_true(snapshot.perspectives.has("w") and snapshot.perspectives.has("b"), "%s keys perspectives by color" % label)
	_equal(snapshot.perspectives.w, match_controller.view_for(match_controller.player_for_color("w")), "%s white subtree exactly equals the existing white player view" % label)
	_equal(snapshot.perspectives.b, match_controller.view_for(match_controller.player_for_color("b")), "%s black subtree exactly equals the existing black player view" % label)
	for forbidden_key in ["board", "board_state", "dungeon_state", "fen", "move_history", "position_history", "variant_key"]:
		_true(not _contains_key_recursive(snapshot.perspectives, forbidden_key), "%s perspectives omit server-only %s" % [label, forbidden_key])


func _test_match_dungeon_turn_economy_and_filtering() -> void:
	var match_controller = _start_match(1000, 100)
	match_controller.board_state.halfmove = 12
	match_controller.board_state.en_passant = engine.square("e3")
	match_controller.dungeon_state.en_passant = engine.square("d6")
	var white_first := _action("descend", 2, {"from": engine.square("e2")}, match_controller.match_id)
	var white_response: Dictionary = match_controller.handle_action("host", white_first)
	_true(white_response.ok, "first white descent opens dungeon")
	_equal(white_response.event, match_controller.events.back(), "paid descent returns the stored enriched event")
	_true(white_response.event.has("visible_before") and white_response.event.has("visible_after"), "paid descent response preserves visibility snapshots")
	_equal(match_controller.board_state.turn, "b", "equal-count descent consumes opener turn")
	_equal(match_controller.dungeon_state.board[engine.square("e2")], "wP", "descent places aligned pawn below")
	_equal(match_controller.board_state.board[engine.square("e2")], "", "descent removes surface pawn")
	_equal(match_controller.board_state.position_history.size(), 2, "paid descent appends combined position history")
	_equal(match_controller.clocks.w, 1100, "paid descent awards the mover increment")
	_equal(match_controller.board_state.halfmove, 0, "paid pawn descent resets the halfmove clock")
	_equal(match_controller.board_state.en_passant, -1, "paid descent expires surface en passant")
	_equal(match_controller.dungeon_state.en_passant, -1, "paid descent expires dungeon en passant")

	match_controller.board_state.halfmove = 17
	match_controller.board_state.en_passant = engine.square("a6")
	match_controller.dungeon_state.en_passant = engine.square("d6")
	var black_free := _action("descend", 2, {"from": engine.square("e7")}, match_controller.match_id)
	_true(match_controller.handle_action("guest", black_free).ok, "trailing black descent succeeds")
	_equal(match_controller.board_state.turn, "b", "trailing descent is free and keeps turn")
	_equal(match_controller.board_state.position_history.size(), 2, "free descent does not append position history")
	_equal(match_controller.clocks.b, 1000, "free descent does not award an increment")
	_equal(match_controller.board_state.halfmove, 17, "free descent defers the halfmove reset")
	_equal(match_controller.board_state.en_passant, engine.square("a6"), "free descent preserves surface en passant until turn completion")
	_equal(match_controller.dungeon_state.en_passant, engine.square("d6"), "free descent preserves dungeon en passant until turn completion")
	_true(bool(match_controller._pending_free_zeroing.b), "free pawn descent defers halfmove zeroing until turn completion")
	_true(match_controller.handle_action("guest", _action("dungeon_move", 3, {"from": engine.square("e7"), "to": engine.square("e5"), "promotion": "Q"}, match_controller.match_id)).ok, "black pawn uses orthodox dungeon double-step")
	_equal(match_controller.board_state.turn, "w", "dungeon move consumes turn")
	_equal(match_controller.board_state.position_history.size(), 3, "turn-consuming dungeon move appends combined history")
	_equal(match_controller.clocks.b, 1100, "turn-consuming dungeon move awards the increment")
	_equal(match_controller.board_state.halfmove, 0, "turn completion applies the deferred free-descent halfmove reset")
	_equal(match_controller.board_state.en_passant, -1, "turn-consuming dungeon move expires surface en passant")
	_equal(match_controller.dungeon_state.en_passant, engine.square("e6"), "dungeon double-step records canonical dungeon en passant")
	_true(not bool(match_controller._pending_free_zeroing.b), "completed turn consumes pending free-action halfmove zeroing")
	_true(match_controller.handle_action("host", _action("dungeon_move", 3, {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"}, match_controller.match_id)).ok, "white pawn traverses dungeon normally")
	_true(match_controller.handle_action("guest", _action("descend", 4, {"from": engine.square("d7")}, match_controller.match_id)).ok, "next equal-count descent starts another paid round")
	_equal(match_controller.board_state.turn, "w", "second black descent consumes turn")
	_true(match_controller.handle_action("host", _action("descend", 4, {"from": engine.square("d2")}, match_controller.match_id)).ok, "white catches up with a free second descent")
	_equal(match_controller.board_state.turn, "w", "second trailing descent remains free")

	var white_view: Dictionary = match_controller.view_for("host")
	var black_view: Dictionary = match_controller.view_for("guest")
	_equal(white_view.dungeon.own_count, 2, "filtered view reports own live dungeon count")
	_equal(black_view.dungeon.own_count, 2, "opponent view reports its own count")
	_true(_view_has_floor_piece(white_view.dungeon, "wP", engine.square("d2")), "player sees every friendly dungeon piece")
	_true(not _view_has_floor_piece(white_view.dungeon, "bP", engine.square("d7")), "hidden enemy dungeon piece is absent")
	_true(not _contains_key_recursive(white_view, "board") and not _contains_key_recursive(white_view, "move_history"), "network dungeon projection omits authoritative boards and histories")
	_true(white_view.dungeon.can_descend and white_view.dungeon.descent_consumes_turn, "equal filtered counts advertise a paid next descent")

	var free_terminal = _start_match(0)
	free_terminal.board_state = engine.from_fen("k7/2Q5/2K5/p7/8/8/8/8 b - - 0 1")
	free_terminal.dungeon_state = free_terminal.dungeon_rules.new_state()
	free_terminal.dungeon_state.open = true
	free_terminal.dungeon_state.board[engine.square("a4")] = "wP"
	free_terminal.dungeon_state.board[engine.square("a7")] = "wP"
	free_terminal.dungeon_state.board[engine.square("a8")] = "bP"
	_true(free_terminal.handle_action("guest", _action("descend", 2, {"from": engine.square("a5")}, free_terminal.match_id)).ok, "trailing player may take their only free descent")
	_equal(free_terminal.result.reason, "stalemate", "free descent immediately adjudicates when it leaves no turn-consuming continuation")


func _test_match_dungeon_ascent_and_king_shelter() -> void:
	var ascent = _start_match(0)
	ascent.board_state = engine.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	ascent.dungeon_state = ascent.dungeon_rules.new_state()
	ascent.dungeon_state.open = true
	ascent.dungeon_state.board[engine.square("e5")] = "wN"
	ascent.dungeon_state.board[engine.square("a8")] = "bR"
	_true(ascent.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, ascent.match_id)).ok, "empty opponent-half ascent succeeds through match authority")
	_equal(ascent.board_state.board[engine.square("e5")], "wN", "ascended piece appears on aligned surface square")
	_equal(ascent.dungeon_state.board[engine.square("e5")], "", "ascended piece leaves dungeon")
	_equal(ascent.board_state.turn, "b", "empty ascent consumes the turn")

	var king_match = _start_match(0)
	_true(king_match.handle_action("host", _action("descend", 2, {"from": engine.square("e1")}, king_match.match_id)).ok, "king may descend through combined match rules")
	_equal(king_match.board_state.board[engine.square("e1")], "", "surface king is removed while underground")
	_equal(king_match.dungeon_state.board[engine.square("e1")], "wK", "king exists on lower floor")
	_true(bool(king_match.board_state.sheltered_kings.w), "surface legality records sheltered dungeon king")
	_true(not bool(king_match.view_for("host").in_check), "sheltered king is not treated as captured")


func _test_match_deathmatch_resolution_and_timeout() -> void:
	var duel = _deathmatch_ready_match()
	_true(duel.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, duel.match_id)).ok, "occupied ascent starts authoritative deathmatch")
	_true(duel.deathmatch_state.active, "deathmatch remains active across alternating inputs")
	_equal(duel.board_state.turn, "b", "starting deathmatch consumes attacker chess turn")
	var unresolved_position_key := str(duel.board_state.position_history.back())
	var attacker_view: Dictionary = duel.view_for("host")
	var defender_view: Dictionary = duel.view_for("guest")
	_equal(attacker_view.deathmatch.own_contender, "Queen", "deathmatch reveals attacker's own contender label")
	_equal(defender_view.deathmatch.own_contender, "Rook", "deathmatch reveals defender's own contender label")
	_true(not attacker_view.deathmatch.has("attacker_piece") and not attacker_view.deathmatch.has("square"), "deathmatch projection omits server-only contender codes and target")
	var sequences := {"host": 3, "guest": 2}
	for attempt in range(6):
		var actor_color := str(duel.deathmatch_state.current_color)
		var actor := "host" if actor_color == "w" else "guest"
		_set_deathmatch_marker(duel, actor == "host")
		_true(duel.handle_action(actor, _action("deathmatch_strike", int(sequences[actor]), {}, duel.match_id)).ok, "alternating deathmatch strike %d is accepted" % (attempt + 1))
		sequences[actor] = int(sequences[actor]) + 1
	_true(not duel.deathmatch_state.active, "six strikes resolve deathmatch")
	_equal(duel.deathmatch_state.result.winner_role, "attacker", "more accurate queen attacker wins modified duel")
	_equal(duel.board_state.board[engine.square("e5")], "wQ", "winning attacker replaces surface defender")
	_equal(duel.dungeon_state.board[engine.square("e5")], "", "winning attacker leaves dungeon")
	var resolved_adjudication: Dictionary = duel.adjudicator.adjudicate(
		{"surface": duel.board_state, "dungeon": duel.dungeon_state},
		{"position_history": duel.board_state.position_history, "unresolved_deathmatch": false}
	)
	_equal(duel.board_state.position_history.back(), resolved_adjudication.position_key, "deathmatch resolution rewrites the current turn with the resulting combined key")
	_true(str(duel.board_state.position_history.back()) != unresolved_position_key, "resolved occupied ascent changes the stored combined identity")

	var timeout = _deathmatch_ready_match()
	timeout.dungeon_state.en_passant = engine.square("d6")
	_true(timeout.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, timeout.match_id)).ok, "timeout fixture starts deathmatch")
	timeout.tick(15000.0)
	_equal(timeout.deathmatch_state.result.status, "cancelled", "deathmatch time bank expiry cancels duel")
	_equal(timeout.deathmatch_state.result.reason, "timeout", "cancelled duel records timeout")
	_equal(timeout.board_state.board[engine.square("e5")], "bR", "timeout leaves surface defender alive")
	_equal(timeout.dungeon_state.board[engine.square("e5")], "wQ", "timeout leaves dungeon attacker alive")
	_equal(timeout.dungeon_state.en_passant, -1, "consumed occupied ascent expires dungeon en passant even when duel cancels")
	_equal(timeout.board_state.turn, "b", "cancelled ascent still spent attacker chess turn")
	var disconnected = _deathmatch_ready_match()
	disconnected.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, disconnected.match_id))
	disconnected.disconnect_player("guest")
	_equal(disconnected.deathmatch_state.result.reason, "disconnect", "participant disconnect cancels active deathmatch")
	_equal(disconnected.board_state.board[engine.square("e5")], "bR", "disconnect cancellation preserves defender")
	_equal(disconnected.dungeon_state.board[engine.square("e5")], "wQ", "disconnect cancellation preserves attacker")

	var already_disconnected = _deathmatch_ready_match()
	already_disconnected.disconnect_player("guest")
	var disconnected_start: Dictionary = already_disconnected.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, already_disconnected.match_id))
	_true(not disconnected_start.ok, "occupied ascent cannot start while the defender is disconnected")
	_true(not bool(already_disconnected.deathmatch_state.get("active", false)), "pre-existing disconnect never freezes grace behind a duel")
	_equal(already_disconnected.board_state.turn, "w", "rejected disconnected duel does not spend the chess turn")

	var fractional = _deathmatch_ready_match()
	fractional.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, fractional.match_id))
	fractional.tick(0.75)
	_true(float(fractional._deathmatch_fraction_ms) > 0.0, "sub-millisecond deathmatch time is retained for the current participant")
	_set_deathmatch_marker(fractional, true)
	fractional.handle_action("host", _action("deathmatch_strike", 3, {}, fractional.match_id))
	_equal(fractional._deathmatch_fraction_ms, 0.0, "outgoing participant fraction is cleared at strike handoff")
	fractional.tick(0.5)
	_equal(fractional.deathmatch_state.remaining_ms.b, 15000, "outgoing fraction is not charged to the next participant")
	fractional.tick(0.5)
	_equal(fractional.deathmatch_state.remaining_ms.b, 14999, "next participant is charged only after their own full millisecond")

	var deferred_draw = _deathmatch_ready_match()
	deferred_draw.board_state.halfmove = 99
	_true(deferred_draw.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, deferred_draw.match_id)).ok, "fifty-move boundary still starts occupied-ascent duel")
	_equal(deferred_draw.phase, "active", "terminal adjudication is deferred while deathmatch input remains live")
	deferred_draw.tick(15000.0)
	_equal(deferred_draw.result.reason, "fifty_move", "cancelled duel runs deferred terminal adjudication")
	_equal(deferred_draw.board_state.board[engine.square("e5")], "bR", "deferred draw preserves surface defender")
	_equal(deferred_draw.dungeon_state.board[engine.square("e5")], "wQ", "deferred draw preserves dungeon attacker")

	var protected_square = _start_match(0)
	protected_square.board_state = engine.from_fen("1b5k/8/8/4r3/8/8/8/8 w - - 0 1")
	protected_square.board_state.sheltered_kings.w = true
	protected_square.dungeon_state = protected_square.dungeon_rules.new_state()
	protected_square.dungeon_state.open = true
	protected_square.dungeon_state.board[engine.square("e5")] = "wK"
	protected_square.dungeon_state.board[engine.square("a8")] = "bP"
	var illegal_king_duel: Dictionary = protected_square.handle_action("host", _action("ascend", 2, {"to": engine.square("e5")}, protected_square.match_id))
	_true(not illegal_king_duel.ok, "dungeon king cannot start a duel on a protected surface square")
	_true(not bool(protected_square.deathmatch_state.get("active", false)), "illegal king ascent does not open a deathmatch")
	_equal(protected_square.dungeon_state.board[engine.square("e5")], "wK", "rejected king ascent leaves the sheltered king below")


func _test_exact_match_clocks() -> void:
	for frame_rate in [30, 60, 144]:
		var cadence_match = _start_match(1000)
		var frame_ms := 1000.0 / float(frame_rate)
		for frame in range(frame_rate - 1):
			cadence_match.tick(frame_ms)
		_equal(cadence_match.phase, "active", "%d FPS cadence does not flag early" % frame_rate)
		cadence_match.tick(frame_ms)
		_equal(cadence_match.result.reason, "timeout", "%d FPS cadence charges a full exact second" % frame_rate)

	var irregular_match = _start_match(1000)
	for elapsed_ms in [0.25, 16.75, 99.5, 333.333, 550.167]:
		irregular_match.tick(elapsed_ms)
	_equal(irregular_match.result.reason, "timeout", "irregular and delayed frames preserve total elapsed time")

	var increment_match = _start_match(1000, 100)
	increment_match.tick(0.5)
	_equal(increment_match.clocks.w, 1000, "sub-millisecond elapsed time keeps a stable integer snapshot")
	_true(typeof(increment_match.view_for("host").clocks.w) == TYPE_INT, "public clock snapshot remains integer milliseconds")
	_true(increment_match.handle_action("host", _action("move", 2, {"from": engine.square("e2"), "to": engine.square("e4")}, increment_match.match_id)).ok, "fractional clock test accepts white move")
	_equal(increment_match.clocks.w, 1100, "increment is reflected without rounding away prior fractional elapsed time")
	_true(increment_match.handle_action("guest", _action("move", 2, {"from": engine.square("e7"), "to": engine.square("e5")}, increment_match.match_id)).ok, "fractional clock test accepts black move")
	increment_match.tick(0.5)
	_equal(increment_match.clocks.w, 1099, "carried fractional elapsed time is charged when that clock resumes")


func _test_timeout_results() -> void:
	var normal_timeout = _start_match(25)
	normal_timeout.tick(25.0)
	_equal(normal_timeout.result.type, "win", "flag fall normally awards a win")
	_equal(normal_timeout.result.winner, "b", "non-flagging side wins on time with mating material")
	_equal(normal_timeout.result.reason, "timeout", "normal flag fall records timeout reason")

	var drawn_timeout = _start_match(25)
	drawn_timeout.board_state = engine.from_fen("4k3/8/8/8/8/8/8/R3K3 w - - 0 1")
	_true(not engine.has_mating_material(drawn_timeout.board_state, "b"), "bare king has no orthodox mating material")
	drawn_timeout.tick(25.0)
	_equal(drawn_timeout.result.type, "win", "dungeon-capable bare king retains a possible deathmatch win on flag fall")
	_equal(drawn_timeout.result.winner, "b", "variant timeout awards the surviving bare king")
	_equal(drawn_timeout.result.reason, "timeout", "variant flag fall records timeout reason")
	var dungeon_king_timeout = _start_match(25)
	dungeon_king_timeout.board_state = engine.from_fen("8/8/8/8/8/8/8/4K3 w - - 0 1")
	dungeon_king_timeout.board_state.sheltered_kings.b = true
	dungeon_king_timeout.dungeon_state = dungeon_king_timeout.dungeon_rules.new_state()
	dungeon_king_timeout.dungeon_state.open = true
	dungeon_king_timeout.dungeon_state.board[engine.square("e8")] = "bK"
	dungeon_king_timeout.tick(25.0)
	_equal(dungeon_king_timeout.result.type, "win", "king located only in the dungeon retains timeout winning material")
	_equal(dungeon_king_timeout.result.winner, "b", "dungeon-only surviving king wins when the opponent flags")
	var absent_king_timeout = _start_match(25)
	absent_king_timeout.board_state = engine.from_fen("8/8/8/8/8/8/8/4K3 w - - 0 1")
	absent_king_timeout.dungeon_state = absent_king_timeout.dungeon_rules.new_state()
	absent_king_timeout.tick(25.0)
	_equal(absent_king_timeout.result.type, "draw", "color with no surviving king on either floor has no timeout winning material")
	var minor_material: Dictionary = engine.from_fen("2b1k3/8/4b3/8/8/8/8/4K3 w - - 0 1")
	_true(not engine.has_mating_material(minor_material, "b"), "bishops confined to one square color cannot mate under practical timeout rule")
	minor_material = engine.from_fen("2b1k3/8/3b4/8/8/8/8/4K3 w - - 0 1")
	_true(engine.has_mating_material(minor_material, "b"), "opposite-color bishop pair can mate under practical timeout rule")


func _test_disconnect_clock_interaction() -> void:
	var cadence_match = _start_match(5000, 0, 1000)
	cadence_match.disconnect_player("guest")
	var frame_ms := 1000.0 / 144.0
	for frame in range(143):
		cadence_match.tick(frame_ms)
	_equal(cadence_match.phase, "active", "fractional frames do not expire disconnect grace early")
	cadence_match.tick(frame_ms)
	_equal(cadence_match.result.reason, "disconnect", "disconnect grace charges the exact accumulated second")

	var reconnect_match = _start_match(1000, 0, 500)
	reconnect_match.disconnect_player("host")
	reconnect_match.tick(200.5)
	_equal(reconnect_match.clocks.w, 800, "active clock continues while its player is disconnected")
	_true(reconnect_match.reconnect_player("host"), "reconnect removes an active disconnect deadline")
	_true(not reconnect_match.disconnected_remaining.has("host"), "reconnect removes only the player's disconnect deadline")
	reconnect_match.tick(799.5)
	_equal(reconnect_match.result.reason, "timeout", "reconnect does not restore elapsed clock time")

	var clock_first = _start_match(300, 0, 500)
	clock_first.disconnect_player("host")
	clock_first.tick(600.0)
	_equal(clock_first.result.reason, "timeout", "clock wins when it expires before disconnect grace in one delayed tick")

	var disconnect_first = _start_match(500, 0, 300)
	disconnect_first.disconnect_player("host")
	disconnect_first.tick(600.0)
	_equal(disconnect_first.result.reason, "host_disconnect", "disconnect wins when grace expires before clock in one delayed tick")
	_equal(disconnect_first.clocks.w, 200, "delayed tick advances clocks only to the first terminal condition")


func _test_rematch_resets_exact_clocks() -> void:
	var rematch = _start_match(1000)
	rematch.tick(0.75)
	_true(rematch.handle_action("host", _action("resign", 2, {}, rematch.match_id)).ok, "fractional rematch setup can end the first game")
	_true(rematch.handle_action("host", _action("rematch", 3, {}, rematch.match_id)).ok, "host requests fractional clock rematch")
	_true(rematch.handle_action("guest", _action("rematch", 2, {}, rematch.match_id)).ok, "guest accepts fractional clock rematch")
	_equal(rematch.clocks, {"w": 1000, "b": 1000}, "rematch restores both public clock values")
	rematch.handle_action("host", _action("ready", 4, {}, rematch.match_id))
	rematch.handle_action("guest", _action("ready", 3, {}, rematch.match_id))
	rematch.tick(0.25)
	_equal(rematch.clocks.w, 1000, "rematch clears the prior game's fractional elapsed time")
	rematch.tick(0.75)
	_equal(rematch.clocks.w, 999, "new-game fractions accumulate independently after rematch")


func _test_draw_and_resignation_actions() -> void:
	var draw_match = load("res://src/match/match_controller.gd").new()
	draw_match.configure("host", "guest")
	draw_match.handle_action("host", _action("ready", 1, {}, draw_match.match_id))
	draw_match.handle_action("guest", _action("ready", 1, {}, draw_match.match_id))
	_true(draw_match.handle_action("host", _action("offer_draw", 2, {}, draw_match.match_id)).ok, "player may offer a draw")
	_true(draw_match.handle_action("guest", _action("accept_draw", 2, {}, draw_match.match_id)).ok, "opponent may accept a draw")
	_equal(draw_match.result.reason, "agreement", "accepted offer records agreement draw")
	var resign_match = load("res://src/match/match_controller.gd").new()
	resign_match.configure("host", "guest")
	resign_match.handle_action("host", _action("ready", 1, {}, resign_match.match_id))
	resign_match.handle_action("guest", _action("ready", 1, {}, resign_match.match_id))
	_true(resign_match.handle_action("guest", _action("resign", 2, {}, resign_match.match_id)).ok, "player may resign")
	_equal(resign_match.result.winner, "w", "opponent wins on resignation")


func _test_message_protocol() -> void:
	var protocol = load("res://src/network/message_protocol.gd")
	var message: Dictionary = protocol.action("move", "match", 4, {"from": 12, "to": 28}, "fixed-id")
	_equal(message.v, 3, "network actions use protocol v3")
	var round_trip: Dictionary = protocol.decode(protocol.encode(message))
	_equal(round_trip.payload.to, 28, "network action survives JSON round trip")
	_true(protocol.validate(round_trip).ok, "well-formed action validates")
	var missing_match: Dictionary = protocol.action("move", "", 1, {"from": 12, "to": 28}, "missing-match")
	_equal(protocol.validate(missing_match).code, "match_id", "game actions require a match ID")
	round_trip.v = 99
	_equal(protocol.validate(round_trip).code, "version", "unknown protocol version is rejected")
	_true(protocol.validate(protocol.action("descend", "match", 5, {"from": 12}, "descend-id")).ok, "descend payload accepts one aligned square")
	_true(protocol.validate(protocol.action("dungeon_move", "match", 6, {"from": 12, "to": 28, "promotion": "Q"}, "dungeon-id")).ok, "dungeon move accepts bounded promotion payload")
	_true(protocol.validate(protocol.action("ascend", "match", 7, {"to": 36}, "ascend-id")).ok, "ascend payload accepts one target square")
	_true(protocol.validate(protocol.action("deathmatch_strike", "match", 8, {}, "strike-id")).ok, "deathmatch strike accepts no client score")
	_equal(protocol.validate(protocol.action("deathmatch_strike", "match", 9, {"accuracy": 100}, "forged-strike")).code, "payload", "client cannot submit trusted deathmatch accuracy")
	_equal(protocol.validate(protocol.action("dungeon_move", "match", 10, {"from": 12, "to": 64}, "bad-dungeon")).code, "payload", "dungeon move rejects out-of-range square")


func _has_move(state: Dictionary, from_name: String, to_name: String) -> bool:
	var from_square: int = engine.square(from_name)
	var to_square: int = engine.square(to_name)
	for move in engine.legal_moves(state, from_square):
		if move.to == to_square:
			return true
	return false


func _play(state: Dictionary, from_name: String, to_name: String, promotion := "Q") -> Dictionary:
	var result: Dictionary = engine.apply_move(state, {"from": engine.square(from_name), "to": engine.square(to_name), "promotion": promotion})
	_true(result.ok, "%s-%s is legal" % [from_name, to_name])
	return result.state if result.ok else state


func _count_targets(visible: Dictionary, names: Array[String]) -> int:
	var count := 0
	for name in names:
		if visible.has(engine.square(name)):
			count += 1
	return count


func _view_has_piece(view: Dictionary, code: String) -> bool:
	for piece in view.pieces:
		if piece.code == code:
			return true
	return false


func _piece_count(state: Dictionary, code: String) -> int:
	var count := 0
	for piece in state.board:
		if piece == code:
			count += 1
	return count


func _contains_key_recursive(value: Variant, key: String) -> bool:
	if value is Dictionary:
		if value.has(key):
			return true
		for child in value.values():
			if _contains_key_recursive(child, key):
				return true
	elif value is Array:
		for child in value:
			if _contains_key_recursive(child, key):
				return true
	return false


func _perft(state: Dictionary, depth: int) -> int:
	if depth == 0:
		return 1
	var nodes := 0
	for move in engine.legal_moves(state):
		var applied: Dictionary = engine.apply_move(state, move)
		if applied.ok:
			nodes += _perft(applied.state, depth - 1)
	return nodes


func _authority_snapshot(match_controller) -> Dictionary:
	return {
		"board_state": match_controller.board_state.duplicate(true),
		"dungeon_state": match_controller.dungeon_state.duplicate(true),
		"deathmatch_state": match_controller.deathmatch_state.duplicate(true),
		"clocks": match_controller.clocks.duplicate(true),
		"clock_remaining": match_controller._clock_remaining_ms.duplicate(true),
		"events": match_controller.events.duplicate(true),
		"draw_offer": match_controller.draw_offer,
		"pending_free_zeroing": match_controller._pending_free_zeroing.duplicate(true),
		"phase": match_controller.phase,
		"result": match_controller.result.duplicate(true),
	}


func _action(type: String, sequence: int, payload: Dictionary = {}, match_id := "") -> Dictionary:
	return {"v": 3, "match_id": match_id, "sequence": sequence, "action_id": "%s-%d" % [type, sequence], "type": type, "payload": payload}


func _start_match(base_ms: int, increment_ms := 0, disconnect_grace_ms := 30000):
	var match_controller = load("res://src/match/match_controller.gd").new()
	match_controller.configure("host", "guest", {"base_ms": base_ms, "increment_ms": increment_ms, "disconnect_grace_ms": disconnect_grace_ms})
	match_controller.handle_action("host", _action("ready", 1, {}, match_controller.match_id))
	match_controller.handle_action("guest", _action("ready", 1, {}, match_controller.match_id))
	return match_controller


func _deathmatch_ready_match():
	var match_controller = _start_match(0)
	match_controller.board_state = engine.from_fen("4k3/8/8/4r3/8/8/8/K7 w - - 0 1")
	match_controller.dungeon_state = match_controller.dungeon_rules.new_state()
	match_controller.dungeon_state.open = true
	match_controller.dungeon_state.board[engine.square("e5")] = "wQ"
	match_controller.dungeon_state.board[engine.square("a8")] = "bP"
	return match_controller


func _set_deathmatch_marker(match_controller, accurate: bool) -> void:
	var best_elapsed := 0
	var best_distance := INF if accurate else -1.0
	var color := str(match_controller.deathmatch_state.current_color)
	for elapsed in range(2000):
		match_controller.deathmatch_state.attempt_elapsed_ms = elapsed
		var projection: Dictionary = match_controller.deathmatch_rules.projection(match_controller.deathmatch_state, color)
		var distance := absf(float(projection.marker_value) - float(projection.target_center))
		if (accurate and distance < best_distance) or (not accurate and distance > best_distance):
			best_distance = distance
			best_elapsed = elapsed
	match_controller.deathmatch_state.attempt_elapsed_ms = best_elapsed


func _view_has_floor_piece(floor_view: Dictionary, code: String, square: int) -> bool:
	for piece in floor_view.get("pieces", []):
		if str(piece.get("code", "")) == code and int(piece.get("square", -1)) == square:
			return true
	return false


func _true(value: bool, label: String) -> void:
	assertions += 1
	if not value:
		failures.append(label)


func _equal(actual: Variant, expected: Variant, label: String) -> void:
	assertions += 1
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [label, expected, actual])


func _finish() -> void:
	if failures.is_empty():
		print("PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("FAIL: %d of %d assertions" % [failures.size(), assertions])
		quit(1)
