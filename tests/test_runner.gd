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
	_true(not engine.has_mating_material(drawn_timeout.board_state, "b"), "bare king has no practical mating material")
	drawn_timeout.tick(25.0)
	_equal(drawn_timeout.result.type, "draw", "flag fall is drawn when the opponent lacks mating material")
	_equal(drawn_timeout.result.winner, "", "timeout draw has no winner")
	_equal(drawn_timeout.result.reason, "timeout", "drawn flag fall still records timeout reason")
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
	var round_trip: Dictionary = protocol.decode(protocol.encode(message))
	_equal(round_trip.payload.to, 28, "network action survives JSON round trip")
	_true(protocol.validate(round_trip).ok, "well-formed action validates")
	var missing_match: Dictionary = protocol.action("move", "", 1, {"from": 12, "to": 28}, "missing-match")
	_equal(protocol.validate(missing_match).code, "match_id", "game actions require a match ID")
	round_trip.v = 99
	_equal(protocol.validate(round_trip).code, "version", "unknown protocol version is rejected")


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


func _action(type: String, sequence: int, payload: Dictionary = {}, match_id := "") -> Dictionary:
	return {"v": 1, "match_id": match_id, "sequence": sequence, "action_id": "%s-%d" % [type, sequence], "type": type, "payload": payload}


func _start_match(base_ms: int, increment_ms := 0, disconnect_grace_ms := 30000):
	var match_controller = load("res://src/match/match_controller.gd").new()
	match_controller.configure("host", "guest", {"base_ms": base_ms, "increment_ms": increment_ms, "disconnect_grace_ms": disconnect_grace_ms})
	match_controller.handle_action("host", _action("ready", 1, {}, match_controller.match_id))
	match_controller.handle_action("guest", _action("ready", 1, {}, match_controller.match_id))
	return match_controller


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
